#import "ViewController.h"
#import "IMEEngine.h"
#import "IMEStore.h"
#import "IMESkin.h"

@interface ViewController () <UITextFieldDelegate, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UILabel *statsLabel;
@property (nonatomic, strong) UILabel *diagLabel;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) NSArray<NSDictionary *> *rows;
@property (nonatomic, strong) NSArray<NSDictionary *> *allRows;
@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"极跃输入法";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.rows = @[];
    self.allRows = @[];

    self.scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scroll];

    CGFloat W = self.view.bounds.size.width;
    CGFloat pad = 16;
    CGFloat y = 20;

    // 标题
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - 2*pad, 34)];
    title.text = @"极跃输入法";
    title.font = [UIFont boldSystemFontOfSize:27];
    [self.scroll addSubview:title];
    y += 40;

    UILabel *sub = [[UILabel alloc] initWithFrame:CGRectMake(pad, y, W - 2*pad, 22)];
    sub.text = @"选过的词下次排最前 · 自动记忆 · 主流联想";
    sub.font = [UIFont systemFontOfSize:13];
    sub.textColor = [UIColor secondaryLabelColor];
    [self.scroll addSubview:sub];
    y += 34;

    // 启用步骤
    UIView *guide = [self cardAtY:&y height:156];
    UILabel *gt = [[UILabel alloc] initWithFrame:CGRectMake(pad + 14, y - 138, W - 2*pad - 28, 24)];
    gt.text = @"启用步骤（必做 3 步）";
    gt.font = [UIFont boldSystemFontOfSize:16];
    [guide addSubview:gt];
    NSArray *steps = @[
        @"1. 打开 iOS 设置 → 通用 → 键盘 → 键盘 → 添加新键盘",
        @"2. 选择「极跃输入法」",
        @"3. 回到任意输入框，长按地球/切换键选中极跃输入法，并允许完全访问"
    ];
    for (int i = 0; i < steps.count; i++) {
        UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(pad + 14, y - 108 + i * 26, W - 2*pad - 28, 24)];
        l.text = steps[i];
        l.font = [UIFont systemFontOfSize:12.5];
        l.textColor = [UIColor labelColor];
        l.numberOfLines = 2;
        [guide addSubview:l];
    }
    UIButton *openSettings = [UIButton buttonWithType:UIButtonTypeSystem];
    openSettings.frame = CGRectMake(pad + 14, y - 30, 160, 26);
    [openSettings setTitle:@"打开系统键盘设置 >" forState:UIControlStateNormal];
    openSettings.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [openSettings addTarget:self action:@selector(openSettings) forControlEvents:UIControlEventTouchUpInside];
    [guide addSubview:openSettings];
    y += 12;

    // 键盘安装自检（重签后排查「设置里选不到键盘」）
    UIView *diagCard = [self cardAtY:&y height:126];
    UILabel *dt = [[UILabel alloc] initWithFrame:CGRectMake(pad + 14, y - 114, W - 2*pad - 28, 22)];
    dt.text = @"键盘安装自检";
    dt.font = [UIFont boldSystemFontOfSize:16];
    [diagCard addSubview:dt];
    self.diagLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad + 14, y - 88, W - 2*pad - 28, 76)];
    self.diagLabel.font = [UIFont systemFontOfSize:12];
    self.diagLabel.numberOfLines = 6;
    self.diagLabel.textColor = [UIColor secondaryLabelColor];
    [diagCard addSubview:self.diagLabel];
    y += 12;

    // 状态
    UIView *statCard = [self cardAtY:&y height:110];
    UILabel *st = [[UILabel alloc] initWithFrame:CGRectMake(pad + 14, y - 98, W - 2*pad - 28, 24)];
    st.text = @"词库与记忆状态";
    st.font = [UIFont boldSystemFontOfSize:16];
    [statCard addSubview:st];
    self.statsLabel = [[UILabel alloc] initWithFrame:CGRectMake(pad + 14, y - 70, W - 2*pad - 28, 62)];
    self.statsLabel.font = [UIFont systemFontOfSize:12.5];
    self.statsLabel.numberOfLines = 4;
    self.statsLabel.textColor = [UIColor secondaryLabelColor];
    [statCard addSubview:self.statsLabel];
    y += 12;

    // 皮肤选择
    UIView *skinCard = [self cardAtY:&y height:96];
    UILabel *skTitle = [[UILabel alloc] initWithFrame:CGRectMake(pad + 14, y - 84, W - 2*pad - 28, 22)];
    skTitle.text = @"白皙皮肤（点选即同步键盘）";
    skTitle.font = [UIFont boldSystemFontOfSize:14];
    [skinCard addSubview:skTitle];
    NSArray *skins = [IMESkin allSkins];
    CGFloat sGap = 6;
    CGFloat sBtnW = (W - 2*pad - 28 - (skins.count - 1) * sGap) / skins.count;
    for (int i = 0; i < skins.count; i++) {
        NSDictionary *s = skins[i];
        BOOL active = (i == [IMESkin shared].index);
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(pad + 14 + i * (sBtnW + sGap), y - 54, sBtnW, 40);
        [b setTitle:s[@"name"] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:11 weight:active ? UIFontWeightSemibold : UIFontWeightRegular];
        [b setTitleColor:active ? [UIColor whiteColor] : s[@"text"] forState:UIControlStateNormal];
        b.backgroundColor = active ? s[@"accent"] : s[@"kbd"];
        b.layer.cornerRadius = 8;
        b.layer.borderWidth = 1;
        b.layer.borderColor = [s[@"sep"] CGColor];
        b.tag = 5000 + i;
        [b addTarget:self action:@selector(tapSkin:) forControlEvents:UIControlEventTouchUpInside];
        [skinCard addSubview:b];
    }
    y += 12;

    // 试打
    UIView *testCard = [self cardAtY:&y height:88];
    UILabel *tt = [[UILabel alloc] initWithFrame:CGRectMake(pad + 14, y - 76, W - 2*pad - 28, 22)];
    tt.text = @"试打区（切换极跃输入法后打字测试）";
    tt.font = [UIFont boldSystemFontOfSize:14];
    [testCard addSubview:tt];
    UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(pad + 14, y - 48, W - 2*pad - 28, 34)];
    tf.placeholder = @"试试打 nihao、nihao，再改选别的词";
    tf.borderStyle = UITextBorderStyleRoundedRect;
    tf.font = [UIFont systemFontOfSize:14];
    tf.autocorrectionType = UITextAutocorrectionTypeNo;
    [testCard addSubview:tf];
    y += 12;

    // 记忆词库
    UIView *memCard = [self cardAtY:&y height:390];
    UILabel *mt = [[UILabel alloc] initWithFrame:CGRectMake(pad + 14, y - 378, W - 2*pad - 28, 24)];
    mt.text = @"我的记忆词库";
    mt.font = [UIFont boldSystemFontOfSize:16];
    [memCard addSubview:mt];

    self.searchField = [[UITextField alloc] initWithFrame:CGRectMake(pad + 14, y - 346, W - 2*pad - 28, 32)];
    self.searchField.placeholder = @"搜索记忆词或拼音";
    self.searchField.borderStyle = UITextBorderStyleRoundedRect;
    self.searchField.font = [UIFont systemFontOfSize:13];
    [self.searchField addTarget:self action:@selector(searchChanged) forControlEvents:UIControlEventEditingChanged];
    [memCard addSubview:self.searchField];

    self.table = [[UITableView alloc] initWithFrame:CGRectMake(pad + 14, y - 304, W - 2*pad - 28, 258) style:UITableViewStylePlain];
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.rowHeight = 36;
    self.table.tableFooterView = [UIView new];
    [memCard addSubview:self.table];

    CGFloat by = y - 38;
    NSArray *titles = @[@"导出记忆", @"导入记忆", @"清空记忆"];
    NSArray *sels = @[@"exportMemory", @"importMemory", @"clearMemory"];
    CGFloat bw = (W - 2*pad - 28 - 16) / 3.0;
    for (int i = 0; i < 3; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(pad + 14 + i * (bw + 8), by, bw, 30);
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:13];
        b.backgroundColor = [UIColor colorWithRed:0.90 green:0.93 blue:0.97 alpha:1.0];
        b.layer.cornerRadius = 6;
        [b addTarget:self action:NSSelectorFromString(sels[i]) forControlEvents:UIControlEventTouchUpInside];
        [memCard addSubview:b];
    }
    y += 10;

    self.scroll.contentSize = CGSizeMake(W, y + 30);
    [self refresh];
}

- (UIView *)cardAtY:(CGFloat *)y height:(CGFloat)h {
    CGFloat W = self.view.bounds.size.width;
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(16, *y, W - 32, h)];
    v.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    v.layer.cornerRadius = 12;
    [self.scroll addSubview:v];
    *y += h;
    return v;
}

- (NSString *)keyboardDiagnostics {
    NSString *hostID = [[NSBundle mainBundle] bundleIdentifier] ?: @"未知";
    NSString *appex = [[NSBundle mainBundle] pathForResource:@"JiyueKeyboard"
                                                    ofType:@"appex"
                                               inDirectory:@"PlugIns"];
    if (appex.length == 0) {
        return [NSString stringWithFormat:@"宿主：%@\n键盘扩展：未嵌入（签名工具可能丢弃了 PlugIns）\n系统：iOS %@",
                hostID, [UIDevice currentDevice].systemVersion];
    }
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[appex stringByAppendingPathComponent:@"Info.plist"]];
    NSString *extID = info[@"CFBundleIdentifier"] ?: @"未知";
    NSString *point = info[@"NSExtension"][@"NSExtensionPointIdentifier"] ?: @"未知";
    NSString *cls = info[@"NSExtension"][@"NSExtensionPrincipalClass"] ?: @"未知";
    NSString *minOS = info[@"MinimumOSVersion"] ?: @"未知";
    BOOL prefixOK = [extID hasPrefix:[hostID stringByAppendingString:@"."]];
    BOOL pointOK = [point isEqualToString:@"com.apple.keyboard-service"];
    BOOL binOK = [[NSFileManager defaultManager] fileExistsAtPath:[appex stringByAppendingPathComponent:@"JiyueKeyboard"]];
    return [NSString stringWithFormat:
            @"宿主：%@  |  扩展：%@\n注册点：%@ %@  |  入口：%@\n扩展最低系统：%@  |  二进制：%@\nBundleID 前缀：%@  |  系统：iOS %@",
            hostID, extID, point, pointOK ? @"✓" : @"✗", cls,
            minOS, binOK ? @"✓" : @"✗", prefixOK ? @"匹配 ✓" : @"不匹配 ✗",
            [UIDevice currentDevice].systemVersion];
}

- (void)refresh {
    self.diagLabel.text = [self keyboardDiagnostics];
    IMEEngine *eng = [IMEEngine shared];
    NSDictionary *s = [eng stats];
    self.statsLabel.text = [NSString stringWithFormat:
        @"内置词库：%@ 条真实高频词\n主流联想：%@ 条接续规则\n个人记忆：%@ 个选词 / %@ 条联想\n存储模式：%@",
        s[@"builtinWords"], s[@"builtinBigrams"], s[@"personalWords"], s[@"personalPairs"],
        [s[@"appGroup"] boolValue] ? @"App Group 共享（与键盘实时同步）" : @"键盘独立容器（记忆持久保留）"];
    self.allRows = [eng personalWordsSorted];
    [self searchChanged];
}

- (void)searchChanged {
    NSString *q = self.searchField.text.lowercaseString ?: @"";
    if (q.length == 0) {
        self.rows = [self.allRows subarrayWithRange:NSMakeRange(0, MIN(200, self.allRows.count))];
    } else {
        NSMutableArray *arr = [NSMutableArray array];
        for (NSDictionary *d in self.allRows) {
            NSString *w = d[@"word"], *p = d[@"pinyin"];
            if ([w.lowercaseString containsString:q] || [p.lowercaseString containsString:q]) [arr addObject:d];
            if (arr.count >= 200) break;
        }
        self.rows = arr;
    }
    [self.table reloadData];
}

- (void)tapSkin:(UIButton *)sender {
    [[IMESkin shared] setIndex:sender.tag - 5000];
    [[IMEStore shared] flush];
    [self refresh];
    for (UIView *v in sender.superview.subviews) {
        if ([v isKindOfClass:[UIButton class]] && v.tag >= 5000 && v.tag < 5100) {
            NSInteger idx = v.tag - 5000;
            NSDictionary *s = [IMESkin allSkins][idx];
            BOOL active = (idx == [IMESkin shared].index);
            UIButton *b = (UIButton *)v;
            [b setTitleColor:active ? [UIColor whiteColor] : s[@"text"] forState:UIControlStateNormal];
            b.backgroundColor = active ? s[@"accent"] : s[@"kbd"];
            b.titleLabel.font = [UIFont systemFontOfSize:11 weight:active ? UIFontWeightSemibold : UIFontWeightRegular];
        }
    }
}

- (void)openSettings {
    NSURL *kb = [NSURL URLWithString:@"prefs:root=General&path=Keyboard/KEYBOARDS"];
    UIApplication *app = [UIApplication sharedApplication];
    if (kb && [app canOpenURL:kb]) {
        [app openURL:kb options:@{} completionHandler:^(BOOL ok) {
            if (!ok) {
                NSURL *u = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
                if (u && [app canOpenURL:u]) [app openURL:u options:@{} completionHandler:nil];
            }
        }];
        return;
    }
    NSURL *u = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
    if (u && [app canOpenURL:u]) [app openURL:u options:@{} completionHandler:nil];
}

- (void)exportMemory {
    NSDictionary *d = [[IMEStore shared] exportDictionary];
    NSData *data = [NSJSONSerialization dataWithJSONObject:d options:NSJSONWritingPrettyPrinted error:nil];
    if (!data) return;
    [UIPasteboard generalPasteboard].string = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    [self toast:@"记忆数据已复制到剪贴板"];
}

- (void)importMemory {
    NSString *txt = [UIPasteboard generalPasteboard].string;
    if (txt.length == 0) { [self toast:@"剪贴板为空"]; return; }
    NSDictionary *d = [NSJSONSerialization JSONObjectWithData:[txt dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if ([d isKindOfClass:[NSDictionary class]] && [[IMEStore shared] importDictionary:d]) {
        [self refresh];
        [self toast:@"记忆已导入"];
    } else {
        [self toast:@"导入格式不对"];
    }
}

- (void)clearMemory {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"清空个人记忆"
                                                               message:@"只清空你选过的词与联想记录，内置主流词库保持不变。"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [ac addAction:[UIAlertAction actionWithTitle:@"确认清空" style:UIAlertActionStyleDestructive handler:^(UIAlertAction * _Nonnull action) {
        [[IMEEngine shared] clearMemory];
        [self refresh];
        [self toast:@"个人记忆已清空"];
    }]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)toast:(NSString *)msg {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:nil message:msg preferredStyle:UIAlertControllerStyleAlert];
    [self presentViewController:ac animated:YES completion:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [ac dismissViewControllerAnimated:YES completion:nil];
    });
}

#pragma mark - Table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.rows.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *c = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
    NSDictionary *d = self.rows[indexPath.row];
    c.textLabel.text = d[@"word"];
    c.textLabel.font = [UIFont systemFontOfSize:15];
    c.detailTextLabel.text = [NSString stringWithFormat:@"%@  ·  选过 %@ 次", d[@"pinyin"], d[@"hits"]];
    c.detailTextLabel.font = [UIFont systemFontOfSize:11];
    c.detailTextLabel.textColor = [UIColor secondaryLabelColor];
    return c;
}

@end
