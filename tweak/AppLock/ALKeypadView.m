//
//  ALKeypadView.m
//

#import "ALKeypadView.h"
#import <AudioToolbox/AudioToolbox.h>

@interface ALKeypadView ()
@property (nonatomic, strong) NSMutableArray<UIButton *> *keys;
@end

@implementation ALKeypadView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _keys = [NSMutableArray array];
        _tint = [UIColor whiteColor];
        _showClear = YES;
        self.backgroundColor = [UIColor clearColor];
        [self buildKeys];
    }
    return self;
}

- (void)buildKeys {
    NSArray *titles = @[@"1", @"2", @"3",
                        @"4", @"5", @"6",
                        @"7", @"8", @"9",
                        @"清空", @"0", @"⌫"];
    for (NSString *t in titles) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.tag = [titles indexOfObject:t];
        b.titleLabel.font = [UIFont systemFontOfSize:[t isEqualToString:@"清空"] ? 15 : 30
                                             weight:UIFontWeightLight];
        [b setTitle:t forState:UIControlStateNormal];
        [b addTarget:self action:@selector(tapKey:) forControlEvents:UIControlEventTouchUpInside];
        [b addTarget:self action:@selector(keyDown:) forControlEvents:UIControlEventTouchDown];
        [b addTarget:self action:@selector(keyUp:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
        [self addSubview:b];
        [_keys addObject:b];
    }
    [self applyTint];
}

- (void)applyTint {
    UIColor *t = self.tint ?: [UIColor whiteColor];
    for (UIButton *b in self._keys) {
        [b setTitleColor:t forState:UIControlStateNormal];
        b.backgroundColor = [t colorWithAlphaComponent:0.10];
        b.layer.borderColor = [t colorWithAlphaComponent:0.22].CGColor;
        b.layer.borderWidth = 1.0;
        b.layer.cornerRadius = 999;
        b.layer.masksToBounds = YES;
    }
}

- (void)setTint:(UIColor *)tint {
    _tint = tint;
    [self applyTint];
}

- (void)setShowClear:(BOOL)showClear {
    _showClear = showClear;
    UIButton *clear = self._keys[9];
    clear.hidden = !showClear;
    [clear setTitle:(showClear ? @"清空" : @"") forState:UIControlStateNormal];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat W = CGRectGetWidth(self.bounds);
    CGFloat H = CGRectGetHeight(self.bounds);
    CGFloat gapX = 22.0;
    CGFloat gapY = 16.0;
    CGFloat d = MIN((W - gapX * 2) / 3.0, (H - gapY * 3) / 4.0);
    d = MIN(d, 78.0);
    CGFloat gridW = d * 3 + gapX * 2;
    CGFloat gridH = d * 4 + gapY * 3;
    CGFloat ox = (W - gridW) / 2.0;
    CGFloat oy = (H - gridH) / 2.0;

    for (NSInteger i = 0; i < (NSInteger)self._keys.count; i++) {
        NSInteger row = i / 3, col = i % 3;
        UIButton *b = self._keys[i];
        b.frame = CGRectMake(ox + col * (d + gapX),
                             oy + row * (d + gapY),
                             d, d);
        b.layer.cornerRadius = d / 2.0;
        b.titleLabel.font = [UIFont systemFontOfSize:(i == 9 ? d * 0.26 : d * 0.40)
                                             weight:UIFontWeightLight];
    }
}

- (void)tapKey:(UIButton *)b {
    NSString *t = [b titleForState:UIControlStateNormal] ?: @"";
    AudioServicesPlaySystemSound(1104);   /* 轻点音效 */
    if ([t isEqualToString:@"⌫"]) {
        if (self.onDelete) self.onDelete();
        return;
    }
    if ([t isEqualToString:@"清空"]) {
        if (self.onClear) self.onClear();
        return;
    }
    if (t.length == 1 && self.onDigit) self.onDigit(t);
}

- (void)keyDown:(UIButton *)b {
    [UIView animateWithDuration:0.08 animations:^{
        b.transform = CGAffineTransformMakeScale(0.92, 0.92);
        b.backgroundColor = [self.tint colorWithAlphaComponent:0.26];
    }];
}

- (void)keyUp:(UIButton *)b {
    [UIView animateWithDuration:0.14 animations:^{
        b.transform = CGAffineTransformIdentity;
        b.backgroundColor = [self.tint colorWithAlphaComponent:0.10];
    }];
}

@end
