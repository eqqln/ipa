//
//  ALPasscodeView.m
//

#import "ALPasscodeView.h"

static const CGFloat kDotSize   = 15.0;
static const CGFloat kDotGap    = 26.0;

@interface ALPasscodeView ()
@property (nonatomic, strong) NSMutableArray<UIView *> *dots;
@end

@implementation ALPasscodeView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _dots  = [NSMutableArray array];
        _length = kALDefaultLength;
        _filled = 0;
        _tint   = [UIColor whiteColor];
        self.backgroundColor = [UIColor clearColor];
        [self rebuildWithLength:_length];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat total = _dots.count * kDotSize + (_dots.count - 1) * kDotGap;
    CGFloat x = (CGRectGetWidth(self.bounds) - total) / 2.0;
    CGFloat y = (CGRectGetHeight(self.bounds) - kDotSize) / 2.0;
    for (UIView *d in _dots) {
        d.frame = CGRectMake(x, y, kDotSize, kDotSize);
        d.layer.cornerRadius = kDotSize / 2.0;
        x += kDotSize + kDotGap;
    }
}

- (void)rebuildWithLength:(NSInteger)length {
    if (length != 4 && length != 6) length = kALDefaultLength;
    _length = length;
    for (UIView *d in _dots) [d removeFromSuperview];
    [_dots removeAllObjects];
    for (NSInteger i = 0; i < length; i++) {
        UIView *d = [[UIView alloc] initWithFrame:CGRectZero];
        d.layer.borderWidth = 1.5;
        d.layer.borderColor = [_tint colorWithAlphaComponent:0.45].CGColor;
        d.backgroundColor = [UIColor clearColor];
        [self addSubview:d];
        [_dots addObject:d];
    }
    _filled = 0;
    [self setNeedsLayout];
}

- (void)setTint:(UIColor *)tint {
    _tint = tint ?: [UIColor whiteColor];
    for (UIView *d in _dots) {
        d.layer.borderColor = [_tint colorWithAlphaComponent:0.45].CGColor;
    }
    [self setFilledCount:_filled animated:NO];
}

- (void)setFilledCount:(NSInteger)count animated:(BOOL)animated {
    _filled = MAX(0, MIN(count, (NSInteger)_dots.count));
    void (^apply)(void) = ^{
        for (NSInteger i = 0; i < (NSInteger)self->_dots.count; i++) {
            UIView *d = self->_dots[i];
            BOOL on = i < self->_filled;
            d.backgroundColor = on ? self->_tint : [UIColor clearColor];
            d.layer.borderColor = on ? self->_tint.CGColor
                                     : [self->_tint colorWithAlphaComponent:0.45].CGColor;
            d.transform = on ? CGAffineTransformMakeScale(1.08, 1.08) : CGAffineTransformIdentity;
        }
    };
    if (animated) {
        [UIView animateWithDuration:0.14 delay:0
                            options:UIViewAnimationOptionCurveEaseOut
                         animations:apply completion:nil];
    } else {
        apply();
    }
}

- (void)shake {
    CAKeyframeAnimation *a = [CAKeyframeAnimation animationWithKeyPath:@"transform.translation.x"];
    a.values = @[@0, @-12, @10, @-8, @6, @-4, @0];
    a.duration = 0.42;
    a.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    [self.layer addAnimation:a forKey:@"al.shake"];
    UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy];
    [h impactOccurred];
}

- (void)flashError {
    UIColor *old = _tint;
    UIColor *red = [UIColor colorWithRed:0.95 green:0.26 blue:0.28 alpha:1.0];
    for (UIView *d in _dots) {
        d.backgroundColor = red;
        d.layer.borderColor = red.CGColor;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self setTint:old];
        [self setFilledCount:0 animated:NO];
    });
}

@end
