//
//  BrandKit.m
//  品牌信息替换插件（运行时生效，不需要改原 App 二进制里的字符串）
//
//  配置：App 根目录 BrandKitConfig.json（由授权壳/会员后台写入）
//  {
//    "enable": true,
//    "old_domain": "old.example.com",
//    "new_domain": "new.example.com",
//    "old_brand":  "旧品牌名",
//    "new_brand":  "新品牌名",
//    "display_name": "新 App 显示名"
//  }
//
//  生效范围：
//    1. 界面文字：UILabel / UIButton / UITextField / UITextView / UIViewController.title /
//       UIAlertController 的标题与正文里的旧品牌 → 新品牌
//    2. 网络与链接：+[NSURL URLWithString:] / +[NSURL URLWithString:relativeToURL:] 里
//       的旧域名 → 新域名（接口、网页、图片地址全部自动改道）
//    3. Bundle 信息：CFBundleDisplayName / CFBundleName 返回 display_name
//
//  编译：clang -dynamiclib -arch arm64 -isysroot $SDK -miphoneos-version-min=13.0 \
//        -fobjc-arc -O2 -framework Foundation -framework UIKit tweak/BrandKit/BrandKit.m -o BrandKit.dylib
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static NSDictionary *gBKConfig = nil;
static BOOL gBKEnabled = NO;

static NSString *BKStr(NSString *key) {
    id v = gBKConfig[key];
    return [v isKindOfClass:[NSString class]] ? [(NSString *)v stringByTrimmingCharactersInSet:
                                                  [NSCharacterSet whitespaceAndNewlineCharacterSet]] : @"";
}

static void BKLoadConfig(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *p = [[NSBundle mainBundle] pathForResource:@"BrandKitConfig" ofType:@"json"];
        if (!p.length) {
            NSString *alt = [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"BrandKitConfig.json"];
            if ([[NSFileManager defaultManager] fileExistsAtPath:alt]) p = alt;
        }
        if (p.length) {
            NSData *d = [NSData dataWithContentsOfFile:p];
            id j = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
            if ([j isKindOfClass:[NSDictionary class]]) gBKConfig = (NSDictionary *)j;
        }
        if (!gBKConfig) gBKConfig = @{};
        id en = gBKConfig[@"enable"];
        gBKEnabled = en ? [en boolValue] : YES;
        NSLog(@"[BrandKit] loaded enable=%d config=%@", gBKEnabled, gBKConfig);
    });
}

static inline BOOL BKReady(void) {
    BKLoadConfig();
    return gBKEnabled && gBKConfig.count > 0;
}

/* 界面文字替换：旧品牌 → 新品牌，旧域名 → 新域名 */
static NSString *BKReplaceText(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || s.length == 0) return s;
    if (!BKReady()) return s;
    NSString *out = s;
    NSString *ob = BKStr(@"old_brand"), *nb = BKStr(@"new_brand");
    if (ob.length && ![ob isEqualToString:nb]) {
        out = [out stringByReplacingOccurrencesOfString:ob withString:nb];
    }
    NSString *od = BKStr(@"old_domain"), *nd = BKStr(@"new_domain");
    if (od.length && nd.length && ![od isEqualToString:nd]) {
        out = [out stringByReplacingOccurrencesOfString:od withString:nd];
    }
    return out;
}

/* 链接替换：旧域名 → 新域名 */
static NSString *BKReplaceURL(NSString *s) {
    if (![s isKindOfClass:[NSString class]] || s.length == 0) return s;
    if (!BKReady()) return s;
    NSString *od = BKStr(@"old_domain"), *nd = BKStr(@"new_domain");
    if (od.length && nd.length && ![od isEqualToString:nd]) {
        return [s stringByReplacingOccurrencesOfString:od withString:nd];
    }
    return s;
}

static void BRSwizzleInstance(Class cls, SEL orig, SEL swiz) {
    Method a = class_getInstanceMethod(cls, orig);
    Method b = class_getInstanceMethod(cls, swiz);
    if (a && b) method_exchangeImplementations(a, b);
}
static void BRSwizzleClass(Class cls, SEL orig, SEL swiz) {
    Method a = class_getClassMethod(cls, orig);
    Method b = class_getClassMethod(cls, swiz);
    if (a && b) method_exchangeImplementations(a, b);
}

#pragma mark - UILabel / UIButton / UITextField / UITextView / UIViewController

@implementation UILabel (BrandKit)
- (void)bk_setText:(NSString *)text {
    [self bk_setText:BKReplaceText(text)];
}
- (void)bk_setAttributedText:(NSAttributedString *)text {
    if (text && BKReady() && text.string.length) {
        NSAttributedString *n = [[NSAttributedString alloc] initWithString:BKReplaceText(text.string)
                                                                attributes:nil];
        /* 只在文字确实被替换时才重建，避免丢样式 */
        if (![n.string isEqualToString:text.string]) { [self bk_setAttributedText:n]; return; }
    }
    [self bk_setAttributedText:text];
}
@end

@implementation UIButton (BrandKit)
- (void)bk_setTitle:(NSString *)title forState:(UIControlState)state {
    [self bk_setTitle:BKReplaceText(title) forState:state];
}
@end

@implementation UITextField (BrandKit)
- (void)bk_setText:(NSString *)text {
    [self bk_setText:BKReplaceText(text)];
}
- (void)bk_setPlaceholder:(NSString *)text {
    [self bk_setPlaceholder:BKReplaceText(text)];
}
@end

@implementation UITextView (BrandKit)
- (void)bk_setText:(NSString *)text {
    [self bk_setText:BKReplaceText(text)];
}
@end

@implementation UIViewController (BrandKit)
- (void)bk_setTitle:(NSString *)title {
    [self bk_setTitle:BKReplaceText(title)];
}
@end

#pragma mark - NSURL / NSURLRequest

@implementation NSURL (BrandKit)
+ (NSURL *)bk_URLWithString:(NSString *)s {
    if (s == nil) return nil;
    return [self bk_URLWithString:BKReplaceURL(s)];
}
+ (NSURL *)bk_URLWithString:(NSString *)s relativeToURL:(NSURL *)base {
    if (s == nil) return nil;
    return [self bk_URLWithString:BKReplaceURL(s) relativeToURL:base];
}
@end

@implementation NSURLRequest (BrandKit)
+ (instancetype)bk_urlRequestWithURL:(NSURL *)URL {
    if (URL == nil) return nil;
    NSURL *u = [NSURL URLWithString:BKReplaceURL(URL.absoluteString)] ?: URL;
    return [self bk_urlRequestWithURL:u];
}
+ (instancetype)bk_requestWithURL:(NSURL *)URL cachePolicy:(NSURLRequestCachePolicy)p timeoutInterval:(NSTimeInterval)t {
    if (URL == nil) return nil;
    NSURL *u = [NSURL URLWithString:BKReplaceURL(URL.absoluteString)] ?: URL;
    return [self bk_requestWithURL:u cachePolicy:p timeoutInterval:t];
}
@end

#pragma mark - NSBundle 显示名

@implementation NSBundle (BrandKit)
- (id)bk_objectForInfoDictionaryKey:(NSString *)key {
    if (BKReady() && [key isKindOfClass:[NSString class]]) {
        NSString *dn = BKStr(@"display_name");
        if (dn.length) {
            if ([key isEqualToString:@"CFBundleDisplayName"] || [key isEqualToString:@"CFBundleName"]) {
                return dn;
            }
        }
    }
    return [self bk_objectForInfoDictionaryKey:key];
}
@end

#pragma mark - 入口

__attribute__((constructor))
static void BrandKitInit(void) {
    @autoreleasepool {
        BKLoadConfig();
        if (!gBKEnabled) {
            NSLog(@"[BrandKit] disabled by config");
            return;
        }
        BRSwizzleInstance([UILabel class], @selector(setText:), @selector(bk_setText:));
        BRSwizzleInstance([UILabel class], @selector(setAttributedText:), @selector(bk_setAttributedText:));
        BRSwizzleInstance([UIButton class], @selector(setTitle:forState:), @selector(bk_setTitle:forState:));
        BRSwizzleInstance([UITextField class], @selector(setText:), @selector(bk_setText:));
        BRSwizzleInstance([UITextField class], @selector(setPlaceholder:), @selector(bk_setPlaceholder:));
        BRSwizzleInstance([UITextView class], @selector(setText:), @selector(bk_setText:));
        BRSwizzleInstance([UIViewController class], @selector(setTitle:), @selector(bk_setTitle:));
        BRSwizzleClass([NSURL class], @selector(URLWithString:), @selector(bk_URLWithString:));
        BRSwizzleClass([NSURL class], @selector(URLWithString:relativeToURL:), @selector(bk_URLWithString:relativeToURL:));
        BRSwizzleClass([NSURLRequest class], @selector(requestWithURL:), @selector(bk_urlRequestWithURL:));
        BRSwizzleClass([NSURLRequest class], @selector(requestWithURL:cachePolicy:timeoutInterval:), @selector(bk_requestWithURL:cachePolicy:timeoutInterval:));
        BRSwizzleInstance([NSBundle class], @selector(objectForInfoDictionaryKey:), @selector(bk_objectForInfoDictionaryKey:));
        NSLog(@"[BrandKit] active old_brand=%@ -> %@ | old_domain=%@ -> %@ | display=%@",
              BKStr(@"old_brand"), BKStr(@"new_brand"), BKStr(@"old_domain"), BKStr(@"new_domain"), BKStr(@"display_name"));
    }
}
