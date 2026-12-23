#import "IMESkin.h"
#import "IMEStore.h"

static UIColor *imeRGB(CGFloat r, CGFloat g, CGFloat b) {
    return [UIColor colorWithRed:r/255.0 green:g/255.0 blue:b/255.0 alpha:1.0];
}

@implementation IMESkin

+ (NSArray<NSDictionary *> *)allSkins {
    return @[
        @{@"name": @"纯净白", @"kbd": imeRGB(244,246,249), @"key": [UIColor whiteColor],
          @"special": imeRGB(231,235,242), @"bar": [UIColor whiteColor],
          @"accent": imeRGB(0,122,255), @"text": imeRGB(28,32,38), @"sep": imeRGB(215,220,228),
          @"swatch": imeRGB(0,122,255)},
        @{@"name": @"晴空白", @"kbd": imeRGB(240,247,255), @"key": [UIColor whiteColor],
          @"special": imeRGB(219,234,255), @"bar": imeRGB(250,253,255),
          @"accent": imeRGB(47,124,246), @"text": imeRGB(26,42,66), @"sep": imeRGB(205,224,248),
          @"swatch": imeRGB(47,124,246)},
        @{@"name": @"薄荷白", @"kbd": imeRGB(241,251,246), @"key": [UIColor whiteColor],
          @"special": imeRGB(218,244,231), @"bar": imeRGB(250,255,252),
          @"accent": imeRGB(16,185,129), @"text": imeRGB(24,52,42), @"sep": imeRGB(203,233,218),
          @"swatch": imeRGB(16,185,129)},
        @{@"name": @"樱花粉白", @"kbd": imeRGB(255,246,249), @"key": [UIColor whiteColor],
          @"special": imeRGB(253,226,236), @"bar": imeRGB(255,251,253),
          @"accent": imeRGB(255,92,141), @"text": imeRGB(66,32,45), @"sep": imeRGB(246,215,228),
          @"swatch": imeRGB(255,92,141)},
        @{@"name": @"香槟白", @"kbd": imeRGB(255,251,243), @"key": [UIColor whiteColor],
          @"special": imeRGB(247,234,211), @"bar": imeRGB(255,253,248),
          @"accent": imeRGB(201,138,44), @"text": imeRGB(60,46,28), @"sep": imeRGB(238,222,195),
          @"swatch": imeRGB(201,138,44)}
    ];
}

+ (instancetype)shared {
    static IMESkin *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[IMESkin alloc] init]; });
    return inst;
}

- (NSInteger)index {
    NSInteger i = [IMEStore shared].skinIndex;
    NSArray *all = [IMESkin allSkins];
    return (i >= 0 && i < (NSInteger)all.count) ? i : 0;
}

- (NSDictionary *)current {
    return [IMESkin allSkins][self.index];
}

- (NSString *)name { return self.current[@"name"]; }
- (UIColor *)keyboardBg { return self.current[@"kbd"]; }
- (UIColor *)keyBg { return self.current[@"key"]; }
- (UIColor *)specialKeyBg { return self.current[@"special"]; }
- (UIColor *)barBg { return self.current[@"bar"]; }
- (UIColor *)accent { return self.current[@"accent"]; }
- (UIColor *)textColor { return self.current[@"text"]; }
- (UIColor *)separator { return self.current[@"sep"]; }

- (void)setIndex:(NSInteger)idx {
    NSArray *all = [IMESkin allSkins];
    if (idx < 0 || idx >= (NSInteger)all.count) idx = 0;
    [IMEStore shared].skinIndex = idx;
}

- (void)nextSkin {
    [self setIndex:(self.index + 1) % (NSInteger)[IMESkin allSkins].count];
}

@end
