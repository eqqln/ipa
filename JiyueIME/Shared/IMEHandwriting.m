#import "IMEHandwriting.h"
#import "IMEEngine.h"
#include <math.h>
#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

static NSInteger const kIMEGrid = 24;
static NSInteger const kIMEHistBins = 8;

/* 8 方向梯度直方图：打印体模板与手写笔画共用的形状特征，
   纯距离变换会把「你」错认成「肯」这类轮廓相近的字，方向分布能拉开差距 */
static void imeGradientHist(const float *ink, NSInteger G, double *hist) {
    for (int b = 0; b < kIMEHistBins; b++) hist[b] = 0.0;
    for (NSInteger y = 1; y < G - 1; y++) {
        for (NSInteger x = 1; x < G - 1; x++) {
            NSInteger i = y * G + x;
            if (ink[i] <= 0.5f) continue;
            double gx = (double)ink[i + 1] - (double)ink[i - 1];
            double gy = (double)ink[i + G] - (double)ink[i - G];
            double mag = hypot(gx, gy);
            if (mag < 0.01) continue;
            double ang = atan2(gy, gx) + M_PI;
            int bin = (int)floor(ang / (2.0 * M_PI) * kIMEHistBins);
            if (bin < 0) bin = 0;
            if (bin >= kIMEHistBins) bin = (int)kIMEHistBins - 1;
            hist[bin] += mag;
        }
    }
    double sum = 0.0;
    for (int b = 0; b < kIMEHistBins; b++) sum += hist[b];
    if (sum > 0.0) {
        for (int b = 0; b < kIMEHistBins; b++) hist[b] /= sum;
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

static NSArray<NSNumber *> *imeRenderGlyph(NSString *ch, NSInteger G) {
    CGFloat side = (CGFloat)(G * 4);
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(side, side), YES, 1.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, side, side));
    UIFont *font = [UIFont systemFontOfSize:side * 0.86 weight:UIFontWeightRegular];
    NSDictionary *attr = @{NSFontAttributeName: font, NSForegroundColorAttributeName: [UIColor blackColor]};
    CGSize ts = [ch sizeWithAttributes:attr];
    [ch drawAtPoint:CGPointMake((side - ts.width) / 2.0, (side - ts.height) / 2.0) withAttributes:attr];
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();

    NSMutableArray<NSNumber *> *bits = [NSMutableArray arrayWithCapacity:G * G];
    for (NSInteger i = 0; i < G * G; i++) [bits addObject:@0];
    if (!img.CGImage) return bits;

    CGColorSpaceRef cs = CGColorSpaceCreateDeviceGray();
    CGContextRef bmp = CGBitmapContextCreate(NULL, (size_t)G, (size_t)G, 8, (size_t)G, cs, kCGImageAlphaNone);
    CGColorSpaceRelease(cs);
    if (!bmp) return bits;
    CGContextDrawImage(bmp, CGRectMake(0, 0, (CGFloat)G, (CGFloat)G), img.CGImage);
    uint8_t *raw = CGBitmapContextGetData(bmp);
    if (raw) {
        for (NSInteger i = 0; i < G * G; i++) {
            bits[i] = @(raw[i] < 200 ? 1 : 0);
        }
    }
    CGContextRelease(bmp);
    return bits;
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
        [self buildTemplates];
    }
    return self;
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
    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:1200];
    NSArray<NSString *> *chars = [[IMEEngine shared] handwritingCharSet];
    for (NSString *ch in chars) {
        NSArray<NSNumber *> *bits = imeRenderGlyph(ch, G);
        float *ink = (float *)malloc((size_t)N * sizeof(float));
        float *dist = (float *)malloc((size_t)N * sizeof(float));
        double hist[kIMEHistBins];
        for (NSInteger i = 0; i < N; i++) ink[i] = bits[i].floatValue;
        imeDistanceTransform(ink, dist, G);
        imeGradientHist(ink, G, hist);
        [arr addObject:@{@"ch": ch,
                         @"ink": [NSData dataWithBytes:ink length:(size_t)N * sizeof(float)],
                         @"dist": [NSData dataWithBytes:dist length:(size_t)N * sizeof(float)],
                         @"hist": [NSData dataWithBytes:hist length:sizeof(hist)]}];
        free(ink); free(dist);
    }
    self.templates = arr;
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
    NSInteger G = grid, N = G * G;
    float *uInk = (float *)malloc((size_t)N * sizeof(float));
    float *uDist = (float *)malloc((size_t)N * sizeof(float));
    for (NSInteger i = 0; i < N; i++) uInk[i] = bitmap[i].floatValue;
    imeDistanceTransform(uInk, uDist, G);

    NSInteger uCount = 0;
    for (NSInteger i = 0; i < N; i++) if (uInk[i] > 0.5f) uCount++;
    if (uCount < 2) { free(uInk); free(uDist); return @[]; }
    double uHist[kIMEHistBins];
    imeGradientHist(uInk, G, uHist);

    NSMutableArray<NSDictionary *> *scored = [NSMutableArray arrayWithCapacity:self.templates.count];
    for (NSInteger ti = 0; ti < (NSInteger)self.templates.count; ti++) {
        NSDictionary *tpl = self.templates[ti];
        const float *tInk = ((NSData *)tpl[@"ink"]).bytes;
        const float *tDist = ((NSData *)tpl[@"dist"]).bytes;
        const double *tHist = ((NSData *)tpl[@"hist"]).bytes;
        double a = 0, b = 0;
        NSInteger tCount = 0, inter = 0, uni = 0;
        for (NSInteger i = 0; i < N; i++) {
            BOOL ui = uInk[i] > 0.5f, ti = tInk[i] > 0.5f;
            if (ui) a += tDist[i];
            if (ti) { b += uDist[i]; tCount++; }
            if (ui && ti) inter++;
            if (ui || ti) uni++;
        }
        if (tCount == 0) continue;
        a /= (double)uCount;
        b /= (double)tCount;
        double iou = uni > 0 ? (double)inter / (double)uni : 0;
        double histDiff = 0.0;
        for (int k = 0; k < kIMEHistBins; k++) histDiff += fabs(uHist[k] - tHist[k]);
        double freqBonus = ti < 300 ? 0.18 * (1.0 - (double)ti / 300.0) : 0.0;
        double score = a * 0.55 + b * 0.45 + (1.0 - iou) * 1.2 + histDiff * 2.6 - freqBonus;
        [scored addObject:@{@"c": tpl[@"ch"], @"s": @(score)}];
    }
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

- (BOOL)imeSlot:(NSArray<NSArray<NSValue *> *> *)slot nearPoint:(CGPoint)p {
    CGFloat minX = CGFLOAT_MAX, minY = CGFLOAT_MAX, maxX = -CGFLOAT_MAX, maxY = -CGFLOAT_MAX;
    for (NSArray<NSValue *> *st in slot) {
        for (NSValue *v in st) {
            CGPoint q = v.CGPointValue;
            minX = MIN(minX, q.x); minY = MIN(minY, q.y);
            maxX = MAX(maxX, q.x); maxY = MAX(maxY, q.y);
        }
    }
    if (minX > maxX) return NO;
    CGFloat padX = MAX(36.0, self.bounds.size.width * 0.09);
    CGFloat padY = MAX(28.0, self.bounds.size.height * 0.12);
    return p.x >= minX - padX && p.x <= maxX + padX &&
           p.y >= minY - padY && p.y <= maxY + padY;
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
    // 同一字的连续笔画必须落进同一个 slot；按落笔位置 + 1.2 秒间隔判断，
    // 避免写「你」时被拆成多个字，也避免新起一笔把上一笔清空
    BOOL sameSlot = NO;
    if (self.slots.count > 0 && self.slots.count < 4 && self.lastLift &&
        [now timeIntervalSinceDate:self.lastLift] < 1.2 &&
        [self imeSlot:self.slots.lastObject nearPoint:p]) {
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
