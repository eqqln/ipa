//
//  ALLockViewController.m
//

#import "ALLockViewController.h"
#import "ALPasscodeView.h"
#import "ALKeypadView.h"
#import "ALStore.h"
#import "ALBiometric.h"

@interface ALLockViewController () <UITextFieldDelegate>

@property (nonatomic, strong) UIVisualEffectView *blur;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) ALPasscodeView *dots;
@property (nonatomic, strong) ALKeypadView *keypad;
@property (nonatomic, strong) UIButton *bioButton;
@property (nonatomic, strong) UIButton *settingsBtn;   /* 解锁页可见的「修改密码 / 设置」入口 */
@property (nonatomic, strong) UILabel *hintLabel;

@property (nonatomic, strong) NSMutableString *entered;
@property (nonatomic, strong) NSString *pendingFirstPass;
@property (nonatomic, assign) NSInteger stage;          /* setup: 0 输入 1 确认 */
@property (nonatomic, strong) NSTimer *countdownTimer;
@property (nonatomic, assign) BOOL busy;

/* 站点下发内容密码时启用：全屏 UI 不变，输入改为任意字符 */
@property (nonatomic, assign) BOOL externalMode;
@property (nonatomic, strong) UITextField *passField;
@property (nonatomic, strong) UIButton *confirmBtn;

@end

@implementation ALLockViewController

- (instancetype)initWithMode:(ALLockMode)mode {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _mode = mode;
        _entered = [NSMutableString string];
        _stage = 0;
    }
    return self;
}

- (BOOL)prefersStatusBarHidden { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    /* 站点下发了内容密码时，解锁页走「任意字符输入」分支 */
    self.externalMode = (self.mode == ALLockModeUnlock && [[ALStore shared] hasExternalLock]);
    [self buildUI];
    [self refreshForMode];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self startCountdownIfNeeded];
    if (self.externalMode) {
        [self.passField becomeFirstResponder];
        return;
    }
    if (self.mode == ALLockModeUnlock && [ALStore shared].bioEnabled && [ALBiometric available]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self tapBio]; });
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.countdownTimer invalidate];
    self.countdownTimer = nil;
}

#pragma mark - UI

- (UIColor *)accent { return [[ALStore shared] accentColor]; }

- (BOOL)isLightTheme {
    NSInteger t = [[ALStore shared] theme];
    if (t == 1) return YES;
    if (t == 0) return NO;
    if (@available(iOS 13.0, *)) {
        return self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    }
    return NO;
}

- (UIColor *)primaryText  { return [self isLightTheme] ? [UIColor colorWithWhite:0.10 alpha:1] : [UIColor whiteColor]; }
- (UIColor *)secondText   { return [self isLightTheme] ? [UIColor colorWithWhite:0.38 alpha:1] : [UIColor colorWithWhite:1.0 alpha:0.55]; }

- (void)buildUI {
    self.view.backgroundColor = [self isLightTheme] ? [UIColor whiteColor] : [UIColor blackColor];

    /* 背景渐变 */
    CAGradientLayer *g = [CAGradientLayer layer];
    g.frame = [UIScreen mainScreen].bounds;
    if ([self isLightTheme]) {
        g.colors = @[(__bridge id)[UIColor colorWithWhite:0.98 alpha:1].CGColor,
                     (__bridge id)[UIColor colorWithWhite:0.90 alpha:1].CGColor];
    } else {
        g.colors = @[(__bridge id)[UIColor colorWithRed:0.05 green:0.06 blue:0.10 alpha:1].CGColor,
                     (__bridge id)[UIColor colorWithRed:0.01 green:0.01 blue:0.03 alpha:1].CGColor];
    }
    g.startPoint = CGPointMake(0.5, 0);
    g.endPoint   = CGPointMake(0.5, 1);
    [self.view.layer addSublayer:g];

    /* 图标 */
    UIImage *icon = nil;
    if (@available(iOS 13.0, *)) {
        icon = [UIImage systemImageNamed:@"lock.shield.fill"];
    }
    self.iconView = [[UIImageView alloc] initWithImage:icon];
    self.iconView.tintColor = [self accent];
    self.iconView.contentMode = UIViewContentModeScaleAspectFit;
    [self.view addSubview:self.iconView];

    /* 标题（长按 3 秒进设置） */
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.textAlignment = NSTextAlignmentCenter;
    self.titleLabel.font = [UIFont systemFontOfSize:23 weight:UIFontWeightSemibold];
    self.titleLabel.textColor = [self primaryText];
    self.titleLabel.userInteractionEnabled = YES;
    UILongPressGestureRecognizer *lp =
        [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(longPressTitle:)];
    lp.minimumPressDuration = 3.0;
    [self.titleLabel addGestureRecognizer:lp];
    [self.view addSubview:self.titleLabel];

    /* 副标题 */
    self.subtitleLabel = [[UILabel alloc] init];
    self.subtitleLabel.textAlignment = NSTextAlignmentCenter;
    self.subtitleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
    self.subtitleLabel.textColor = [self secondText];
    self.subtitleLabel.numberOfLines = 0;
    [self.view addSubview:self.subtitleLabel];

    /* 圆点 */
    self.dots = [[ALPasscodeView alloc] initWithFrame:CGRectZero];
    self.dots.tint = [self primaryText];
    [self.view addSubview:self.dots];

    /* 提示（错误信息） */
    self.hintLabel = [[UILabel alloc] init];
    self.hintLabel.textAlignment = NSTextAlignmentCenter;
    self.hintLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    self.hintLabel.textColor = [UIColor colorWithRed:0.95 green:0.32 blue:0.34 alpha:1];
    self.hintLabel.numberOfLines = 0;
    self.hintLabel.alpha = 0;
    [self.view addSubview:self.hintLabel];

    /* 键盘 */
    self.keypad = [[ALKeypadView alloc] initWithFrame:CGRectZero];
    self.keypad.tint = [self primaryText];
    __weak typeof(self) ws = self;
    self.keypad.onDigit  = ^(NSString *d) { [ws appendDigit:d]; };
    self.keypad.onDelete = ^{ [ws deleteDigit]; };
    self.keypad.onClear  = ^{ [ws clearAll]; };
    [self.view addSubview:self.keypad];

    /* 生物识别按钮 */
    self.bioButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.bioButton setTitleColor:[self accent] forState:UIControlStateNormal];
    self.bioButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    [self.bioButton addTarget:self action:@selector(tapBio) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.bioButton];

    /* 仅校验模式需要一个退出出口，否则进得去出不来 */
    if (self.mode == ALLockModeVerifyOnly) {
        UIButton *cancel = [UIButton buttonWithType:UIButtonTypeSystem];
        [cancel setTitle:@"取消" forState:UIControlStateNormal];
        [cancel setTitleColor:[self secondText] forState:UIControlStateNormal];
        cancel.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightRegular];
        cancel.frame = CGRectMake(20, 56, 60, 40);
        cancel.autoresizingMask = UIViewAutoresizingFlexibleRightMargin;
        [cancel addTarget:self action:@selector(tapCancel) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:cancel];
    }

    /* 解锁页右上角常驻设置入口：先校验当前密码，再进安全设置（改密码 / 位数 / 生物识别 / 主题 / 日志） */
    if (self.mode == ALLockModeUnlock && !self.externalMode) {
        UIButton *gear = [UIButton buttonWithType:UIButtonTypeSystem];
        [gear setTitle:@"⚙ 设置 / 修改密码" forState:UIControlStateNormal];
        [gear setTitleColor:[self accent] forState:UIControlStateNormal];
        gear.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        gear.contentHorizontalAlignment = UIControlContentHorizontalAlignmentRight;
        [gear addTarget:self action:@selector(tapSettings) forControlEvents:UIControlEventTouchUpInside];
        gear.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:gear];
        self.settingsBtn = gear;
    }

    /* 首次设密时允许在 4 位 / 6 位之间切换 */
    if (self.mode == ALLockModeSetup) {
        UIButton *sw = [UIButton buttonWithType:UIButtonTypeSystem];
        [sw setTitle:@"4 位 / 6 位" forState:UIControlStateNormal];
        [sw setTitleColor:[self secondText] forState:UIControlStateNormal];
        sw.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
        sw.frame = CGRectMake(self.view.bounds.size.width - 100, 56, 90, 40);
        sw.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        [sw addTarget:self action:@selector(toggleLength) forControlEvents:UIControlEventTouchUpInside];
        [self.view addSubview:sw];
    }

    [self installConstraints];

    if (self.externalMode) [self buildExternalInput];
}

#pragma mark - 站点密码输入区

- (void)buildExternalInput {
    self.keypad.hidden = YES;
    self.dots.hidden = YES;
    self.hintLabel.textAlignment = NSTextAlignmentCenter;

    UITextField *tf = [[UITextField alloc] init];
    tf.secureTextEntry = YES;
    tf.textAlignment = NSTextAlignmentCenter;
    tf.textColor = [self primaryText];
    tf.font = [UIFont systemFontOfSize:20 weight:UIFontWeightMedium];
    tf.backgroundColor = [[self primaryText] colorWithAlphaComponent:0.07];
    tf.layer.cornerRadius = 12;
    tf.layer.borderWidth = 1;
    tf.layer.borderColor = [[self primaryText] colorWithAlphaComponent:0.22].CGColor;
    tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
    tf.autocorrectionType = UITextAutocorrectionTypeNo;
    tf.spellCheckingType = UITextSpellCheckingTypeNo;
    tf.returnKeyType = UIReturnKeyGo;
    tf.placeholder = @"输入密码";
    tf.delegate = self;
    self.passField = tf;
    [self.view addSubview:tf];

    UIButton *ok = [UIButton buttonWithType:UIButtonTypeSystem];
    [ok setTitle:@"确定" forState:UIControlStateNormal];
    [ok setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    ok.backgroundColor = [self accent];
    ok.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    ok.layer.cornerRadius = 12;
    [ok addTarget:self action:@selector(submitExternal) forControlEvents:UIControlEventTouchUpInside];
    self.confirmBtn = ok;
    [self.view addSubview:ok];

    tf.translatesAutoresizingMaskIntoConstraints = NO;
    ok.translatesAutoresizingMaskIntoConstraints = NO;
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [tf.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [tf.topAnchor constraintEqualToAnchor:self.subtitleLabel.bottomAnchor constant:40],
        [tf.widthAnchor constraintEqualToConstant:264],
        [tf.heightAnchor constraintEqualToConstant:50],

        [ok.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [ok.topAnchor constraintEqualToAnchor:tf.bottomAnchor constant:18],
        [ok.widthAnchor constraintEqualToConstant:264],
        [ok.heightAnchor constraintEqualToConstant:50],
    ]];
    (void)safe;
}

- (void)submitExternal {
    [self.passField resignFirstResponder];
    NSString *code = self.passField.text ?: @"";
    if (code.length == 0) {
        [self showHint:@"请输入密码" persist:NO];
        return;
    }
    if (self.busy) return;
    self.busy = YES;

    ALStore *st = [ALStore shared];
    if ([st verifyExternalPasscode:code]) {
        [st setFailCount:0];
        [st setLockUntil:0];
        [st audit:@"解锁成功" detail:@"站点内容密码"];
        [self succeed];
        return;
    }

    NSInteger fails = [st failCount] + 1;
    [st setFailCount:fails];
    double backoff = 0;
    if (fails >= [st externalMaxFail]) {
        backoff = [st externalLockSeconds];
        [st setLockUntil:[[NSDate date] timeIntervalSince1970] + backoff];
        [st setFailCount:0];
    }
    [st audit:@"解锁失败" detail:[NSString stringWithFormat:@"站点密码错误 · 第 %ld 次%@",
                                (long)fails,
                                backoff > 0 ? [NSString stringWithFormat:@" · 锁 %@", ALFormatDuration(backoff)] : @""]];
    self.passField.text = @"";
    [self.dots shake];
    UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleHeavy];
    [h impactOccurred];
    [self showHint:@"密码错误" persist:NO];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        self.busy = NO;
        [self updateLockState];
    });
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [self submitExternal];
    return YES;
}

- (void)installConstraints {
    for (UIView *v in @[self.iconView, self.titleLabel, self.subtitleLabel,
                        self.dots, self.hintLabel, self.keypad, self.bioButton]) {
        v.translatesAutoresizingMaskIntoConstraints = NO;
    }
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    NSMutableArray *cs = [NSMutableArray arrayWithArray:@[
        [self.iconView.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.iconView.topAnchor constraintEqualToAnchor:safe.topAnchor constant:44],
        [self.iconView.widthAnchor constraintEqualToConstant:52],
        [self.iconView.heightAnchor constraintEqualToConstant:52],

        [self.titleLabel.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.titleLabel.topAnchor constraintEqualToAnchor:self.iconView.bottomAnchor constant:18],

        [self.subtitleLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:32],
        [self.subtitleLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-32],
        [self.subtitleLabel.topAnchor constraintEqualToAnchor:self.titleLabel.bottomAnchor constant:8],

        [self.dots.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [self.dots.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [self.dots.topAnchor constraintEqualToAnchor:self.subtitleLabel.bottomAnchor constant:34],
        [self.dots.heightAnchor constraintEqualToConstant:30],

        [self.hintLabel.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:32],
        [self.hintLabel.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-32],
        [self.hintLabel.topAnchor constraintEqualToAnchor:self.dots.bottomAnchor constant:10],

        [self.bioButton.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [self.bioButton.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
        [self.bioButton.heightAnchor constraintEqualToConstant:34],

        [self.keypad.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [self.keypad.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [self.keypad.bottomAnchor constraintEqualToAnchor:self.bioButton.topAnchor constant:-8],
        [self.keypad.topAnchor constraintGreaterThanOrEqualToAnchor:self.hintLabel.bottomAnchor constant:12],
        [self.keypad.heightAnchor constraintEqualToAnchor:self.view.heightAnchor multiplier:0.44],
    ]];
    if (self.settingsBtn) {
        [cs addObjectsFromArray:@[
            [self.settingsBtn.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-18],
            [self.settingsBtn.topAnchor constraintEqualToAnchor:safe.topAnchor constant:6],
            [self.settingsBtn.heightAnchor constraintEqualToConstant:36],
        ]];
    }
    [NSLayoutConstraint activateConstraints:cs];
}

#pragma mark - 模式

- (void)refreshForMode {
    ALStore *st = [ALStore shared];
    switch (self.mode) {
        case ALLockModeUnlock:
            self.titleLabel.text = @"应用已锁定";
            if (self.externalMode) {
                self.subtitleLabel.text = [st externalPrompt] ?: @"请输入密码查看内容";
            } else {
                self.subtitleLabel.text = [NSString stringWithFormat:@"请输入 %ld 位密码", (long)[st passLength]];
            }
            break;
        case ALLockModeSetup:
            self.titleLabel.text = @"设置应用密码";
            self.subtitleLabel.text = [NSString stringWithFormat:@"请设置 %ld 位数字密码", (long)[st passLength]];
            break;
        case ALLockModeChange:
            self.titleLabel.text = @"修改密码";
            self.subtitleLabel.text = @"请先输入当前密码";
            break;
        case ALLockModeVerifyOnly:
            self.titleLabel.text = @"验证身份";
            self.subtitleLabel.text = @"请输入当前密码";
            break;
    }
    [self.dots rebuildWithLength:[st passLength]];
    [self.entered setString:@""];
    [self.dots setFilledCount:0 animated:NO];
    [self updateBioButton];
    [self updateLockState];
}

- (void)updateBioButton {
    /* 站点内容密码模式下禁用生物识别：生物解锁会绕过站点密码校验 */
    BOOL show = (self.mode == ALLockModeUnlock)
                && !self.externalMode
                && [ALStore shared].bioEnabled
                && [ALBiometric available];
    self.bioButton.hidden = !show;
    if (show) {
        [self.bioButton setTitle:[NSString stringWithFormat:@"使用%@解锁", [ALBiometric biometryName]]
                        forState:UIControlStateNormal];
    }
}

#pragma mark - 锁定状态

- (void)updateLockState {
    ALStore *st = [ALStore shared];
    double rem = [st remainingLockSeconds];
    if (rem > 0) {
        self.keypad.userInteractionEnabled = NO;
        self.keypad.alpha = 0.35;
        self.passField.enabled = NO;
        self.confirmBtn.enabled = NO;
        self.bioButton.enabled = NO;
        self.subtitleLabel.text = [NSString stringWithFormat:@"已锁定，%@后可重试", ALFormatDuration(rem)];
        [self showHint:[NSString stringWithFormat:@"连续输错 %ld 次", (long)[st failCount]] persist:YES];
    } else {
        self.keypad.userInteractionEnabled = YES;
        self.keypad.alpha = 1.0;
        self.passField.enabled = YES;
        self.confirmBtn.enabled = YES;
        self.bioButton.enabled = YES;
        if (self.mode == ALLockModeUnlock) {
            if (self.externalMode) {
                self.subtitleLabel.text = [st externalPrompt] ?: @"请输入密码查看内容";
            } else {
                self.subtitleLabel.text = [NSString stringWithFormat:@"请输入 %ld 位密码", (long)[st passLength]];
            }
        }
    }
}

- (void)startCountdownIfNeeded {
    [self.countdownTimer invalidate];
    if ([[ALStore shared] remainingLockSeconds] <= 0) return;
    __weak typeof(self) ws = self;
    self.countdownTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *t) {
        [ws updateLockState];
        if ([[ALStore shared] remainingLockSeconds] <= 0) {
            [t invalidate];
            ws.countdownTimer = nil;
            [ws hideHint];
        }
    }];
}

#pragma mark - 输入

- (void)appendDigit:(NSString *)d {
    if (self.busy) return;
    if ([[ALStore shared] remainingLockSeconds] > 0) return;
    if (self.entered.length >= (NSUInteger)[[ALStore shared] passLength]) return;
    [self.entered appendString:d];
    [self.dots setFilledCount:self.entered.length animated:YES];
    [self hideHint];
    if (self.entered.length == (NSUInteger)[[ALStore shared] passLength]) {
        self.busy = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.12 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self submit]; });
    }
}

- (void)deleteDigit {
    if (self.busy || self.entered.length == 0) return;
    [self.entered deleteCharactersInRange:NSMakeRange(self.entered.length - 1, 1)];
    [self.dots setFilledCount:self.entered.length animated:YES];
    [self hideHint];
}

- (void)clearAll {
    if (self.busy) return;
    [self.entered setString:@""];
    [self.dots setFilledCount:0 animated:YES];
    [self hideHint];
}

#pragma mark - 提交

- (void)submit {
    NSString *code = [self.entered copy];
    ALStore *st = [ALStore shared];

    switch (self.mode) {
        case ALLockModeUnlock: {
            if ([st verifyPasscode:code]) {
                [st setFailCount:0];
                [st setLockUntil:0];
                [st audit:@"解锁成功" detail:@"数字密码"];
                [self succeed];
            } else {
                [self failWithCode:code reason:@"密码错误"];
            }
            break;
        }
        case ALLockModeVerifyOnly: {
            if ([st verifyPasscode:code]) {
                [st audit:@"身份验证" detail:@"通过"];
                [self succeed];
            } else {
                [self failWithCode:code reason:@"密码错误"];
            }
            break;
        }
        case ALLockModeChange: {
            if (self.stage == 0) {
                if ([st verifyPasscode:code]) {
                    self.stage = 1;
                    self.subtitleLabel.text = [NSString stringWithFormat:@"请设置新的 %ld 位密码", (long)[st passLength]];
                    [self resetInput];
                } else {
                    [self failWithCode:code reason:@"当前密码错误"];
                }
            } else if (self.stage == 1) {
                if (![self isStrongEnough:code]) {
                    [self rejectWeak:code];
                } else {
                    self.pendingFirstPass = code;
                    self.stage = 2;
                    self.subtitleLabel.text = @"请再次输入新密码";
                    [self resetInput];
                }
            } else {
                if ([code isEqualToString:self.pendingFirstPass]) {
                    [st setPasscode:code];
                    [st setFailCount:0];
                    [st audit:@"修改密码" detail:@"成功"];
                    [self succeed];
                } else {
                    self.stage = 1;
                    self.pendingFirstPass = nil;
                    self.subtitleLabel.text = @"两次输入不一致，请重新设置新密码";
                    [self failWithCode:code reason:@"两次输入不一致"];
                }
            }
            break;
        }
        case ALLockModeSetup: {
            if (self.stage == 0) {
                if (![self isStrongEnough:code]) {
                    [self rejectWeak:code];
                } else {
                    self.pendingFirstPass = code;
                    self.stage = 1;
                    self.subtitleLabel.text = @"请再次输入确认";
                    [self resetInput];
                }
            } else {
                if ([code isEqualToString:self.pendingFirstPass]) {
                    [st setPasscode:code];
                    [st markInited];
                    [st setFailCount:0];
                    [st audit:@"首次设密" detail:@"成功"];
                    [self succeed];
                } else {
                    self.stage = 0;
                    self.pendingFirstPass = nil;
                    self.subtitleLabel.text = [NSString stringWithFormat:@"两次输入不一致，请重新设置 %ld 位密码", (long)[st passLength]];
                    [self failWithCode:code reason:@"两次输入不一致"];
                }
            }
            break;
        }
    }
}

- (void)succeed {
    self.busy = NO;
    UINotificationFeedbackGenerator *h = [[UINotificationFeedbackGenerator alloc] init];
    [h notificationOccurred:UINotificationFeedbackTypeSuccess];
    [self.dots setTint:[UIColor colorWithRed:0.20 green:0.78 blue:0.45 alpha:1.0]];
    if (self.onSuccess) self.onSuccess();
}

- (void)failWithCode:(NSString *)code reason:(NSString *)reason {
    self.busy = NO;
    ALStore *st = [ALStore shared];
    if (self.mode == ALLockModeUnlock || self.mode == ALLockModeVerifyOnly) {
        NSInteger fails = [st failCount] + 1;
        [st setFailCount:fails];
        double backoff = ALBackoffSeconds(fails);
        if (backoff > 0) {
            [st setLockUntil:[[NSDate date] timeIntervalSince1970] + backoff];
        }
        [st audit:@"解锁失败" detail:[NSString stringWithFormat:@"%@ · 第 %ld 次 · 锁 %@",
                                    reason, (long)fails, ALFormatDuration(backoff)]];
    } else {
        [st audit:@"输入错误" detail:reason];
    }
    [self.dots shake];
    [self.dots flashError];
    [self.entered setString:@""];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self.dots setFilledCount:0 animated:NO];
        self.busy = NO;
        [self updateLockState];
    });
    [self showHint:reason persist:NO];
}

- (void)resetInput {
    self.busy = NO;
    [self.entered setString:@""];
    [self.dots setFilledCount:0 animated:NO];
    [self hideHint];
}

#pragma mark - 强度

- (BOOL)isStrongEnough:(NSString *)code {
    if (code.length != (NSUInteger)[[ALStore shared] passLength]) return NO;
    /* 全相同 */
    NSMutableSet *uniq = [NSMutableSet setWithCapacity:code.length];
    for (NSUInteger i = 0; i < code.length; i++) {
        [uniq addObject:[code substringWithRange:NSMakeRange(i, 1)]];
    }
    if (uniq.count == 1) return NO;
    /* 顺子（含倒序） */
    BOOL asc = YES, desc = YES;
    for (NSUInteger i = 1; i < code.length; i++) {
        int a = [code characterAtIndex:i - 1] - '0';
        int b = [code characterAtIndex:i] - '0';
        if (b != a + 1) asc = NO;
        if (b != a - 1) desc = NO;
    }
    if (asc || desc) return NO;
    /* 常见弱口令 */
    NSArray *weak = @[@"1234", @"4321", @"0000", @"1111", @"1212",
                      @"123456", @"654321", @"000000", @"111111",
                      @"112233", @"520520", @"131452", @"147258"];
    if ([weak containsObject:code]) return NO;
    return YES;
}

- (void)rejectWeak:(NSString *)code {
    self.busy = NO;
    [self.dots shake];
    [self.dots flashError];
    [self.entered setString:@""];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.45 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self.dots setFilledCount:0 animated:NO];
        self.busy = NO;
    });
    [self showHint:@"密码过弱：不能全相同、连续顺子或常见弱口令" persist:NO];
}

#pragma mark - 提示

- (void)showHint:(NSString *)text persist:(BOOL)persist {
    self.hintLabel.text = text;
    [UIView animateWithDuration:0.2 animations:^{ self.hintLabel.alpha = 1; }];
    if (!persist) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.6 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ [self hideHint]; });
    }
}

- (void)hideHint {
    if ([[ALStore shared] remainingLockSeconds] > 0) return;
    [UIView animateWithDuration:0.2 animations:^{ self.hintLabel.alpha = 0; }];
}

#pragma mark - 生物识别

- (void)tapBio {
    if (self.mode != ALLockModeUnlock) return;
    if ([[ALStore shared] remainingLockSeconds] > 0) return;
    __weak typeof(self) ws = self;
    [ALBiometric authenticate:[NSString stringWithFormat:@"解锁 %@",
                               [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleDisplayName"] ?: @"应用"]
                   completion:^(BOOL ok, NSString *err) {
        if (ok) {
            [[ALStore shared] setFailCount:0];
            [[ALStore shared] setLockUntil:0];
            [[ALStore shared] audit:@"解锁成功" detail:[ALBiometric biometryName]];
            [ws succeed];
        } else if (err.length) {
            [ws showHint:err persist:NO];
        }
    }];
}

#pragma mark - 设置入口

- (void)tapCancel {
    if (self.onCancel) self.onCancel();
}

- (void)toggleLength {
    NSInteger cur = [[ALStore shared] passLength];
    NSInteger next = (cur == 4) ? 6 : 4;
    [[NSUserDefaults standardUserDefaults] setInteger:next forKey:kALKeyLength];
    [[NSUserDefaults standardUserDefaults] synchronize];
    self.stage = 0;
    self.pendingFirstPass = nil;
    [self refreshForMode];
}

- (void)tapSettings {
    /* 右上角「设置 / 修改密码」入口：和长按标题一样，先校验当前密码再进设置 */
    if (self.mode != ALLockModeUnlock || self.externalMode) return;
    [self requestSettingsEntry];
}

- (void)requestSettingsEntry {
    /* 先校验身份，再进设置 */
    ALLockViewController *v = [[ALLockViewController alloc] initWithMode:ALLockModeVerifyOnly];
    __weak ALLockViewController *wv = v;
    __weak typeof(self) ws = self;
    v.onSuccess = ^{
        [wv dismissViewControllerAnimated:YES completion:^{
            if (ws.onRequestSettings) ws.onRequestSettings();
        }];
    };
    v.onCancel = ^{ [wv dismissViewControllerAnimated:YES completion:nil]; };
    v.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:v animated:YES completion:nil];
}

- (void)longPressTitle:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (self.mode != ALLockModeUnlock) return;
    UIImpactFeedbackGenerator *h = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [h impactOccurred];

    /* 站点内容密码模式下，密码由站点统一管理，App 内不提供修改入口 */
    if (self.externalMode) {
        [self showHint:@"密码由站点统一管理，如需修改请回到会员空间重新设置并重新生成安装包" persist:NO];
        return;
    }
    [self requestSettingsEntry];
}

@end
