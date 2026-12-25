//
//  ViewController.m
//  会员优先：登录会员 -> 自动拉取“我的应用” -> 选 IPA -> 勾插件 -> 注入 -> 导出
//
#import "ViewController.h"
#import "ServerAPI.h"
#import "IPAInjector.h"
#import "PluginCatalog.h"
#import "ConfigEditor.h"
#import "SignService.h"
#import "Config.h"
#import "MemberAPI.h"
#import "AccountViewController.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

@interface ViewController () <UITextFieldDelegate, UIDocumentPickerDelegate, UIPickerViewDataSource, UIPickerViewDelegate>

@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) NSMutableArray *flowItems;      // 顺序流式布局
@property (nonatomic, strong) NSMutableArray *appChipViews;   // 应用卡片
@property (nonatomic, strong) UILabel *memberLabel;
@property (nonatomic, strong) UIButton *accountBtn;
@property (nonatomic, strong) UIButton *portalBtn;
@property (nonatomic, strong) UIButton *brandBtn;
@property (nonatomic, strong) UILabel *memberAppsLabel;
@property (nonatomic, strong) UIButton *refreshAppsBtn;
@property (nonatomic, strong) UIButton *adminToggleBtn;
@property (nonatomic, strong) UITextField *serverField;
@property (nonatomic, strong) UITextField *userField;
@property (nonatomic, strong) UITextField *passField;
@property (nonatomic, strong) UIButton *connectBtn;
@property (nonatomic, strong) UILabel *appHint;
@property (nonatomic, strong) UIPickerView *appPicker;
@property (nonatomic, strong) NSArray *apps;
@property (nonatomic, strong) NSString *cookie;
@property (nonatomic, strong) NSString *ipaPath;
@property (nonatomic, strong) UILabel *ipaLabel;
@property (nonatomic, strong) UITextField *customKeyField;
@property (nonatomic, strong) UITextField *customSecretField;
@property (nonatomic, strong) UITextField *authCodeField;
@property (nonatomic, strong) UIButton *selectBtn;
@property (nonatomic, strong) UIButton *injectBtn;
@property (nonatomic, strong) UIButton *exportBtn;
@property (nonatomic, strong) UIButton *installBtn;
@property (nonatomic, strong) UITextField *signEndpointField;
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, strong) NSString *outputPath;
@property (nonatomic, strong) NSString *pickedAppKey;
@property (nonatomic, strong) NSString *pickedAppSecret;
@property (nonatomic, assign) BOOL fetchingApps;
@property (nonatomic, assign) BOOL showAdmin;   // 管理员通道，默认收起

// 插件多选
@property (nonatomic, strong) NSMutableDictionary *pluginOn;   // key -> @(BOOL)
@property (nonatomic, strong) NSMutableDictionary *pluginCfg;  // key -> NSDictionary（自定义配置）
@property (nonatomic, strong) NSMutableArray *pluginButtons;   // UIButton 数组
@property (nonatomic, strong) UIButton *selAllBtn;

@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.96 green:0.97 blue:0.99 alpha:1];
    self.title = @"IPA 插件助手";
    self.flowItems = [NSMutableArray array];
    self.appChipViews = [NSMutableArray array];
    self.pluginOn = [NSMutableDictionary dictionary];
    self.pluginCfg = [NSMutableDictionary dictionary];
    self.pluginButtons = [NSMutableArray array];
    self.showAdmin = NO;
    [self buildUI];
    [self loadSaved];
    [self refreshPluginUI];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(refreshMemberUI)
                                                 name:kMemberDidChangeNotification object:nil];
    [self refreshMemberUI];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refreshMemberUI];
    if ([MemberAPI shared].token.length) {
        __weak typeof(self) ws = self;
        [[MemberAPI shared] refreshProfile:^(BOOL ok, NSString *msg) { [ws refreshMemberUI]; }];
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - 流式布局

- (void)registerFlow:(UIView *)v height:(CGFloat)h gap:(CGFloat)g group:(NSString *)group {
    [self.scroll addSubview:v];
    NSMutableDictionary *it = [NSMutableDictionary dictionaryWithDictionary:@{@"v": v, @"h": @(h), @"g": @(g)}];
    if (group.length) it[@"group"] = group;
    [self.flowItems addObject:it];
}

- (void)registerFlow:(UIView *)v height:(CGFloat)h gap:(CGFloat)g {
    [self registerFlow:v height:h gap:g group:nil];
}

- (void)relayout {
    CGFloat W = self.view.bounds.size.width;
    CGFloat pad = 18, y = 20;
    for (NSDictionary *it in self.flowItems) {
        UIView *v = it[@"v"];
        if (v.hidden) continue;
        if ([it[@"overlay"] boolValue]) {                 // 叠在标题行右侧的小按钮
            v.frame = CGRectMake(W - pad - 90, y + [it[@"dy"] floatValue], 90, 30);
            continue;
        }
        CGFloat h = [it[@"h"] floatValue];
        CGFloat g = [it[@"g"] floatValue];
        v.frame = CGRectMake(pad, y, W - 2 * pad, h);
        y += h + g;
    }
    self.scroll.contentSize = CGSizeMake(W, MAX(y + 60, self.view.bounds.size.height + 1));
}

#pragma mark - 会员账号

- (NSString *)currentServer {
    NSString *s = [self.serverField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return s.length ? s : @"https://ipa.shengka.net";
}

- (void)refreshMemberUI {
    MemberProfile *p = [MemberAPI shared].profile;
    self.serverField.hidden = !self.showAdmin;
    self.userField.hidden   = !self.showAdmin;
    self.passField.hidden   = !self.showAdmin;
    self.connectBtn.hidden  = !self.showAdmin;
    self.appHint.hidden     = !self.showAdmin;
    self.appPicker.hidden   = !self.showAdmin;
    [self.adminToggleBtn setTitle:(self.showAdmin ? @"🔧 收起管理员通道（已解锁）" : @"🔑 管理员通道（输入口令展开后台登录）")
                         forState:UIControlStateNormal];

    if (p.loggedIn) {
        NSArray *ap = p.allowedPlugins.count ? p.allowedPlugins : [MemberAPI allowedKeysForLevel:p.level];
        NSString *exp = p.expireText.length ? p.expireText : @"—";
        if (exp.length > 10) exp = [exp substringFromIndex:5];   // MM-dd HH:mm
        self.memberLabel.text = [NSString stringWithFormat:@"👤 %@ · %@ · %@到期 · 可用插件 %lu",
                                 p.username ?: @"", p.levelName ?: @"普通会员", exp,
                                 (unsigned long)ap.count];
        [self.accountBtn setTitle:@"👤 会员中心：查看套餐 / 切换账号 / 退出" forState:UIControlStateNormal];
        self.memberAppsLabel.hidden = NO;
        self.refreshAppsBtn.hidden = NO;
        if (self.apps.count) {
            self.memberAppsLabel.text = [NSString stringWithFormat:@"✅ 已为会员 %@ 自动获取 %lu 个应用（点一下切换）：",
                                         p.username ?: @"", (unsigned long)self.apps.count];
        } else {
            self.memberAppsLabel.text = [NSString stringWithFormat:@"⏳ 正在用会员 %@ 身份自动获取你的应用…", p.username ?: @""];
            [self loadAppsAsMember];
        }
    } else {
        self.memberLabel.text = @"👤 会员未登录（点下面按钮免费注册 / 登录，登录后自动出应用）";
        [self.accountBtn setTitle:@"👤 会员登录 / 免费注册（登录后自动获取应用）" forState:UIControlStateNormal];
        self.memberAppsLabel.hidden = NO;
        self.memberAppsLabel.text = @"登录会员后，这里会自动列出你的应用（无需管理员账号）";
        self.refreshAppsBtn.hidden = YES;
        if (self.apps.count > 0) {
            self.apps = nil;
            [self.appPicker reloadAllComponents];
        }
        self.pickedAppKey = @"";
        self.pickedAppSecret = @"";
        [self rebuildAppChips];
    }
    [self refreshPluginUI];
    [self relayout];
}

- (void)openAccount {
    [self.view endEditing:YES];
    [MemberAPI shared].server = [self currentServer];
    AccountViewController *vc = [[AccountViewController alloc] init];
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:vc animated:YES completion:nil];
}

- (void)toggleAdmin {
    if (self.showAdmin) {
        self.showAdmin = NO;
        [self log:@"🔒 管理员通道已收起"];
        [self refreshMemberUI];
        [self relayout];
        return;
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"🔑 管理员通道"
                                                                message:@"输入管理员口令，展开后台登录界面（服务器 / 后台账号 / 后台密码 / 获取全部应用）。口令以网站后台「管理员口令」页面设置为准，默认 JY-ADMIN-8888"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
        tf.placeholder = @"管理员口令";
        tf.secureTextEntry = YES;
        tf.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    __weak typeof(self) ws = self;
    [ac addAction:[UIAlertAction actionWithTitle:@"解锁" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSString *pw = [ac.textFields.firstObject.text
                        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (pw.length == 0) { [ws log:@"❌ 请输入管理员口令"]; return; }
        [ws log:@"⏳ 正在向服务器校验管理员口令…"];
        MemberAPI *ma = [MemberAPI shared];
        ma.server = [ws currentServer];
        [ma verifyAdminPass:pw completion:^(BOOL ok, BOOL reachable) {
            if (!reachable) {
                /* 服务器不可达：回退内置默认口令，离线也能解锁 */
                if ([pw isEqualToString:kAdminPassphrase]) {
                    ws.showAdmin = YES;
                    [ws refreshMemberUI];
                    [ws relayout];
                    [ws log:@"🔓 管理员通道已解锁（网络不可达，已用内置默认口令校验）"];
                } else {
                    [ws log:@"❌ 管理员口令不正确（网络不可达，仅内置默认口令可离线解锁）"];
                }
                return;
            }
            if (ok) {
                ws.showAdmin = YES;
                [ws refreshMemberUI];
                [ws relayout];
                [ws log:@"🔓 管理员通道已解锁：填后台账号 / 后台密码后可登录后台并拉取全部应用（管理员全部插件可用）"];
            } else {
                [ws log:@"❌ 管理员口令不正确（可在网站后台「管理员口令」页面查看 / 一键生成 / 重置）"];
            }
        }];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (BOOL)hasAdminSession {
    return self.cookie.length > 0;
}

- (BOOL)pluginAllowed:(NSString *)key {
    if ([MemberAPI shared].profile.loggedIn) return [[MemberAPI shared] isPluginAllowed:key];
    if ([self hasAdminSession]) return YES;   /* 管理员后台登录后全开 */
    return NO;
}

#pragma mark - 应用卡片（会员自动获取）

- (void)rebuildAppChips {
    for (UIView *v in self.appChipViews) [v removeFromSuperview];
    [self.appChipViews removeAllObjects];
    NSMutableArray *keep = [NSMutableArray array];
    for (NSDictionary *it in self.flowItems) {
        if (![it[@"group"] isEqualToString:@"chip"]) [keep addObject:it];
    }
    self.flowItems = keep;

    NSArray *list = self.apps ?: @[];
    for (NSInteger i = 0; i < (NSInteger)list.count; i++) {
        NSDictionary *a = list[i];
        NSString *nm = a[@"name"] ?: @"未命名";
        NSString *ak = a[@"app_key"] ?: @"";
        BOOL sel = (ak.length > 0 && [self.pickedAppKey isEqualToString:ak]);
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.titleLabel.font = [UIFont systemFontOfSize:14 weight:(sel ? UIFontWeightBold : UIFontWeightRegular)];
        b.titleLabel.adjustsFontSizeToFitWidth = YES;
        b.titleLabel.minimumScaleFactor = 0.6;
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 12, 0, 10);
        [b setTitle:[NSString stringWithFormat:@"%@ %@ · %@", sel ? @"✅" : @"▫️", nm, ak]
           forState:UIControlStateNormal];
        [b setTitleColor:(sel ? [UIColor whiteColor] : [UIColor colorWithRed:0.12 green:0.32 blue:0.62 alpha:1])
                forState:UIControlStateNormal];
        b.backgroundColor = sel ? [UIColor colorWithRed:0.15 green:0.45 blue:0.85 alpha:1] : [UIColor whiteColor];
        b.layer.cornerRadius = 9;
        b.layer.borderWidth = 1;
        b.layer.borderColor = [UIColor colorWithRed:0.75 green:0.82 blue:0.93 alpha:1].CGColor;
        b.tag = 2000 + i;
        [b addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self registerFlow:b height:44 gap:6 group:@"chip"];
        [self.appChipViews addObject:b];
    }
    /* 把应用卡片挪回「我的应用」标题下方 */
    NSMutableArray *chips = [NSMutableArray array];
    NSMutableArray *rest = [NSMutableArray array];
    for (NSDictionary *it in self.flowItems) {
        if ([it[@"group"] isEqualToString:@"chip"]) [chips addObject:it];
        else [rest addObject:it];
    }
    NSInteger at = 0;
    for (NSInteger i = 0; i < (NSInteger)rest.count; i++) {
        if (rest[i][@"v"] == self.refreshAppsBtn) { at = i + 1; break; }
    }
    NSMutableArray *ordered = [rest mutableCopy];
    for (NSInteger i = 0; i < (NSInteger)chips.count; i++) [ordered insertObject:chips[i] atIndex:at + i];
    self.flowItems = ordered;
}

- (void)chipTapped:(UIButton *)b {
    NSInteger i = b.tag - 2000;
    if (i < 0 || i >= (NSInteger)self.apps.count) return;
    [self pickAppAtIndex:i];
    [self rebuildAppChips];
    [self relayout];
}

#pragma mark - BrandKit 品牌信息替换设置（可视化，不再藏在长按 JSON 里）

- (void)editBrandKit {
    NSDictionary *p = [PluginCatalog pluginForKey:@"brandkit"];
    NSMutableDictionary *cur = [[self configForPlugin:p] mutableCopy] ?: [NSMutableDictionary dictionary];
    __weak typeof(self) ws = self;
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"🏷 品牌信息替换（BrandKit）"
                                                                message:@"把目标 App 里的旧域名/旧品牌名，在运行时无条件替换成你的新品牌；留空的字段不生效。改完记得在插件区勾选「品牌信息替换」。"
                                                         preferredStyle:UIAlertControllerStyleAlert];
    NSArray *fields = @[@"old_domain", @"new_domain", @"old_brand", @"new_brand", @"display_name"];
    NSArray *phs = @[@"旧域名 old_domain，如 old.com", @"新域名 new_domain，如 new.com",
                     @"旧品牌名 old_brand，如 旧名字", @"新品牌名 new_brand，如 新名字",
                     @"App 显示名称 display_name（选填）"];
    for (NSInteger i = 0; i < fields.count; i++) {
        NSString *k = fields[i];
        [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.placeholder = phs[i];
            tf.text = [cur[k] isKindOfClass:[NSString class]] ? cur[k] : @"";
            tf.autocapitalizationType = UITextAutocapitalizationTypeNone;
            tf.autocorrectionType = UITextAutocorrectionTypeNo;
            tf.font = [UIFont systemFontOfSize:13];
        }];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a) {
        NSMutableDictionary *cfg = [NSMutableDictionary dictionary];
        cfg[@"enable"] = @YES;
        for (NSInteger i = 0; i < fields.count; i++) {
            UITextField *tf = ac.textFields[i];
            cfg[fields[i]] = tf.text ?: @"";
        }
        ws.pluginCfg[@"brandkit"] = cfg;
        [ws savePluginCfg];
        ws.pluginOn[@"brandkit"] = @YES;
        [ws savePluginState];
        [ws refreshPluginUI];
        [ws log:[NSString stringWithFormat:@"🏷 品牌替换已保存：%@ → %@ ｜ %@ → %@ ｜ 显示名 %@",
                 cfg[@"old_brand"], cfg[@"new_brand"], cfg[@"old_domain"], cfg[@"new_domain"], cfg[@"display_name"]]];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

#pragma mark - 界面构建

- (void)buildUI {
    CGFloat W = [UIScreen mainScreen].bounds.size.width;

    self.scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [self.view addSubview:self.scroll];

    UILabel *title = [UILabel new];
    title.text = @"🧩 IPA 插件注入工作台";
    title.font = [UIFont boldSystemFontOfSize:20];
    [self registerFlow:title height:34 gap:8];

    UILabel *tip = [UILabel new];
    tip.text = @"登录会员即用：登录后自动获取你的应用与授权码，选 IPA → 勾插件 → 一键注入并导出成品。";
    tip.font = [UIFont systemFontOfSize:13];
    tip.textColor = [UIColor darkGrayColor];
    tip.numberOfLines = 0;
    [self registerFlow:tip height:38 gap:8];

    // 会员账号区
    self.memberLabel = [UILabel new];
    self.memberLabel.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    self.memberLabel.textColor = [UIColor colorWithRed:0.15 green:0.25 blue:0.45 alpha:1];
    self.memberLabel.adjustsFontSizeToFitWidth = YES;
    self.memberLabel.minimumScaleFactor = 0.7;
    self.memberLabel.text = @"👤 会员未登录";
    [self registerFlow:self.memberLabel height:20 gap:6];

    self.accountBtn = [self makeButtonTitle:@"👤 会员登录 / 免费注册（登录后自动获取应用）"
                                   color:[UIColor colorWithRed:0.20 green:0.30 blue:0.55 alpha:1]];
    [self.accountBtn addTarget:self action:@selector(openAccount) forControlEvents:UIControlEventTouchUpInside];
    [self registerFlow:self.accountBtn height:44 gap:8];

    self.portalBtn = [self makeButtonTitle:@"🌐 前台会员中心（注册 / 登录 / 套餐 / 插件工具）"
                                     color:[UIColor colorWithRed:0.12 green:0.45 blue:0.42 alpha:1]];
    self.portalBtn.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.portalBtn.titleLabel.minimumScaleFactor = 0.75;
    [self.portalBtn addTarget:self action:@selector(openMemberPortal) forControlEvents:UIControlEventTouchUpInside];
    [self registerFlow:self.portalBtn height:44 gap:8];

    self.brandBtn = [self makeButtonTitle:@"🏷 品牌信息替换设置（BrandKit：域名 / 品牌 / 显示名）"
                                    color:[UIColor colorWithRed:0.35 green:0.30 blue:0.60 alpha:1]];
    self.brandBtn.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.brandBtn.titleLabel.minimumScaleFactor = 0.75;
    [self.brandBtn addTarget:self action:@selector(editBrandKit) forControlEvents:UIControlEventTouchUpInside];
    [self registerFlow:self.brandBtn height:44 gap:12];

    // “我的应用”（会员自动获取）
    self.memberAppsLabel = [UILabel new];
    self.memberAppsLabel.font = [UIFont boldSystemFontOfSize:13];
    self.memberAppsLabel.textColor = [UIColor colorWithRed:0.08 green:0.35 blue:0.25 alpha:1];
    self.memberAppsLabel.numberOfLines = 2;
    self.memberAppsLabel.text = @"登录会员后，这里会自动列出你的应用（无需管理员账号）";
    [self registerFlow:self.memberAppsLabel height:34 gap:6];

    self.refreshAppsBtn = [self makeButtonTitle:@"🔄 重新获取我的应用（会员身份）"
                                          color:[UIColor colorWithRed:0.10 green:0.48 blue:0.72 alpha:1]];
    self.refreshAppsBtn.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [self.refreshAppsBtn addTarget:self action:@selector(forceReloadApps) forControlEvents:UIControlEventTouchUpInside];
    [self registerFlow:self.refreshAppsBtn height:40 gap:12 group:@"refresh"];

    // 管理员通道（可选，默认收起）
    self.adminToggleBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.adminToggleBtn setTitle:@"🔧 管理员通道（可选，普通用户不用点）" forState:UIControlStateNormal];
    self.adminToggleBtn.titleLabel.font = [UIFont systemFontOfSize:12.5];
    [self.adminToggleBtn setTitleColor:[UIColor colorWithRed:0.42 green:0.45 blue:0.52 alpha:1] forState:UIControlStateNormal];
    self.adminToggleBtn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    [self.adminToggleBtn addTarget:self action:@selector(toggleAdmin) forControlEvents:UIControlEventTouchUpInside];
    [self registerFlow:self.adminToggleBtn height:32 gap:8 group:@"admin"];

    // 管理员才用得到的输入区（默认隐藏）
    self.serverField = [self makeField:@"验证服务器地址 https://ipa.shengka.net"];
    self.userField   = [self makeField:@"后台账号（管理员）"];
    self.passField   = [self makeField:@"后台密码（管理员）"];
    self.passField.secureTextEntry = YES;

    self.connectBtn = [self makeButtonTitle:@"① 管理员登录并获取应用（可选）"
                                     color:[UIColor colorWithRed:0.15 green:0.42 blue:0.85 alpha:1]];
    [self.connectBtn addTarget:self action:@selector(connectServer) forControlEvents:UIControlEventTouchUpInside];
    [self registerFlow:self.connectBtn height:44 gap:10];

    self.appHint = [UILabel new];
    self.appHint.text = @"② 选择授权应用（管理员通道）";
    self.appHint.font = [UIFont boldSystemFontOfSize:13];
    [self registerFlow:self.appHint height:24 gap:4];

    self.appPicker = [[UIPickerView alloc] init];
    self.appPicker.dataSource = self;
    self.appPicker.delegate = self;
    self.appPicker.backgroundColor = [UIColor whiteColor];
    self.appPicker.layer.cornerRadius = 8;
    [self registerFlow:self.appPicker height:120 gap:12];

    // 手动密钥区
    UILabel *manual = [UILabel new];
    manual.text = @"我的应用密钥（登录会员自动带入，也可手填）";
    manual.font = [UIFont systemFontOfSize:12];
    manual.textColor = [UIColor darkGrayColor];
    [self registerFlow:manual height:22 gap:4];

    self.customKeyField    = [self makeField:@"AppKey  如 AK_xxxx"];
    self.customSecretField = [self makeField:@"AppSecret"];
    self.authCodeField     = [self makeField:@"授权码 / 卡密（选填，写入授权插件）"];
    self.signEndpointField = [self makeField:@"分发签名服务地址（选填，如 https://sign.xxx.com）"];
    [self registerFlow:self.signEndpointField height:42 gap:10 group:@"sign"];

    // IPA 选择
    self.selectBtn = [self makeButtonTitle:@"③ 选择要加插件的 IPA 文件"
                                     color:[UIColor colorWithRed:0.2 green:0.6 blue:0.35 alpha:1]];
    [self.selectBtn addTarget:self action:@selector(selectIPA) forControlEvents:UIControlEventTouchUpInside];
    [self registerFlow:self.selectBtn height:44 gap:8];

    self.ipaLabel = [UILabel new];
    self.ipaLabel.text = @"未选择 IPA";
    self.ipaLabel.font = [UIFont systemFontOfSize:13];
    self.ipaLabel.textColor = [UIColor darkGrayColor];
    [self registerFlow:self.ipaLabel height:30 gap:10];

    // 插件多选区
    [self buildPluginSection];

    UIButton *authBtn = [self makeButtonTitle:@"🔐 添加授权码（一键导出带激活验证的 IPA）"
                                        color:[UIColor colorWithRed:0.55 green:0.20 blue:0.75 alpha:1]];
    [authBtn addTarget:self action:@selector(addAuthOnly) forControlEvents:UIControlEventTouchUpInside];
    [self registerFlow:authBtn height:44 gap:10];

    self.injectBtn = [self makeButtonTitle:@"⑤ 一键注入所选插件"
                                     color:[UIColor colorWithRed:0.85 green:0.45 blue:0.1 alpha:1]];
    [self.injectBtn addTarget:self action:@selector(injectIPA) forControlEvents:UIControlEventTouchUpInside];
    [self registerFlow:self.injectBtn height:44 gap:10];

    self.exportBtn = [self makeButtonTitle:@"⑥ 导出成品 IPA 到文件（备用）"
                                     color:[UIColor colorWithRed:0.45 green:0.45 blue:0.5 alpha:1]];
    [self.exportBtn addTarget:self action:@selector(exportIPA) forControlEvents:UIControlEventTouchUpInside];
    self.exportBtn.enabled = NO;
    [self registerFlow:self.exportBtn height:44 gap:10];

    self.installBtn = [self makeButtonTitle:@"⑦ 自动签名并一键安装到手机 ⭐"
                                      color:[UIColor colorWithRed:0.85 green:0.15 blue:0.35 alpha:1]];
    [self.installBtn addTarget:self action:@selector(installIPA) forControlEvents:UIControlEventTouchUpInside];
    self.installBtn.enabled = NO;
    [self registerFlow:self.installBtn height:44 gap:12];

    // 日志
    self.logView = [[UITextView alloc] init];
    self.logView.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1];
    self.logView.textColor = [UIColor colorWithRed:0.5 green:1 blue:0.6 alpha:1];
    self.logView.font = [UIFont fontWithName:@"Menlo" size:12] ?: [UIFont systemFontOfSize:12];
    self.logView.editable = NO;
    self.logView.layer.cornerRadius = 8;
    self.logView.text = @"日志输出：\n";
    [self registerFlow:self.logView height:190 gap:10];

    [self relayout];
}

#pragma mark - 插件多选区
- (void)buildPluginSection {
    UILabel *h = [UILabel new];
    h.text = @"④ 选择要植入的插件（可多选）";
    h.font = [UIFont boldSystemFontOfSize:13];
    [self registerFlow:h height:24 gap:0];

    self.selAllBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.selAllBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.selAllBtn setTitle:@"全选" forState:UIControlStateNormal];
    [self.selAllBtn addTarget:self action:@selector(toggleAllPlugins) forControlEvents:UIControlEventTouchUpInside];
    [self.scroll addSubview:self.selAllBtn];
    [self.flowItems addObject:@{@"v": self.selAllBtn, @"overlay": @YES, @"dy": @(-29)}];

    UILabel *sub = [UILabel new];
    sub.text = @"点一行勾选 / 取消，长按可编辑该插件的 JSON 配置";
    sub.font = [UIFont systemFontOfSize:11];
    sub.textColor = [UIColor grayColor];
    [self registerFlow:sub height:18 gap:6];

    NSArray *all = [PluginCatalog plugins];
    for (NSInteger i = 0; i < (NSInteger)all.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = 1000 + i;
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        b.titleEdgeInsets = UIEdgeInsetsMake(0, 10, 0, 8);
        b.contentEdgeInsets = UIEdgeInsetsMake(4, 0, 4, 0);
        b.layer.cornerRadius = 8;
        b.layer.borderWidth = 1;
        b.titleLabel.font = [UIFont systemFontOfSize:13];
        b.titleLabel.numberOfLines = 2;
        b.titleLabel.textAlignment = NSTextAlignmentLeft;
        [b addTarget:self action:@selector(togglePlugin:) forControlEvents:UIControlEventTouchUpInside];

        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc]
                                            initWithTarget:self action:@selector(longPressPlugin:)];
        lp.minimumPressDuration = 0.5;
        [b addGestureRecognizer:lp];

        [self registerFlow:b height:46 gap:6];
        [self.pluginButtons addObject:b];
    }
}

#pragma mark - 通用控件
- (UITextField *)makeField:(NSString *)ph {
    UITextField *f = [UITextField new];
    f.borderStyle = UITextBorderStyleRoundedRect;
    f.placeholder = ph;
    f.font = [UIFont systemFontOfSize:14];
    f.autocapitalizationType = UITextAutocapitalizationTypeNone;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.delegate = self;
    [self registerFlow:f height:42 gap:8];
    return f;
}

- (UIButton *)makeButtonTitle:(NSString *)t color:(UIColor *)c {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:t forState:UIControlStateNormal];
    b.backgroundColor = c;
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    b.layer.cornerRadius = 8;
    return b;
}

#pragma mark - 插件 UI 状态

- (void)refreshPluginUI {
    NSArray *all = [PluginCatalog plugins];
    NSInteger on = 0;
    for (NSInteger i = 0; i < (NSInteger)all.count; i++) {
        NSDictionary *p = all[i];
        BOOL sel = [self.pluginOn[p[@"key"]] boolValue];
        if (sel) on++;
        if (i >= (NSInteger)self.pluginButtons.count) continue;
        UIButton *b = self.pluginButtons[i];
        NSString *mark = sel ? @"☑" : @"☐";
        BOOL custom = [self.pluginCfg[p[@"key"]] isKindOfClass:[NSDictionary class]];
        BOOL allowed = [self pluginAllowed:p[@"key"]];
        NSString *desc = p[@"desc"];
        if (custom) desc = [desc stringByAppendingString:@"  · 已自定义"];
        if (!allowed) {
            if ([MemberAPI shared].profile.loggedIn)
                desc = [desc stringByAppendingString:@"  🔒 当前套餐不含（升级解锁）"];
            else
                desc = [desc stringByAppendingString:@"  🔒 请登录会员或输入管理员口令"];
        }
        NSString *t = [NSString stringWithFormat:@"%@ %@\n    %@", mark, p[@"name"], desc];
        [b setTitle:t forState:UIControlStateNormal];
        [b setTitleColor:(sel ? [UIColor colorWithRed:0.08 green:0.32 blue:0.72 alpha:1]
                              : [UIColor colorWithWhite:0.42 alpha:1])
                forState:UIControlStateNormal];
        b.backgroundColor = sel ? [UIColor colorWithRed:0.87 green:0.93 blue:1 alpha:1]
                                : [UIColor whiteColor];
        b.layer.borderColor = (sel ? [UIColor colorWithRed:0.30 green:0.58 blue:0.95 alpha:1]
                                   : [UIColor colorWithWhite:0.86 alpha:1]).CGColor;
    }
    [self.selAllBtn setTitle:(on == (NSInteger)all.count ? @"全不选" : @"全选")
                    forState:UIControlStateNormal];
}

- (void)togglePlugin:(UIButton *)b {
    NSArray *all = [PluginCatalog plugins];
    NSInteger i = b.tag - 1000;
    if (i < 0 || i >= (NSInteger)all.count) return;
    NSString *k = all[i][@"key"];
    BOOL now = ![self.pluginOn[k] boolValue];
    if (now && ![self pluginAllowed:k]) {
        if ([MemberAPI shared].profile.loggedIn) {
            [self log:[NSString stringWithFormat:@"🔒 「%@」不在当前会员套餐内：普通会员可用 添加授权码 / 去广告 / 滑动返回，开通 VIP / SVIP 解锁更多插件（会员空间可升级）",
                       all[i][@"name"]]];
        } else {
            [self log:[NSString stringWithFormat:@"🔒 「%@」需要先登录会员，或点「🔑 管理员通道」输入口令解锁后台登录后使用",
                       all[i][@"name"]]];
        }
        return;
    }
    self.pluginOn[k] = @(now);
    [self savePluginState];
    [self refreshPluginUI];
    [self log:[NSString stringWithFormat:@"%@ %@", now ? @"➕ 勾选" : @"➖ 取消", all[i][@"name"]]];
}

- (void)toggleAllPlugins {
    NSArray *all = [PluginCatalog plugins];
    NSInteger on = 0;
    for (NSDictionary *p in all) if ([self.pluginOn[p[@"key"]] boolValue]) on++;
    BOOL target = (on != (NSInteger)all.count);
    for (NSDictionary *p in all) {
        /* 全选只选当前会员套餐可用的插件，套餐外的保持不选 */
        if (target && ![self pluginAllowed:p[@"key"]]) { self.pluginOn[p[@"key"]] = @NO; continue; }
        self.pluginOn[p[@"key"]] = @(target);
    }
    [self savePluginState];
    [self refreshPluginUI];
    [self log:target ? @"➕ 已全选全部插件" : @"➖ 已全部取消"];
}

- (void)savePluginState {
    NSMutableArray *keys = [NSMutableArray array];
    for (NSString *k in self.pluginOn) if ([self.pluginOn[k] boolValue]) [keys addObject:k];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:keys forKey:kStoredPluginsKey];
    [ud synchronize];
}

- (void)savePluginCfg {
    NSData *d = [NSJSONSerialization dataWithJSONObject:self.pluginCfg options:0 error:nil];
    NSString *s = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : @"{}";
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:s forKey:kStoredPluginCfgKey];
    [ud synchronize];
}

- (void)loadPluginState {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSArray *keys = [ud arrayForKey:kStoredPluginsKey];
    if (!keys) {
        self.pluginOn[@"verify"] = @YES;
    } else {
        for (NSString *k in keys) self.pluginOn[k] = @YES;
    }

    NSString *cfgStr = [ud stringForKey:kStoredPluginCfgKey];
    if (cfgStr.length) {
        NSData *d = [cfgStr dataUsingEncoding:NSUTF8StringEncoding];
        id obj = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:nil] : nil;
        if ([obj isKindOfClass:[NSDictionary class]]) {
            NSDictionary *dict = (NSDictionary *)obj;
            for (NSString *k in dict) {
                if ([dict[k] isKindOfClass:[NSDictionary class]]) {
                    self.pluginCfg[k] = [dict[k] mutableCopy];
                }
            }
        }
    }
}

#pragma mark - 长按编辑插件配置
- (void)longPressPlugin:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIButton *b = (UIButton *)g.view;
    NSInteger i = b.tag - 1000;
    NSArray *all = [PluginCatalog plugins];
    if (i < 0 || i >= (NSInteger)all.count) return;

    NSDictionary *p = all[i];
    if ([p[@"key"] isEqualToString:@"verify"]) {
        [self log:@"🔐 授权验证插件的配置由 AppKey / AppSecret / 服务器地址统一生成，无需编辑 JSON"];
        return;
    }
    NSDictionary *cur = [self configForPlugin:p];
    __weak typeof(self) weak = self;
    [ConfigEditor presentFrom:self
                        title:p[@"name"]
                         json:cur
                       onSave:^(NSDictionary *json) {
        weak.pluginCfg[p[@"key"]] = [json mutableCopy];
        [weak savePluginCfg];
        [weak refreshPluginUI];
        [weak log:[NSString stringWithFormat:@"✏️ 已更新「%@」配置，共 %lu 个字段",
                   p[@"name"], (unsigned long)json.count]];
    }];
}

#pragma mark - 各插件配置

- (NSDictionary *)configForPlugin:(NSDictionary *)p {
    NSMutableDictionary *cfg = [p[@"defaultJson"] mutableCopy] ?: [NSMutableDictionary dictionary];

    NSDictionary *custom = self.pluginCfg[p[@"key"]];
    if ([custom isKindOfClass:[NSDictionary class]]) {
        [cfg addEntriesFromDictionary:custom];
    }

    NSString *authCode = [self.authCodeField.text
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    if ([p[@"key"] isEqualToString:@"authguard"]) {
        NSString *srv = [self currentServer];
        NSString *key = self.pickedAppKey.length ? self.pickedAppKey : (self.customKeyField.text ?: @"");
        NSString *sec = self.pickedAppSecret.length ? self.pickedAppSecret : (self.customSecretField.text ?: @"");
        if (srv.length) cfg[@"api_base"] = srv;
        if (key.length) cfg[@"app_key"] = key;
        if (sec.length) cfg[@"app_secret"] = sec;
        cfg[@"require_auth"] = @YES;
        if (authCode.length) {
            cfg[@"license"] = authCode;
            cfg[@"auth_code"] = authCode;
        }
    }
    return cfg;
}

#pragma mark - 本地配置存取
- (void)loadSaved {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    self.serverField.text = [ud stringForKey:kStoredServerKey] ?: @"https://ipa.shengka.net";
    self.userField.text   = [ud stringForKey:kStoredUserKey] ?: @"";
    self.passField.text   = [ud stringForKey:kStoredPassKey] ?: @"";
    self.customKeyField.text    = [ud stringForKey:kStoredAppKeyKey] ?: @"";
    self.customSecretField.text = [ud stringForKey:kStoredSecretKey] ?: @"";
    self.signEndpointField.text = [ud stringForKey:kStoredSignEndpointKey] ?: @"";
    self.authCodeField.text     = [ud stringForKey:kStoredAuthCodeKey] ?: @"";
    self.cookie = [ud stringForKey:kStoredCookieKey] ?: @"";
    [self loadPluginState];
}
- (void)saveServerAndUser {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:self.serverField.text ?: @"" forKey:kStoredServerKey];
    [ud setObject:self.userField.text ?: @"" forKey:kStoredUserKey];
    [ud setObject:self.passField.text ?: @"" forKey:kStoredPassKey];
    [ud synchronize];
}

#pragma mark - 日志
- (void)log:(NSString *)msg {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDateFormatter *f = [NSDateFormatter new];
        f.dateFormat = @"HH:mm:ss";
        NSString *line = [NSString stringWithFormat:@"\n[%@] %@", [f stringFromDate:[NSDate date]], msg];
        self.logView.text = [self.logView.text stringByAppendingString:line];
        [self.logView scrollRangeToVisible:NSMakeRange(self.logView.text.length, 0)];
    });
}

#pragma mark - 打开前台会员中心（网页版：注册 / 登录 / 套餐 / 插件工具）
- (void)openMemberPortal {
    NSString *base = [self currentServer];
    NSString *urlStr = [base stringByAppendingString:@"/space.html"];
    NSURL *url = [NSURL URLWithString:urlStr];
    if (url) [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
    [self log:[@"🌐 正在打开前台会员中心：" stringByAppendingString:urlStr]];
}

#pragma mark - 会员自动获取应用（无需后台账号）
- (void)forceReloadApps {
    self.apps = nil;
    self.pickedAppKey = @"";
    self.pickedAppSecret = @"";
    [self rebuildAppChips];
    [self refreshMemberUI];
    [self loadAppsAsMember];
}

- (void)loadAppsAsMember {
    MemberAPI *ma = [MemberAPI shared];
    ma.server = [self currentServer];
    if (!ma.profile.loggedIn) {
        [self log:@"🔒 请先点上方「👤 会员登录 / 免费注册」登录会员，登录后自动出应用，不需要后台账号"];
        return;
    }
    if (self.fetchingApps) return;
    self.fetchingApps = YES;
    [self log:@"⏳ 正在用会员身份自动获取你的应用…"];
    __weak typeof(self) weak = self;
    [ma fetchAppsWithCompletion:^(BOOL ok, NSArray *apps, NSDictionary *extra, NSString *msg) {
        weak.fetchingApps = NO;
        if (!ok) {
            [weak log:[@"❌ " stringByAppendingString:msg ?: @"获取应用列表失败，点「🔄 重新获取我的应用」重试"]];
            weak.memberAppsLabel.text = @"❌ 获取应用失败，点下面「🔄 重新获取我的应用」";
            [weak relayout];
            return;
        }
        if (!apps.count) {
            [weak log:@"⚠️ 你名下暂无可用应用，请联系站点添加授权应用"];
            weak.memberAppsLabel.text = @"⚠️ 暂无可用应用";
            [weak relayout];
            return;
        }
        weak.apps = apps;
        [weak.appPicker reloadAllComponents];
        NSInteger pick = 0;
        for (NSInteger i = 0; i < (NSInteger)apps.count; i++) {
            NSString *nm = [NSString stringWithFormat:@"%@", apps[i][@"name"] ?: @""];
            if ([nm isEqualToString:@"ipa"]) { pick = i; break; }
        }
        [weak pickAppAtIndex:pick];
        [weak rebuildAppChips];
        weak.memberAppsLabel.text = [NSString stringWithFormat:@"✅ 已为会员 %@ 自动获取 %lu 个应用（点一下切换）：",
                                     [MemberAPI shared].profile.username ?: @"",
                                     (unsigned long)apps.count];
        [weak log:[NSString stringWithFormat:@"✅ 会员 %@（%@）已自动获取 %lu 个应用，可用插件 %lu 个，授权码已自动带入",
                   [MemberAPI shared].profile.username ?: @"",
                   [MemberAPI shared].profile.levelName ?: @"普通会员",
                   (unsigned long)apps.count,
                   (unsigned long)([MemberAPI shared].profile.allowedPlugins.count ?: 8)]];
        NSString *lic = [extra[@"license"] isKindOfClass:[NSString class]] ? extra[@"license"] : @"";
        if (lic.length && weak.authCodeField.text.length == 0) {
            weak.authCodeField.text = lic;
            [[NSUserDefaults standardUserDefaults] setObject:lic forKey:kStoredAuthCodeKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }
        [weak refreshPluginUI];
        [weak relayout];
    }];
}

#pragma mark - 管理员通道（可选）
- (void)connectServer {
    [self.view endEditing:YES];
    if (self.serverField.text.length == 0) { [self log:@"⚠️ 请先填写服务器地址"]; return; }
    [self saveServerAndUser];
    MemberAPI *ma0 = [MemberAPI shared];
    ma0.server = [self currentServer];
    /* 会员已登录：一律走会员身份，自动获取应用 */
    if (ma0.profile.loggedIn) { [self loadAppsAsMember]; return; }
    [self log:@"用后台账号登录…"];
    self.connectBtn.enabled = NO;
    __weak typeof(self) weak = self;
    [ServerAPI loginToServer:self.serverField.text
                    username:self.userField.text
                    password:self.passField.text
                  completion:^(BOOL ok, NSString *cookie, NSString *msg) {
        if (!ok) {
            [weak log:[@"❌ " stringByAppendingString:msg ?: @"登录失败"]];
            dispatch_async(dispatch_get_main_queue(), ^{ weak.connectBtn.enabled = YES; });
            return;
        }
        weak.cookie = cookie;
        [weak refreshPluginUI];
        [[NSUserDefaults standardUserDefaults] setObject:cookie forKey:kStoredCookieKey];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [weak log:@"✅ 登录成功，拉取应用列表…"];
        [ServerAPI fetchAppsFromServer:weak.serverField.text
                                cookie:cookie
                            completion:^(BOOL ok2, NSArray *apps, NSString *msg2) {
            dispatch_async(dispatch_get_main_queue(), ^{
                weak.connectBtn.enabled = YES;
                if (!ok2 || apps.count == 0) {
                    [weak log:[@"⚠️ " stringByAppendingString:msg2 ?: @"暂无应用，请在后台创建"]];
                    return;
                }
                weak.apps = apps;
                [weak.appPicker reloadAllComponents];
                [weak log:[NSString stringWithFormat:@"✅ 获取到 %lu 个应用", (unsigned long)apps.count]];
                NSInteger pick = 0;
                for (NSInteger i = 0; i < (NSInteger)apps.count; i++) {
                    NSString *nm = [NSString stringWithFormat:@"%@", apps[i][@"name"] ?: @""];
                    if ([nm isEqualToString:@"ipa"]) { pick = i; break; }
                }
                [weak pickAppAtIndex:pick];
                [weak rebuildAppChips];
                [weak relayout];
            });
        }];
    }];
}

#pragma mark - 选择 IPA
- (void)selectIPA {
    UIDocumentPickerViewController *picker;
    if (@available(iOS 14.0, *)) {
        NSArray *types = @[ [UTType typeWithIdentifier:@"com.apple.itunes.ipa"],
                            [UTType typeWithIdentifier:@"public.item"] ];
        picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    } else {
        picker = [[UIDocumentPickerViewController alloc] initWithDocumentTypes:@[@"public.item"]
                                                                       inMode:UIDocumentPickerModeImport];
    }
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller
didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;
    BOOL access = [url startAccessingSecurityScopedResource];
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (!data) { [self log:@"❌ 无法读取该 IPA 文件"]; if (access) [url stopAccessingSecurityScopedResource]; return; }
    NSString *name = url.lastPathComponent;
    NSString *dst = [NSTemporaryDirectory() stringByAppendingPathComponent:name];
    [data writeToFile:dst atomically:YES];
    if (access) [url stopAccessingSecurityScopedResource];

    self.ipaPath = dst;
    self.ipaLabel.text = [NSString stringWithFormat:@"已选：%@ (%.1f MB)", name, data.length / 1024.0 / 1024.0];
    [self log:[NSString stringWithFormat:@"✅ 已选择 IPA：%@", name]];
    [self relayout];
}

#pragma mark - 添加授权码（一键）
- (void)addAuthOnly {
    if (!self.ipaPath) { [self log:@"⚠️ 请先选择要添加授权的 IPA（③ 区）"]; return; }
    if (![MemberAPI shared].profile.loggedIn && ![self hasAdminSession]) {
        [self log:@"🔒 请先登录会员，或用管理员口令解锁后台登录（两种身份都能用授权码注入）"];
        return;
    }
    NSString *key = self.pickedAppKey.length ? self.pickedAppKey : (self.customKeyField.text ?: @"");
    NSString *sec = self.pickedAppSecret.length ? self.pickedAppSecret : (self.customSecretField.text ?: @"");
    NSString *srv = [self currentServer];
    if (!self.apps.count) {
        [self log:@"⏳ 应用还没获取到，先点「🔄 重新获取我的应用」"];
        return;
    }
    if (!key.length || !sec.length) {
        [self log:@"⚠️ 请在上方点一下你的应用卡片（自动带入 AppKey / AppSecret）"];
        return;
    }
    for (NSString *k in self.pluginOn.allKeys) self.pluginOn[k] = @NO;
    self.pluginOn[@"verify"] = @YES;
    [self savePluginState];
    [self refreshPluginUI];
    [self log:@"🔐 仅植入「授权验证插件」，写入加密的 IPAVerifyConfig.plist"];
    [self injectIPA];
}

#pragma mark - 注入
- (void)injectIPA {
    if (!self.ipaPath) { [self log:@"⚠️ 请先选择 IPA 文件（③ 区）"]; return; }

    MemberAPI *ma = [MemberAPI shared];
    ma.server = [self currentServer];
    if (!ma.profile.loggedIn && ![self hasAdminSession]) {
        [self log:@"🔒 请先登录会员，或用管理员口令解锁后台登录：两种身份都能添加全部插件"];
        return;
    }

    NSArray *all = [PluginCatalog plugins];
    NSMutableArray *sel = [NSMutableArray array];
    for (NSDictionary *p in all) {
        if (![self.pluginOn[p[@"key"]] boolValue]) continue;
        if (![self pluginAllowed:p[@"key"]]) {
            [self log:[NSString stringWithFormat:@"🔒 插件「%@」未对你开放（当前账号：%@），请重新登录会员",
                       p[@"name"], ma.profile.levelName ?: @"普通会员"]];
            return;
        }
        NSMutableDictionary *m = [p mutableCopy];
        m[@"json"] = [self configForPlugin:p];
        [sel addObject:m];
    }
    if (sel.count == 0) { [self log:@"⚠️ 请至少勾选一个插件（④ 区）"]; return; }

    NSString *key = self.pickedAppKey.length ? self.pickedAppKey : (self.customKeyField.text ?: @"");
    NSString *sec = self.pickedAppSecret.length ? self.pickedAppSecret : (self.customSecretField.text ?: @"");
    NSString *srv = [self currentServer];

    BOOL hasGuard = [self.pluginOn[@"authguard"] boolValue];
    if (hasGuard && (key.length == 0 || srv.length == 0)) {
        [self log:@"⚠️ 勾了「授权防封」但没拿到 AppKey，请先点应用卡片选中你的应用"];
    }

    [self.view endEditing:YES];
    self.injectBtn.enabled = NO;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:key forKey:kStoredAppKeyKey];
    [ud setObject:sec forKey:kStoredSecretKey];
    [ud setObject:self.authCodeField.text ?: @"" forKey:kStoredAuthCodeKey];
    [ud synchronize];

    NSMutableArray *names = [NSMutableArray array];
    for (NSDictionary *p in sel) [names addObject:p[@"name"] ?: p[@"file"]];
    [self log:[NSString stringWithFormat:@"开始注入 %lu 个插件：%@",
               (unsigned long)sel.count, [names componentsJoinedByString:@" / "]]];

    NSString *outName = [[self.ipaPath.lastPathComponent stringByDeletingPathExtension]
                         stringByAppendingString:@"_已注入.ipa"];
    NSString *outPath = [NSTemporaryDirectory() stringByAppendingPathComponent:outName];
    __weak typeof(self) weak = self;
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSError *err = nil;
        NSString *result = [IPAInjector injectIPAAtPath:weak.ipaPath
                                                plugins:sel
                                                 appKey:key secret:sec server:srv output:outPath
                                               progress:^(NSString *step) { [weak log:step]; }
                                                  error:&err];
        dispatch_async(dispatch_get_main_queue(), ^{
            weak.injectBtn.enabled = YES;
            if (!result) {
                [weak log:[@"❌ 注入失败：" stringByAppendingString:err.localizedDescription ?: @"未知错误"]];
                return;
            }
            weak.outputPath = result;
            weak.exportBtn.enabled = YES;
            weak.installBtn.enabled = YES;
            NSUserDefaults *du = [NSUserDefaults standardUserDefaults];
            [du setObject:weak.signEndpointField.text ?: @"" forKey:kStoredSignEndpointKey];
            [du synchronize];
            [weak log:[NSString stringWithFormat:@"🎉 成品已生成：%@", outName]];
            [weak log:@"点「自动签名并一键安装」安装，或「导出到文件」手动处理"];
        });
    });
}

#pragma mark - 自动签名并一键安装
- (void)installIPA {
    if (!self.outputPath) { [self log:@"⚠️ 请先生成成品 IPA"]; return; }
    [self log:@"自动签名中（客户无需操作证书）…"];
    self.installBtn.enabled = NO;
    __weak typeof(self) weak = self;
    [SignService autoSignIPA:self.outputPath
                signEndpoint:self.signEndpointField.text
                 installBase:self.serverField.text
                  completion:^(NSString *installURL, NSString *err) {
        dispatch_async(dispatch_get_main_queue(), ^{
            weak.installBtn.enabled = YES;
            if (!installURL) {
                [weak log:[@"❌ 自动签名失败：" stringByAppendingString:err ?: @"未知错误"]];
                [weak log:@"可先用「导出到文件」手动处理"];
                return;
            }
            [weak log:@"✅ 签名完成，正在拉起安装…"];
            NSURL *u = [NSURL URLWithString:installURL];
            if (@available(iOS 10.0, *)) {
                [[UIApplication sharedApplication] openURL:u options:@{} completionHandler:^(BOOL ok) {
                    if (!ok) [weak log:@"⚠️ 无法拉起安装，请确认已配置分发签名服务"];
                }];
            } else {
                [[UIApplication sharedApplication] openURL:u];
            }
        });
    }];
}

#pragma mark - 导出
- (void)exportIPA {
    if (!self.outputPath) return;
    NSURL *fileURL = [NSURL fileURLWithPath:self.outputPath];
    UIActivityViewController *av = [[UIActivityViewController alloc]
                                    initWithActivityItems:@[fileURL] applicationActivities:nil];
    if (@available(iOS 13.0, *)) {
        av.popoverPresentationController.sourceView = self.exportBtn;
        av.popoverPresentationController.sourceRect = self.exportBtn.bounds;
    }
    [self presentViewController:av animated:YES completion:nil];
}

#pragma mark - UIPickerView
- (NSInteger)numberOfComponentsInPickerView:(UIPickerView *)pickerView { return 1; }
- (NSInteger)pickerView:(UIPickerView *)pickerView numberOfRowsInComponent:(NSInteger)component {
    return self.apps.count ?: 1;
}
- (NSString *)pickerView:(UIPickerView *)pickerView titleForRow:(NSInteger)row forComponent:(NSInteger)component {
    if (!self.apps.count) return @"（登录会员后自动显示应用）";
    return self.apps[row][@"name"] ?: @"未命名应用";
}
- (void)pickerView:(UIPickerView *)pickerView didSelectRow:(NSInteger)row inComponent:(NSInteger)component {
    [self pickAppAtIndex:row];
}
- (void)pickAppAtIndex:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)self.apps.count) return;
    NSDictionary *app = self.apps[row];
    self.pickedAppKey    = app[@"app_key"] ?: @"";
    self.pickedAppSecret = app[@"app_secret"] ?: @"";
    self.customKeyField.text    = self.pickedAppKey;
    self.customSecretField.text = self.pickedAppSecret;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud setObject:self.pickedAppKey forKey:kStoredAppKeyKey];
    [ud setObject:self.pickedAppSecret forKey:kStoredSecretKey];
    [ud synchronize];
    [self log:[NSString stringWithFormat:@"✅ 已选定应用：%@（AppKey %@）", app[@"name"] ?: @"", self.pickedAppKey]];
}

#pragma mark - 键盘收起
- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event { [self.view endEditing:YES]; }

@end
