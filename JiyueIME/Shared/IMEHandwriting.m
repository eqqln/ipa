#import "IMEHandwriting.h"
#import "IMEEngine.h"
#import <CoreText/CoreText.h>
#include <math.h>
#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

#define IME_HW_GRID 32
#define IME_HW_CELLS 4
#define IME_HW_DIRS 8
#define IME_HW_DIMS (IME_HW_CELLS * IME_HW_CELLS * IME_HW_DIRS)

static NSInteger const kIMEGrid = IME_HW_GRID;

/* 4×4 分格 × 8 方向梯度直方图（128 维，L2 归一化）：
   既保留字形整体结构（哪一格有横/竖/撇/捺），又拉开「你 / 肯 / 震」这类轮廓近似的字。 */
static void imeGradientHist(const float *ink, NSInteger G, double *hist) {
    for (int i = 0; i < IME_HW_DIMS; i++) hist[i] = 0.0;
    if (G < 3) return;
    NSInteger cellSize = MAX((NSInteger)1, G / IME_HW_CELLS);
    for (NSInteger y = 1; y < G - 1; y++) {
        for (NSInteger x = 1; x < G - 1; x++) {
            NSInteger i = y * G + x;
            if (ink[i] <= 0.5f) continue;
            double gx = (double)ink[i + 1] - (double)ink[i - 1];
            double gy = (double)ink[i + G] - (double)ink[i - G];
            double mag = hypot(gx, gy);
            if (mag < 0.01) continue;
            double ang = atan2(gy, gx) + M_PI;
            int bin = (int)floor(ang / (2.0 * M_PI) * IME_HW_DIRS);
            if (bin < 0) bin = 0;
            if (bin >= IME_HW_DIRS) bin = IME_HW_DIRS - 1;
            NSInteger cx = MIN((NSInteger)IME_HW_CELLS - 1, x / cellSize);
            NSInteger cy = MIN((NSInteger)IME_HW_CELLS - 1, y / cellSize);
            hist[(cy * IME_HW_CELLS + cx) * IME_HW_DIRS + bin] += mag;
        }
    }
    double norm = 0.0;
    for (int i = 0; i < IME_HW_DIMS; i++) norm += hist[i] * hist[i];
    norm = sqrt(norm);
    if (norm > 1e-9) {
        for (int i = 0; i < IME_HW_DIMS; i++) hist[i] /= norm;
    }
}

static void imeDistanceTransform(const float *ink, float *dist, NSInteger G) {
    NSInteger N = G * G;
    for (NSInteger i = 0; i < N; i++) dist[i] = ink[i] > 0.5f ? 0.0f : 1e6f;
    for (NSInteger y = 0; y < G; y++) {
        for (NSInteger x = 0; x < G; x++) {
            NSInteger i = y * G + x;
            if (x > 0) dist[i] = MIN(dist[i], dist[i - 1] + 1.0f);
            if (y > 0) dist[i] = MIN(dist[i], dist[i - G] + 1.0f);
            if (x > 0 && y > 0) dist[i] = MIN(dist[i], dist[i - G - 1] + 1.4142f);
            if (x < G - 1 && y > 0) dist[i] = MIN(dist[i], dist[i - G + 1] + 1.4142f);
        }
    }
    for (NSInteger y = G - 1; y >= 0; y--) {
        for (NSInteger x = G - 1; x >= 0; x--) {
            NSInteger i = y * G + x;
            if (x < G - 1) dist[i] = MIN(dist[i], dist[i + 1] + 1.0f);
            if (y < G - 1) dist[i] = MIN(dist[i], dist[i + G] + 1.0f);
            if (x < G - 1 && y < G - 1) dist[i] = MIN(dist[i], dist[i + G + 1] + 1.4142f);
            if (x > 0 && y < G - 1) dist[i] = MIN(dist[i], dist[i + G - 1] + 1.4142f);
        }
    }
}

/* 打印体模板渲染：用 CoreText 把字形填进复用的 128×128 灰度画布，不再每个字新建 UIGraphics 图像；
   再按墨迹外框裁切，用与手写笔迹完全相同的规则（等比缩放 + 居中 + 1.5 格留白）落到 G×G 网格，
   保证模板与手写外框对齐。 */
static void imeRenderGlyphInk(CTFontRef font, NSString *ch, CGContextRef bmp, uint8_t *raw,
                              NSInteger hi, NSInteger G, float *outInk) {
    NSInteger N = G * G;
    for (NSInteger i = 0; i < N; i++) outInk[i] = 0.0f;
    if (!font || !bmp || !raw) return;
    CGContextSetGrayFillColor(bmp, 1.0, 1.0);
    CGContextFillRect(bmp, CGRectMake(0, 0, (CGFloat)hi, (CGFloat)hi));
    // 逐字确认字体真的含这个字形：系统字体名带 CJK 回退不确定时用 CTFontCreateForString 找字形字体，
    // 否则 3500 个模板全是同一个「豆腐块」，识别结果永远是随便几个高频字（识别率极低）
    CTFontRef useFont = font;
    CTFontRef fbFont = NULL;
    UniChar ubuf[2] = {0, 0};
    CGGlyph gbuf[2] = {0, 0};
    CFIndex ulen = MIN((CFIndex)2, (CFIndex)ch.length);
    if (ulen > 0) [ch getCharacters:ubuf range:NSMakeRange(0, (NSUInteger)ulen)];
    BOOL hasGlyph = (ulen > 0) && CTFontGetGlyphsForCharacters(font, ubuf, gbuf, ulen) && gbuf[0] != 0;
    if (!hasGlyph) {
        fbFont = CTFontCreateForString(font, (__bridge CFStringRef)ch,
                                       CFRangeMake(0, CFStringGetLength((__bridge CFStringRef)ch)));
        if (fbFont) useFont = fbFont;
    }
    NSDictionary *attr = @{(__bridge NSString *)kCTFontAttributeName: (__bridge id)useFont};
    NSAttributedString *as = [[NSAttributedString alloc] initWithString:ch attributes:attr];
    if (fbFont) { CFRelease(fbFont); fbFont = NULL; }
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)as);
    if (!line) return;
    CGRect tb = CTLineGetBoundsWithOptions(line, kCTLineBoundsUseGlyphPathBounds);
    CGContextSetGrayFillColor(bmp, 0.0, 1.0);
    CGContextSetTextPosition(bmp,
                             (CGFloat)hi / 2.0 - tb.origin.x - tb.size.width / 2.0,
                             (CGFloat)hi / 2.0 - tb.origin.y - tb.size.height / 2.0);
    CTLineDraw(line, bmp);
    CFRelease(line);

    NSInteger minX = hi, minY = hi, maxX = -1, maxY = -1;
    for (NSInteger y = 0; y < hi; y++) {
        for (NSInteger x = 0; x < hi; x++) {
            if (raw[y * hi + x] < 170) {
                if (x < minX) minX = x;
                if (x > maxX) maxX = x;
                if (y < minY) minY = y;
                if (y > maxY) maxY = y;
            }
        }
    }
    if (maxX < minX || maxY < minY) return;
    double bw = (double)(maxX - minX + 1), bh = (double)(maxY - minY + 1);
    double margin = 1.5;
    double scale = MIN((double)(G - 2.0 * margin) / MAX(bw, 1.0),
                       (double)(G - 2.0 * margin) / MAX(bh, 1.0));
    double offX = (double)G / 2.0 - (minX + bw / 2.0) * scale;
    double offY = (double)G / 2.0 - (minY + bh / 2.0) * scale;
    for (NSInteger ty = 0; ty < G; ty++) {
        for (NSInteger tx = 0; tx < G; tx++) {
            double sx = ((double)tx - offX) / scale;
            double sy = ((double)ty - offY) / scale;
            BOOL hit = NO;
            for (int dy = -1; dy <= 1 && !hit; dy++) {
                for (int dx = -1; dx <= 1 && !hit; dx++) {
                    NSInteger px = (NSInteger)llround(sx) + dx;
                    NSInteger py = (NSInteger)llround(sy) + dy;
                    if (px < 0 || py < 0 || px >= hi || py >= hi) continue;
                    if (raw[py * hi + px] < 170) hit = YES;
                }
            }
            if (hit) outInk[ty * G + tx] = 1.0f;
        }
    }
}

static void imeSetInk(float *ink, NSInteger G, NSInteger x, NSInteger y, NSInteger radius) {
    for (NSInteger dy = -radius; dy <= radius; dy++) {
        for (NSInteger dx = -radius; dx <= radius; dx++) {
            if (dx * dx + dy * dy > radius * radius + 1) continue;
            NSInteger xx = x + dx, yy = y + dy;
            if (xx >= 0 && xx < G && yy >= 0 && yy < G) ink[yy * G + xx] = 1.0f;
        }
    }
}

static void imeRasterizeStrokes(NSArray<NSArray<NSValue *> *> *strokes, float *ink, NSInteger G) {
    for (NSInteger i = 0; i < G * G; i++) ink[i] = 0.0f;
    CGFloat minX = CGFLOAT_MAX, minY = CGFLOAT_MAX, maxX = -CGFLOAT_MAX, maxY = -CGFLOAT_MAX;
    for (NSArray<NSValue *> *st in strokes) {
        for (NSValue *v in st) {
            CGPoint p = v.CGPointValue;
            minX = MIN(minX, p.x); minY = MIN(minY, p.y);
            maxX = MAX(maxX, p.x); maxY = MAX(maxY, p.y);
        }
    }
    if (minX > maxX || minY > maxY) return;
    CGFloat bw = maxX - minX, bh = maxY - minY;
    CGFloat margin = 1.5;
    CGFloat scale = MIN((G - 2 * margin) / MAX(bw, 1.0), (G - 2 * margin) / MAX(bh, 1.0));
    CGFloat offX = (G - bw * scale) / 2.0 - minX * scale;
    CGFloat offY = (G - bh * scale) / 2.0 - minY * scale;
    for (NSArray<NSValue *> *st in strokes) {
        if (st.count == 0) continue;
        CGPoint prev = CGPointMake(st[0].CGPointValue.x * scale + offX,
                                   st[0].CGPointValue.y * scale + offY);
        imeSetInk(ink, G, (NSInteger)round(prev.x), (NSInteger)round(prev.y), 1);
        for (NSUInteger k = 1; k < st.count; k++) {
            CGPoint cur = CGPointMake(st[k].CGPointValue.x * scale + offX,
                                      st[k].CGPointValue.y * scale + offY);
            CGFloat dist = hypot(cur.x - prev.x, cur.y - prev.y);
            NSInteger steps = MAX(1, (NSInteger)ceil(dist * 2));
            for (NSInteger s = 0; s <= steps; s++) {
                CGFloat t = (CGFloat)s / (CGFloat)steps;
                NSInteger ix = (NSInteger)round(prev.x + (cur.x - prev.x) * t);
                NSInteger iy = (NSInteger)round(prev.y + (cur.y - prev.y) * t);
                imeSetInk(ink, G, ix, iy, 1);
            }
            prev = cur;
        }
    }
}

@interface IMEHandwritingRecognizer ()
@property (nonatomic, strong) NSArray<NSDictionary *> *templates;
@property (nonatomic, assign) NSInteger grid;
@end

@implementation IMEHandwritingRecognizer

+ (instancetype)shared {
    static IMEHandwritingRecognizer *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[IMEHandwritingRecognizer alloc] init]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _grid = kIMEGrid;
        [self warmUp];
    }
    return self;
}

+ (NSString *)readyNotificationName { return @"IMEHandwritingReady"; }

- (BOOL)isReady { return self.templates.count > 0; }

- (void)warmUp {
    if (self.templates.count) return;
    static NSLock *warmLock = nil;
    static BOOL warming = NO;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ warmLock = [NSLock new]; });
    [warmLock lock];
    if (warming) { [warmLock unlock]; return; }
    warming = YES;
    [warmLock unlock];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [self buildIfNeeded];
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter] postNotificationName:[IMEHandwritingRecognizer readyNotificationName]
                                                                object:nil];
        });
    });
}

- (void)buildIfNeeded {
    @synchronized (self) {
        if (self.templates.count) return;
        [self buildTemplates];
    }
}

- (void)buildTemplates {
    @try {
        [self buildTemplatesSafe];
    } @catch (NSException *e) {
        NSLog(@"[JiyueIME] 手写模板构建异常：%@", e.reason);
        self.templates = @[];
    }
}

- (void)buildTemplatesSafe {
    NSInteger G = self.grid;
    NSInteger N = G * G;
    NSInteger hi = G * 4;
    NSArray<NSString *> *chars = [[IMEEngine shared] handwritingCharSet];
    // 常用 4200 字模板：覆盖日常书写，同时把首次构建压到 1 秒内，避免写第一笔时键盘卡住
    NSInteger cap = MIN((NSInteger)chars.count, 4200);
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:(NSUInteger)cap];
    float *ink = (float *)malloc((size_t)N * sizeof(float));
    float *dist = (float *)malloc((size_t)N * sizeof(float));
    double *hist = (double *)malloc(sizeof(double) * IME_HW_DIMS);
    uint8_t *raw = (uint8_t *)calloc((size_t)(hi * hi), 1);
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGContextRef bmp = CGBitmapContextCreate(raw, (size_t)hi, (size_t)hi, 8, (size_t)hi, cs, kCGImageAlphaNone);
    CGColorSpaceRelease(cs);
    if (!bmp || !raw || !ink || !dist || !hist) {
        if (bmp) CGContextRelease(bmp);
        free(raw); free(ink); free(dist); free(hist);
        @synchronized (self) { self.templates = @[]; }
        return;
    }
    UIFont *uf = [UIFont fontWithName:@"PingFangSC-Regular" size:(CGFloat)hi * 0.78];
    if (!uf) uf = [UIFont systemFontOfSize:(CGFloat)hi * 0.78 weight:UIFontWeightRegular];
    CTFontRef font = CTFontCreateWithName((__bridge CFStringRef)uf.fontName, (CGFloat)hi * 0.78, NULL);
    for (NSInteger ci = 0; ci < cap; ci++) {
        NSString *ch = chars[ci];
        imeRenderGlyphInk(font, ch, bmp, raw, hi, G, ink);
        imeDistanceTransform(ink, dist, G);
        imeGradientHist(ink, G, hist);
        [arr addObject:@{@"ch": ch,
                         @"ink": [NSData dataWithBytes:ink length:(size_t)N * sizeof(float)],
                         @"dist": [NSData dataWithBytes:dist length:(size_t)N * sizeof(float)],
                         @"hist": [NSData dataWithBytes:hist length:sizeof(double) * IME_HW_DIMS]}];
    }
    if (font) CFRelease(font);
    CGContextRelease(bmp);
    free(raw); free(ink); free(dist); free(hist);
    @synchronized (self) {
        self.templates = arr;
    }
}

- (NSArray<NSNumber *> *)bitmapForStrokes:(NSArray<NSArray<NSValue *> *> *)strokes grid:(NSInteger)grid {
    float *ink = (float *)malloc((size_t)(grid * grid) * sizeof(float));
    imeRasterizeStrokes(strokes, ink, grid);
    NSMutableArray<NSNumber *> *bits = [NSMutableArray arrayWithCapacity:grid * grid];
    for (NSInteger i = 0; i < grid * grid; i++) [bits addObject:@(ink[i] > 0.5f ? 1 : 0)];
    free(ink);
    return bits;
}

- (NSArray<NSString *> *)recognizeBitmap:(NSArray<NSNumber *> *)bitmap grid:(NSInteger)grid limit:(NSInteger)limit {
    if (bitmap.count != (NSUInteger)(grid * grid)) return @[];
    // 模板只在后台线程建（引擎预热），识别时绝不阻塞主线程：
    // 还没建好就先返回空，建好后发通知让键盘自动重跑一次识别，字不会丢
    if (self.templates.count == 0) {
        [self warmUp];
        return @[];
    }
    NSArray<NSDictionary *> *tpls = self.templates ?: @[];
    NSInteger G = grid, N = G * G;
    float *uInk = (float *)malloc((size_t)N * sizeof(float));
    float *uDist = (float *)malloc((size_t)N * sizeof(float));
    for (NSInteger i = 0; i < N; i++) uInk[i] = bitmap[i].floatValue;
    imeDistanceTransform(uInk, uDist, G);

    NSInteger uCount = 0;
    for (NSInteger i = 0; i < N; i++) if (uInk[i] > 0.5f) uCount++;
    if (uCount < 2) { free(uInk); free(uDist); return @[]; }
    double *uHist = (double *)malloc(sizeof(double) * IME_HW_DIMS);
    imeGradientHist(uInk, G, uHist);

    NSMutableArray<NSDictionary *> *scored = [NSMutableArray arrayWithCapacity:tpls.count];
    for (NSInteger ti = 0; ti < (NSInteger)tpls.count; ti++) {
        NSDictionary *tpl = tpls[ti];
        const float *tInk = ((NSData *)tpl[@"ink"]).bytes;
        const float *tDist = ((NSData *)tpl[@"dist"]).bytes;
        const double *tHist = ((NSData *)tpl[@"hist"]).bytes;
        double a = 0, b = 0;
        NSInteger tCount = 0, inter = 0, uni = 0;
        for (NSInteger i = 0; i < N; i++) {
            BOOL ui = uInk[i] > 0.5f, tj = tInk[i] > 0.5f;
            if (ui) a += tDist[i];
            if (tj) { b += uDist[i]; tCount++; }
            if (ui && tj) inter++;
            if (ui || tj) uni++;
        }
        if (tCount == 0) continue;
        a /= (double)uCount;
        b /= (double)tCount;
        double iou = uni > 0 ? (double)inter / (double)uni : 0;
        // 分格方向直方图余弦相似度：结构/笔画走向对了才靠前
        double dot = 0.0;
        for (int k = 0; k < IME_HW_DIMS; k++) dot += uHist[k] * tHist[k];
        double sim = MAX(0.0, MIN(1.0, dot));
        // 墨量差：区分「一 / 二 / 三」「大 / 太」这类笔画数不同的字
        double density = fabs((double)uCount - (double)tCount) / (double)MAX(MAX(uCount, tCount), (NSInteger)1);
        double freqBonus = ti < 300 ? 0.02 * (1.0 - (double)ti / 300.0) : 0.0;
        double score = (a / (double)G) * 2.2 + (b / (double)G) * 1.9
                     + (1.0 - sim) * 2.0 + (1.0 - iou) * 0.5
                     + density * 0.7 - freqBonus;
        [scored addObject:@{@"c": tpl[@"ch"], @"s": @(score)}];
    }
    free(uHist);
    free(uInk); free(uDist);

    [scored sortUsingComparator:^NSComparisonResult(NSDictionary *x, NSDictionary *y) {
        return [x[@"s"] compare:y[@"s"]];
    }];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:limit];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSDictionary *d in scored) {
        NSString *c = d[@"c"];
        if ([seen containsObject:c]) continue;
        [seen addObject:c];
        [out addObject:c];
        if (out.count >= limit) break;
    }
    return out;
}

@end

#pragma mark - 手写画布

@interface IMEHandwritingView ()
@property (nonatomic, strong) NSMutableArray<NSMutableArray<NSMutableArray<NSValue *> *> *> *slots;
@property (nonatomic, strong) NSMutableArray<NSValue *> *currentStroke;
@property (nonatomic, strong) NSDate *lastLift;
@end

@implementation IMEHandwritingView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor colorWithRed:0.96 green:0.97 blue:0.98 alpha:1.0];
        self.multipleTouchEnabled = NO;
        self.contentMode = UIViewContentModeRedraw;
        _slots = [NSMutableArray array];
        _currentStroke = [NSMutableArray array];
    }
    return self;
}

- (NSArray<NSArray<NSArray<NSValue *> *> *> *)characterStrokes {
    NSMutableArray *out = [NSMutableArray array];
    for (NSMutableArray *slot in self.slots) {
        NSMutableArray *copy = [NSMutableArray array];
        for (NSMutableArray<NSValue *> *st in slot) {
            if (st.count == 0) continue;
            [copy addObject:[st copy]];
        }
        if (copy.count) [out addObject:copy];
    }
    return out;
}

- (void)clearAll {
    [self.slots removeAllObjects];
    self.currentStroke = nil;
    self.lastLift = nil;
    [self setNeedsDisplay];
    if (self.onStrokesChanged) self.onStrokesChanged();
}

- (void)deleteLastChar {
    self.currentStroke = nil;
    if (self.slots.count) [self.slots removeLastObject];
    self.lastLift = nil;
    [self setNeedsDisplay];
    if (self.onStrokesChanged) self.onStrokesChanged();
}

- (void)deleteLastStroke {
    self.currentStroke = nil;
    if (self.slots.count == 0) return;
    NSMutableArray *slot = self.slots.lastObject;
    if (slot.count > 0) [slot removeLastObject];
    if (slot.count == 0) [self.slots removeLastObject];
    // 回退一笔后仍停留在同一字的书写状态：下一笔按位置继续归到当前 slot
    self.lastLift = [NSDate date];
    [self setNeedsDisplay];
    if (self.onStrokesChanged) self.onStrokesChanged();
}

- (NSArray<NSString *> *)recognizeCandidatesWithLimit:(NSInteger)limit {
    NSArray *chars = [self characterStrokes];
    if (chars.count == 0) return @[];
    IMEHandwritingRecognizer *rec = [IMEHandwritingRecognizer shared];
    NSInteger G = rec.grid;
    NSMutableArray<NSArray<NSString *> *> *perSlot = [NSMutableArray array];
    for (NSArray<NSArray<NSValue *> *> *st in chars) {
        NSArray<NSNumber *> *bits = [rec bitmapForStrokes:st grid:G];
        NSArray<NSString *> *cands = [rec recognizeBitmap:bits grid:G limit:chars.count > 1 ? 3 : limit];
        if (cands.count == 0) return @[];
        [perSlot addObject:cands];
    }
    if (perSlot.count == 1) return perSlot[0];

    NSMutableArray<NSString *> *combos = [NSMutableArray arrayWithObject:@""];
    for (NSArray<NSString *> *opts in perSlot) {
        NSMutableArray *next = [NSMutableArray array];
        for (NSString *prefix in combos) {
            for (NSString *c in opts) {
                [next addObject:[prefix stringByAppendingString:c]];
                if (next.count >= limit * 2) break;
            }
            if (next.count >= limit * 2) break;
        }
        combos = next;
    }
    return [combos subarrayWithRange:NSMakeRange(0, MIN(limit, combos.count))];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *t = touches.anyObject;
    CGPoint p = [t locationInView:self];
    NSDate *now = [NSDate date];
    // 同一个字的所有笔画只按「提笔停顿」归并，不再看落笔位置。
    // 写「你」时亻在左、尔在右，旧逻辑按位置距离判断会在第 3 笔另起一个字，
    // 一个字被拆成两格，出来全是「某某」两字乱码。
    // 现在只要两笔间隔 < 2.2 秒就一定是同一个字；写完一个字停顿超过 2.2 秒才算下一个字。
    BOOL sameSlot = NO;
    if (self.slots.count > 0 && self.lastLift &&
        [now timeIntervalSinceDate:self.lastLift] < 2.2) {
        sameSlot = YES;
    }
    if (!sameSlot) {
        if (self.slots.count >= 4) [self.slots removeObjectAtIndex:0];
        [self.slots addObject:[NSMutableArray array]];
    }
    NSMutableArray<NSValue *> *stroke = [NSMutableArray arrayWithObject:[NSValue valueWithCGPoint:p]];
    self.currentStroke = stroke;
    [self.slots.lastObject addObject:stroke];
    [self setNeedsDisplay];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *t = touches.anyObject;
    CGPoint p = [t locationInView:self];
    [self.currentStroke addObject:[NSValue valueWithCGPoint:p]];
    [self setNeedsDisplay];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    self.lastLift = [NSDate date];
    // 完成的笔画留在 slot 里，只断开 currentStroke 引用，绝不清空已画内容
    self.currentStroke = nil;
    [self setNeedsDisplay];
    if (self.onStrokesChanged) self.onStrokesChanged();
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self touchesEnded:touches withEvent:event];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;
    CGFloat W = self.bounds.size.width, H = self.bounds.size.height;
    NSInteger slots = MAX(1, self.slots.count);
    CGFloat cellW = W / (CGFloat)MAX(1, MIN(4, slots));
    [[UIColor colorWithRed:0.78 green:0.82 blue:0.87 alpha:1.0] setStroke];
    CGContextSetLineWidth(ctx, 1);
    for (NSInteger i = 1; i < 4; i++) {
        CGFloat x = i * W / 4.0;
        CGContextMoveToPoint(ctx, x, 4);
        CGContextAddLineToPoint(ctx, x, H - 4);
        CGContextStrokePath(ctx);
    }
    CGContextMoveToPoint(ctx, 4, H / 2.0);
    CGContextAddLineToPoint(ctx, W - 4, H / 2.0);
    CGContextStrokePath(ctx);
    (void)cellW;

    [[UIColor colorWithRed:0.06 green:0.08 blue:0.12 alpha:1.0] setStroke];
    CGContextSetLineCap(ctx, kCGLineCapRound);
    CGContextSetLineJoin(ctx, kCGLineJoinRound);
    CGContextSetLineWidth(ctx, 3.6);
    for (NSArray *slot in self.slots) {
        for (NSArray<NSValue *> *st in slot) {
            if (st.count == 0) continue;
            CGPoint p = st[0].CGPointValue;
            CGContextMoveToPoint(ctx, p.x, p.y);
            if (st.count == 1) CGContextAddLineToPoint(ctx, p.x + 0.1, p.y + 0.1);
            for (NSUInteger i = 1; i < st.count; i++) {
                CGPoint q = st[i].CGPointValue;
                CGContextAddLineToPoint(ctx, q.x, q.y);
            }
            CGContextStrokePath(ctx);
        }
    }
}

@end
