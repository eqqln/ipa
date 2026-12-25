//
//  AccountViewController.m
//

#import "AccountViewController.h"
#import "MemberAPI.h"

@interface AccountViewController () <UITextFieldDelegate>
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *planLabel;
@property (nonatomic, strong) UILabel *detailLabel;
@property (nonatomic, strong) UITextField *userField;
@property (nonatomic, strong) UITextField *passField;
@property (nonatomic, strong) UIButton *loginBtn;
@property (nonatomic, strong) UIButton *registerBtn;
@property (nonatomic, strong) UIButton *logoutBtn;
@property (nonatomic, strong) UIButton *portalBtn;
@end

@implementation AccountViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.96 green:0.97 blue:0.99 alpha:1];
    [self buildUI];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refresh)
                                                 name:kMemberDidChangeNotification object:nil];
    [self refresh];
    [self syncProfile];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)buildUI {
    CGFloat W = self.view.bounds.size.width;
    CGFloat y = 54;

    UILabel *title = [UILabel new];
    title.frame = CGRectMake(20, y, W - 120, 34);
    title.text = @"👤 会员账号";
    title.font = [UIFont boldSystemFontOfSize:22];
    [self.view addSubview:title];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(W - 80, y, 60, 34);
    [close setTitle:@"关闭" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont systemFontOfSize:16];
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];
    y += 44;

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(16, y, W - 32, 104)];
    card.backgroundColor = [UIColor whiteColor];
    card.layer.cornerRadius = 12;
    [self.view addSubview:card];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, W - 64, 24)];
    self.statusLabel.font = [UIFont boldSystemFontOfSize:16];
    [card addSubview:self.statusLabel];

    self.planLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 40, W - 64, 22)];
    self.planLabel.font = [UIFont systemFontOfSize:14];
    self.planLabel.textColor = [UIColor colorWithRed:0.15 green:0.35 blue:0.75 alpha:1];
    [card addSubview:self.planLabel];

    self.detailLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 64, W - 64, 32)];
    self.detailLabel.font = [UIFont systemFontOfSize:12];
    self.detailLabel.textColor = [UIColor grayColor];
    self.detailLabel.numberOfLines = 2;
    [card addSubview:self.detailLabel];
    y += 116;

    self.userField = [self fieldAt:&y placeholder:@"会员账号（至少 3 位）"];
    self.passField = [self fieldAt:&y placeholder:@"登录密码（至少 6 位）"];
    self.passField.secureTextEntry = YES;

    CGFloat bw = (W - 32 - 10) / 2.0;
    self.loginBtn = [self button:@"登 录" color:[UIColor colorWithRed:0.15 green:0.42 blue:0.85 alpha:1]];
    self.loginBtn.frame = CGRectMake(16, y, bw, 46);
    [self.loginBtn addTarget:self action:@selector(loginTapped) forControlEvents:UIControlEventTouchUpInside];
    self.registerBtn = [self button:@"免费注册" color:[UIColor colorWithRed:0.20 green:0.60 blue:0.35 alpha:1]];
    self.registerBtn.frame = CGRectMake(26 + bw, y, bw, 46);
    [self.registerBtn addTarget:self action:@selector(registerTapped) forControlEvents:UIControlEventTouchUpInside];
    y += 56;

    self.logoutBtn = [self button:@"退出当前账号" color:[UIColor colorWithRed:0.55 green:0.55 blue:0.6 alpha:1]];
    self.logoutBtn.frame = CGRectMake(16, y, W - 32, 42);
    [self.logoutBtn addTarget:self action:@selector(logoutTapped) forControlEvents:UIControlEventTouchUpInside];
    y += 54;

    self.portalBtn = [self button:@"🌐 打开前台会员中心（注册/登录/套餐/插件）" color:[UIColor colorWithRed:0.12 green:0.45 blue:0.42 alpha:1]];
    self.portalBtn.frame = CGRectMake(16, y, W - 32, 42);
    [self.portalBtn addTarget:self action:@selector(openPortal) forControlEvents:UIControlEventTouchUpInside];
    y += 54;

    UILabel *tip = [[UILabel alloc] initWithFrame:CGRectMake(20, y, W - 40, 150)];
    tip.numberOfLines = 0;
    tip.font = [UIFont systemFontOfSize:12.5];
    tip.textColor = [UIColor darkGrayColor];
    tip.text = @"插件权限（按账号套餐）：\n• 普通会员（免费注册即得）：全部插件都能添加 —— 添加授权码、去广告、滑动返回、超级防闪退、应用锁、防调试、授权防封、品牌信息替换\n• VIP / SVIP / 超级会员：在套餐内可自定义插件配置、指定功能免授权、更多生成次数\n• 登录后自动拉取应用密钥并带入站点授权码，不需要后台管理员账号\n\n套餐与生成次数：点下面「🌐 打开前台会员中心」或在浏览器打开 https://ipa.shengka.net/space.html 登录同一账号下单，支付后回到这里点开账号页即自动同步。";
    [self.view addSubview:tip];
}

- (UITextField *)fieldAt:(CGFloat *)y placeholder:(NSString *)ph {
    CGFloat W = self.view.bounds.size.width;
    UITextField *f = [[UITextField alloc] initWithFrame:CGRectMake(16, *y, W - 32, 44)];
    f.borderStyle = UITextBorderStyleRoundedRect;
    f.backgroundColor = [UIColor whiteColor];
    f.placeholder = ph;
    f.font = [UIFont systemFontOfSize:15];
    f.autocapitalizationType = UITextAutocapitalizationTypeNone;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.delegate = self;
    [self.view addSubview:f];
    *y += 44 + 10;
    return f;
}

- (UIButton *)button:(NSString *)title color:(UIColor *)color {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    b.backgroundColor = color;
    b.layer.cornerRadius = 9;
    [self.view addSubview:b];
    return b;
}

- (void)refresh {
    MemberProfile *p = [MemberAPI shared].profile;
    if (p.loggedIn) {
        self.statusLabel.text = [NSString stringWithFormat:@"已登录：%@", p.username ?: @""];
        self.planLabel.text = [NSString stringWithFormat:@"当前套餐：%@（到期 %@）", p.levelName ?: @"免费版", p.expireText ?: @"—"];
        NSArray *caps = p.capabilityNames ?: @[];
        self.detailLabel.text = caps.count ? [NSString stringWithFormat:@"套餐权益：%@", [caps componentsJoinedByString:@" / "]] : @"套餐权益：基础功能";
        self.logoutBtn.hidden = NO;
        self.userField.text = p.username;
    } else {
        self.statusLabel.text = @"未登录（游客）";
        self.planLabel.text = @"任意注册用户可添加全部插件（按套餐给自定义 / 免授权权益）";
        self.detailLabel.text = @"";
        self.logoutBtn.hidden = YES;
    }
}

- (void)syncProfile {
    if ([MemberAPI shared].token.length == 0) return;
    [[MemberAPI shared] refreshProfile:^(BOOL ok, NSString *msg) {
        if (!ok) NSLog(@"[MemberAPI] refresh failed: %@", msg);
        [self refresh];
    }];
}

- (void)closeTapped {
    if (self.onClose) self.onClose();
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)loginTapped {
    [self.view endEditing:YES];
    self.loginBtn.enabled = NO;
    [[MemberAPI shared] loginUser:self.userField.text password:self.passField.text completion:^(BOOL ok, NSString *msg) {
        self.loginBtn.enabled = YES;
        self.detailLabel.text = msg;
        [self refresh];
        if (ok) self.passField.text = @"";
    }];
}

- (void)registerTapped {
    [self.view endEditing:YES];
    self.registerBtn.enabled = NO;
    [[MemberAPI shared] registerUser:self.userField.text password:self.passField.text completion:^(BOOL ok, NSString *msg) {
        self.registerBtn.enabled = YES;
        self.detailLabel.text = msg;
        [self refresh];
        if (ok) self.passField.text = @"";
    }];
}

- (void)logoutTapped {
    [[MemberAPI shared] logout];
    [self refresh];
}

- (void)openPortal {
    NSString *base = [MemberAPI shared].server ?: @"https://ipa.shengka.net";
    NSString *urlStr = [base stringByAppendingString:@"/space.html"];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

@end
