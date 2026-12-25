//
//  ViewController.m
//  纯代码构建界面：连接后台 -> 选应用 -> 选 IPA -> 勾选插件 -> 注入 -> 导出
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
@property (nonatomic, strong) UILabel *memberLabel;
@property (nonatomic, strong) UIButton *accountBtn;
@property (nonatomic, strong) UIButton *portalBtn;
@property (nonatomic, strong) UIButton *brandBtn;
@property (nonatomic, strong) UITextField *serverField;
@property (nonatomic, strong) UITextField *userField;
@property (nonatomic, strong) UITextField *passField;
@property (nonatomic, strong) UIButton *connectBtn;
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
    self.pluginOn = [NSMutableDictionary dictionary];
    self.pluginCfg = [NSMutableDictionary dictionary];
    self.pluginButtons = [NSMutableArray array];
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

#pragma mark - 会员账号

- (NSString *)currentServer {
    NSString *s = [self.serverField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    return s.length ? s : @"https://ipa.shengka.net";
}

- (void)refreshMemberUI {
    MemberProfile *p = [MemberAPI shared].profile;
    if (p.loggedIn) {
        NSArray *ap = p.allowedPlugins.count ? p.allowedPlugins : [MemberAPI allowedKeysForLevel:p.level];
        self.memberLabel.text = [NSString stringWithFormat:@"会员账号：%@ · %@ · 到期 %@ · 可用插件 %lu 个",
                                 p.username ?: @"", p.levelName ?: @"普通会员", p.expireText ?: @"—",
                                 (unsigned long)ap.count];
        [self.accountBtn setTitle:@"👤 会员中心：查看套餐 / 切换账号 / 退出" forState:UIControlStateNormal];
        if (self.apps.count == 0) [self loadAppsAsMember];
    } else {
        self.memberLabel.text = @"会员账号：未登录（点下方按钮免费注册 / 登录）";
        [self.accountBtn setTitle:@"👤 会员登录 / 免费注册 / 查看套餐" forState:UIControlStateNormal];
        if (self.apps.count > 0) {
            self.apps = nil;
            [self.appPicker reloadAllComponents];
        }
        self.pickedAppKey = @"";
        self.pickedAppSecret = @"";
    }
    [self refreshPluginUI];
}

- (void)openAccount {
    [self.view endEditing:YES];
    [MemberAPI shared].server = [self currentServer];
    AccountViewController *vc = [[AccountViewController alloc] init];
    vc.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:vc animated:YES completion:nil];
}

- (BOOL)pluginAllowed:(NSString *)key {
    return [[MemberAPI shared] isPluginAllowed:key];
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
    CGFloat pad = 18, y = 20;

    self.scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scroll];

    UILabel *title = [UILabel new];
    title.frame = CGRectMake(pad, y, W - 2 * pad, 34);
    title.text = @"🧩 IPA 插件注入工作台";
    title.font = [UIFont boldSystemFontOfSize:20];
    [self.scroll addSubview:title];
    y += 42;

    UILabel *tip = [UILabel new];
    tip.frame = CGRectMake(pad, y, W - 2 * pad, 44);
    tip.text = @"内置 7 个插件。任意用户免费注册登录后即可勾选插件注入（套餐决定可自定义配置 / 免授权范围）。选 IPA → 勾插件 → 一键注入并导出成品";
    tip.font = [UIFont systemFontOfSize:13];
    tip.textColor = [UIColor darkGrayColor];
    tip.numberOfLines = 0;
    [self.scroll addSubview:tip];
    y += 50;

    // 会员账号区（注册 / 登录 / 套餐）
    self.memberLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - 2 * pad, 22)];
    self.memberLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    self.memberLabel.textColor = [UIColor colorWithRed:0.15 green:0.25 blue:0.45 alpha:1];
    self.memberLabel.text = @"会员账号：未登录（点下方按钮免费注册 / 登录）";
    [self.scroll addSubview:self.memberLabel];
    y += 28;

    self.accountBtn = [self makeButtonTitle:@"👤 会员登录 / 免费注册 / 查看套餐" y:&y W:W pad:pad color:[UIColor colorWithRed:0.20 green:0.30 blue:0.55 alpha:1]];
    [self.accountBtn addTarget:self action:@selector(openAccount) forControlEvents:UIControlEventTouchUpInside];

    self.portalBtn = [self makeButtonTitle:@"🌐 前台会员中心（注册 / 登录 / 套餐 / 插件工具）" y:&y W:W pad:pad color:[UIColor colorWithRed:0.12 green:0.45 blue:0.42 alpha:1]];
    self.portalBtn.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.portalBtn.titleLabel.minimumScaleFactor = 0.75;
    [self.portalBtn addTarget:self action:@selector(openMemberPortal) forControlEvents:UIControlEventTouchUpInside];

    self.brandBtn = [self makeButtonTitle:@"🏷 品牌信息替换设置（BrandKit：域名 / 品牌 / 显示名）" y:&y W:W pad:pad color:[UIColor colorWithRed:0.35 green:0.30 blue:0.60 alpha:1]];
    self.brandBtn.titleLabel.adjustsFontSizeToFitWidth = YES;
    self.brandBtn.titleLabel.minimumScaleFactor = 0.75;
    [self.brandBtn addTarget:self action:@selector(editBrandKit) forControlEvents:UIControlEventTouchUpInside];

    // 服务器配置区
    self.serverField = [self makeFieldAtY:&y W:W pad:pad placeholder:@"验证服务器地址 https://ipa.shengka.net"];
    self.userField   = [self makeFieldAtY:&y W:W pad:pad placeholder:@"后台账号（管理员可选，普通用户留空）"];
    self.passField   = [self makeFieldAtY:&y W:W pad:pad placeholder:@"后台密码（管理员可选，普通用户留空）"];
    self.passField.secureTextEntry = YES;

    self.connectBtn = [self makeButtonTitle:@"① 获取应用密钥（登录会员自动，无需管理员）" y:&y W:W pad:pad color:[UIColor colorWithRed:0.15 green:0.42 blue:0.85 alpha:1]];
    [self.connectBtn addTarget:self action:@selector(connectServer) forControlEvents:UIControlEventTouchUpInside];

    // 应用选择
    UILabel *appHint = [UILabel new];
    appHint.frame = CGRectMake(pad, y, W - 2 * pad, 24);
    appHint.text = @"② 选择授权应用（AppKey / AppSecret 自动带入）";
    appHint.font = [UIFont boldSystemFontOfSize:13];
    [self.scroll addSubview:appHint];
    y += 26;

    self.appPicker = [[UIPickerView alloc] initWithFrame:CGRectMake(pad, y, W - 2 * pad, 120)];
    self.appPicker.dataSource = self;
    self.appPicker.delegate = self;
    self.appPicker.layer.cornerRadius = 8;
    self.appPicker.backgroundColor = [UIColor whiteColor];
    [self.scroll addSubview:self.appPicker];
    y += 128;

    UILabel *manual = [UILabel new];
    manual.frame = CGRectMake(pad, y, W - 2 * pad, 22);
    manual.text = @"或手动填写密钥（不连后台时）";
    manual.font = [UIFont systemFontOfSize:12];
    manual.textColor = [UIColor darkGrayColor];
    [self.scroll addSubview:manual];
    y += 24;

    self.customKeyField    = [self makeFieldAtY:&y W:W pad:pad placeholder:@"AppKey  如 AK_xxxx"];
    self.customSecretField = [self makeFieldAtY:&y W:W pad:pad placeholder:@"AppSecret"];
    self.authCodeField     = [self makeFieldAtY:&y W:W pad:pad placeholder:@"授权码 / 卡密（选填，写入授权插件）"];

    // 分发签名服务（作者填写一次，客户无感自动签名安装）
    self.signEndpointField = [self makeFieldAtY:&y W:W pad:pad placeholder:@"分发签名服务地址（选填，如 https://sign.xxx.com）"];

    // IPA 选择
    self.selectBtn = [self makeButtonTitle:@"③ 选择要加插件的 IPA 文件" y:&y W:W pad:pad color:[UIColor colorWithRed:0.2 green:0.6 blue:0.35 alpha:1]];
    [self.selectBtn addTarget:self action:@selector(selectIPA) forControlEvents:UIControlEventTouchUpInside];

    self.ipaLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - 2 * pad, 30)];
    self.ipaLabel.text = @"未选择 IPA";
    self.ipaLabel.font = [UIFont systemFontOfSize:13];
    self.ipaLabel.textColor = [UIColor darkGrayColor];
    [self.scroll addSubview:self.ipaLabel];
    y += 32;

    // 插件多选区
    [self buildPluginSection:&y W:W pad:pad];

    UIButton *authBtn = [self makeButtonTitle:@"🔐 添加授权码（一键导出带激活验证的 IPA）" y:&y W:W pad:pad color:[UIColor colorWithRed:0.55 green:0.20 blue:0.75 alpha:1]];
    [authBtn addTarget:self action:@selector(addAuthOnly) forControlEvents:UIControlEventTouchUpInside];

    self.injectBtn = [self makeButtonTitle:@"⑤ 一键注入所选插件" y:&y W:W pad:pad color:[UIColor colorWithRed:0.85 green:0.45 blue:0.1 alpha:1]];
    [self.injectBtn addTarget:self action:@selector(injectIPA) forControlEvents:UIControlEventTouchUpInside];

    self.exportBtn = [self makeButtonTitle:@"⑥ 导出成品 IPA 到文件（备用）" y:&y W:W pad:pad color:[UIColor colorWithRed:0.45 green:0.45 blue:0.5 alpha:1]];
    [self.exportBtn addTarget:self action:@selector(exportIPA) forControlEvents:UIControlEventTouchUpInside];
    self.exportBtn.enabled = NO;

    self.installBtn = [self makeButtonTitle:@"⑦ 自动签名并一键安装到手机 ⭐" y:&y W:W pad:pad color:[UIColor colorWithRed:0.85 green:0.15 blue:0.35 alpha:1]];
    [self.installBtn addTarget:self action:@selector(installIPA) forControlEvents:UIControlEventTouchUpInside];
    self.installBtn.enabled = NO;

    // 日志
    self.logView = [[UITextView alloc] initWithFrame:CGRectMake(pad, y, W - 2 * pad, 180)];
    self.logView.backgroundColor = [UIColor colorWithWhite:0.12 alpha:1];
    self.logView.textColor = [UIColor colorWithRed:0.5 green:1 blue:0.6 alpha:1];
    self.logView.font = [UIFont fontWithName:@"Menlo" size:12] ?: [UIFont systemFontOfSize:12];
    self.logView.editable = NO;
    self.logView.layer.cornerRadius = 8;
    self.logView.text = @"日志输出：\n";
    [self.scroll addSubview:self.logView];
    y += 190;

    self.scroll.contentSize = CGSizeMake(W, y + 40);
}

#pragma mark - 插件多选区
- (void)buildPluginSection:(CGFloat *)y W:(CGFloat)W pad:(CGFloat)pad {
    UILabel *h = [UILabel new];
    h.frame = CGRectMake(pad, *y, W - 2 * pad - 96, 24);
    h.text = @"④ 选择要植入的插件（可多选）";
    h.font = [UIFont boldSystemFontOfSize:13];
    [self.scroll addSubview:h];

    self.selAllBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.selAllBtn.frame = CGRectMake(W - pad - 90, *y - 5, 90, 30);
    self.selAllBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [self.selAllBtn setTitle:@"全选" forState:UIControlStateNormal];
    [self.selAllBtn addTarget:self action:@selector(toggleAllPlugins) forControlEvents:UIControlEventTouchUpInside];
    [self.scroll addSubview:self.selAllBtn];
    *y += 24;

    UILabel *sub = [UILabel new];
    sub.frame = CGRectMake(pad, *y, W - 2 * pad, 18);
    sub.text = @"点一行勾选 / 取消，长按可编辑该插件的 JSON 配置";
    sub.font = [UIFont systemFontOfSize:11];
    sub.textColor = [UIColor grayColor];
    [self.scroll addSubview:sub];
    *y += 22;

    NSArray *all = [PluginCatalog plugins];
    for (NSInteger i = 0; i < (NSInteger)all.count; i++) {
        NSDictionary *p = all[i];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(pad, *y, W - 2 * pad, 46);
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

        [self.scroll addSubview:b];
        [self.pluginButtons addObject:b];
        *y += 46 + 6;
    }
    *y += 6;
}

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
        if (!allowed) desc = [desc stringByAppendingString:@"  🔒 请先登录（免费注册）"];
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
        [self log:[NSString stringWithFormat:@"🔒 「%@」需要登录后使用：点上方「👤 会员登录 / 免费注册」免费注册一个账号即可，任意注册用户都能添加插件",
                   all[i][@"name"]]];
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
    for (NSDictionary *p in all) self.pluginOn[p[@"key"]] = @(target);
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
        // 首次：默认勾选「添加授权码」，保证成品打开必须输入激活码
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

#pragma mark - 通用控件
- (UITextField *)makeFieldAtY:(CGFloat *)y W:(CGFloat)W pad:(CGFloat)pad placeholder:(NSString *)ph {
    UITextField *f = [[UITextField alloc] initWithFrame:CGRectMake(pad, *y, W - 2 * pad, 42)];
    f.borderStyle = UITextBorderStyleRoundedRect;
    f.placeholder = ph;
    f.font = [UIFont systemFontOfSize:14];
    f.autocapitalizationType = UITextAutocapitalizationTypeNone;
    f.autocorrectionType = UITextAutocorrectionTypeNo;
    f.delegate = self;
    [self.scroll addSubview:f];
    *y += 42 + 8;
    return f;
}

- (UIButton *)makeButtonTitle:(NSString *)t y:(CGFloat *)y W:(CGFloat)W pad:(CGFloat)pad color:(UIColor *)c {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = CGRectMake(pad, *y, W - 2 * pad, 44);
    [b setTitle:t forState:UIControlStateNormal];
    b.backgroundColor = c;
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    b.layer.cornerRadius = 8;
    [self.scroll addSubview:b];
    *y += 44 + 12;
    return b;
}

#pragma mark - 本地配置存取
- (void)loadSaved {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    self.serverField.text = [ud stringForKey:kStoredServerKey] ?: @"https://ipa.shengka.net";
    self.userField.text   = [ud stringForKey:kStoredUserKey] ?: @"admin";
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

#pragma mark - 会员前台获取应用（无需后台账号）
- (void)loadAppsAsMember {
    MemberAPI *ma = [MemberAPI shared];
    ma.server = [self currentServer];
    if (!ma.profile.loggedIn) {
        [self log:@"🔒 请先点上方「👤 会员登录 / 免费注册」登录会员账号，注册即用，不需要后台账号"];
        return;
    }
    if (self.fetchingApps) return;
    self.fetchingApps = YES;
    [self log:@"用会员身份获取应用密钥…"];
    __weak typeof(self) weak = self;
    [ma fetchAppsWithCompletion:^(BOOL ok, NSArray *apps, NSDictionary *extra, NSString *msg) {
        weak.fetchingApps = NO;
        if (!ok) { [weak log:[@"❌ " stringByAppendingString:msg ?: @"获取应用列表失败"]]; return; }
        if (!apps.count) { [weak log:@"⚠️ 站点暂无可用应用，请先在后台创建授权应用"]; return; }
        weak.apps = apps;
        [weak.appPicker reloadAllComponents];
        [weak log:[NSString stringWithFormat:@"✅ 会员身份（%@）拿到 %lu 个应用密钥，可用插件 %lu 个（无需后台账号）",
                 [MemberAPI shared].profile.levelName ?: @"普通会员",
                 (unsigned long)apps.count,
                 (unsigned long)([MemberAPI shared].profile.allowedPlugins.count ?: 8)]];
        NSInteger pick = 0;
        for (NSInteger i = 0; i < (NSInteger)apps.count; i++) {
            NSString *nm = [NSString stringWithFormat:@"%@", apps[i][@"name"] ?: @""];
            if ([nm isEqualToString:@"ipa"]) { pick = i; break; }
        }
        [weak pickAppAtIndex:pick];
        NSString *lic = [extra[@"license"] isKindOfClass:[NSString class]] ? extra[@"license"] : @"";
        NSString *cur = [weak.authCodeField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (cur.length == 0 && lic.length) {
            weak.authCodeField.text = lic;
            [[NSUserDefaults standardUserDefaults] setObject:lic forKey:kStoredAuthCodeKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [weak log:[NSString stringWithFormat:@"🔑 已自动带入站点授权码：%@", lic]];
        }
    }];
}

#pragma mark - 连接（普通用户优先：已登录会员直接走会员接口，免管理员账号）
- (void)connectServer {
    [self.view endEditing:YES];
    if (self.serverField.text.length == 0) { [self log:@"⚠️ 请先填写服务器地址"]; return; }
    [self saveServerAndUser];
    MemberAPI *ma0 = [MemberAPI shared];
    ma0.server = [self currentServer];
    NSString *pw = [self.passField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    /* 只要会员已登录，就一律用会员身份（任何注册用户都能拿应用密钥+插件权限） */
    if (ma0.profile.loggedIn) { self.apps = nil; [self loadAppsAsMember]; return; }
    if (pw.length == 0) { [self loadAppsAsMember]; return; }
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
                [weak log:[NSString stringWithFormat:@"✅ 获取到 %lu 个应用，请在选择器中选择", (unsigned long)apps.count]];
                NSInteger pick = 0;
                for (NSInteger i = 0; i < (NSInteger)apps.count; i++) {
                    NSString *nm = [NSString stringWithFormat:@"%@", apps[i][@"name"] ?: @""];
                    if ([nm isEqualToString:@"ipa"]) { pick = i; break; }
                }
                [weak pickAppAtIndex:pick];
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
}

#pragma mark - 添加授权码（一键）
- (void)addAuthOnly {
    if (!self.ipaPath) { [self log:@"⚠️ 请先选择要添加授权的 IPA（③ 区）"]; return; }
    if (![MemberAPI shared].profile.loggedIn) {
        [self log:@"🔒 请先点「👤 会员登录 / 免费注册」登录会员账号（免费版即可使用授权码注入）"];
        return;
    }
    NSString *key = self.pickedAppKey.length ? self.pickedAppKey : (self.customKeyField.text ?: @"");
    NSString *sec = self.pickedAppSecret.length ? self.pickedAppSecret : (self.customSecretField.text ?: @"");
    NSString *srv = self.serverField.text ?: @"";
    if (!key.length || !srv.length) {
        [self log:@"⚠️ 添加授权需要 AppKey 和验证服务器地址，请先在上方连接后台或手动填写"];
        return;
    }
    if (!sec.length) {
        [self log:@"⚠️ 请填写 AppSecret（后台「应用管理」里复制），否则授权签名校验会失败"];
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
    if (!self.ipaPath) { [self log:@"⚠️ 请先选择 IPA 文件"]; return; }

    MemberAPI *ma = [MemberAPI shared];
    ma.server = [self currentServer];
    if (!ma.profile.loggedIn) {
        [self log:@"🔒 请先点「👤 会员登录 / 免费注册」免费注册 / 登录会员账号：任意注册用户都能添加全部插件，套餐只影响自定义配置与免授权范围"];
        return;
    }

    NSArray *all = [PluginCatalog plugins];
    NSMutableArray *sel = [NSMutableArray array];
    for (NSDictionary *p in all) {
        if (![self.pluginOn[p[@"key"]] boolValue]) continue;
        if (![self pluginAllowed:p[@"key"]]) {
            [self log:[NSString stringWithFormat:@"🔒 插件「%@」未对你开放（当前账号：%@），请点「👤 会员登录 / 免费注册」重新登录或不勾选它",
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
    NSString *srv = self.serverField.text ?: @"";

    BOOL hasGuard = [self.pluginOn[@"authguard"] boolValue];
    if (hasGuard && (key.length == 0 || srv.length == 0)) {
        [self log:@"⚠️ 勾了「授权防封」但没填 AppKey / 服务器地址，激活链路不可用（仍会注入）"];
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
    if (!self.apps.count) return @"（连接后台后显示应用）";
    return self.apps[row][@"name"] ?: @"未命名应用";
}
- (void)pickerView:(UIPickerView *)pickerView didSelectRow:(NSInteger)row inComponent:(NSInteger)component {
    [self pickAppAtIndex:row];
}
- (void)pickAppAtIndex:(NSInteger)row {
    if (row >= self.apps.count) return;
    NSDictionary *app = self.apps[row];
    self.pickedAppKey    = app[@"app_key"] ?: @"";
    self.pickedAppSecret = app[@"app_secret"] ?: @"";
    self.customKeyField.text    = self.pickedAppKey;
    self.customSecretField.text = self.pickedAppSecret;
    [self log:[NSString stringWithFormat:@"已选应用：%@", app[@"name"] ?: @""]];
}

#pragma mark - 键盘收起
- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}
- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event { [self.view endEditing:YES]; }

@end
