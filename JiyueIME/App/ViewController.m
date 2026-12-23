#import "ViewController.h"
#import <math.h>
#import "IMEEngine.h"
#import "IMEStore.h"
#import "IMESkin.h"
#import "IMEDiag.h"

@interface ViewController () <UITextFieldDelegate, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UILabel *statsLabel;
@property (nonatomic, strong) UILabel *diagLabel;
@property (nonatomic, strong) UILabel *diagDetailLabel;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) NSArray<NSDictionary *> *rows;
@property (nonatomic, strong) NSArray<NSDictionary *> *allRows;
@property (nonatomic, strong) NSMutableArray<UIView *> *cards;
@property (nonatomic, assign) CGFloat headerBottom;
@property (nonatomic, assign) CGFloat cardSide;
@property (nonatomic, assign) CGFloat innerPad;
@end

@implementation ViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"极跃输入法";
    self.view.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.rows = @[];
    self.allRows = @[];
    self.cards = [NSMutableArray array];
    self.cardSide = 16;
    self.innerPad = 14;

    self.scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.scroll.alwaysBounceVertical = YES;
    [self.view addSubview:self.scroll];

    [self buildUI];
    [self refresh];
    [[IMEDiag shared] logEvent:@"host_launch" info:nil];
    [[IMEDiag shared] report:@"host_launch" role:@"host" extra:nil synchronous:NO];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = CGRectGetWidth(self.view.bounds);
    if (w > 0 && fabs(w - CGRectGetWidth(self.scroll.frame)) > 0.5) {
        self.scroll.frame = self.view.bounds;
        [self buildUI];
        [self refresh];
    }
}

- (UIView *)cardAtTop:(CGFloat)top height:(CGFloat)h {
    CGFloat W = CGRectGetWidth(self.view.bounds);
    UIView *v = [[UIView alloc] initWithFrame:CGRectMake(self.cardSide, top, MAX(100, W - 2 * self.cardSide), h)];
    v.backgroundColor = [UIColor secondarySystemGroupedBackgroundColor];
    v.layer.cornerRadius = 12;
    [self.scroll addSubview:v];
    [self.cards addObject:v];
    return v;
}

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color lines:(NSInteger)lines {
    UILabel *l = [[UILabel alloc] initWithFrame:CGRectZero];
    l.text = text;
    l.font = font;
    l.textColor = color;
    l.numberOfLines = lines;
    l.preferredMaxLayoutWidth = MAX(120, CGRectGetWidth(self.view.bounds) - 2 * self.cardSide - 2 * self.innerPad);
    return l;
}

- (CGFloat)heightForLabel:(UILabel *)label width:(CGFloat)width {
    label.preferredMaxLayoutWidth = width;
    CGSize s = [label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
    return ceil(s.height) + 2;
}

- (void)buildUI {
    for (UIView *v in self.scroll.subviews) [v removeFromSuperview];
    [self.cards removeAllObjects];

    CGFloat W = CGRectGetWidth(self.view.bounds);
    if (W < 100) W = [[UIScreen mainScreen] bounds].size.width;
    CGFloat pad = self.cardSide;
    CGFloat ip = self.innerPad;
    CGFloat innerW = MAX(120, W - 2 * pad - 2 * ip);

    // 头部
    CGFloat y = 18;
    UILabel *title = [self labelWithText:@"极跃输入法"
                                   font:[UIFont boldSystemFontOfSize:27]
                                  color:[UIColor labelColor] lines:1];
    title.frame = CGRectMake(pad, y, W - 2 * pad, 34);
    [self.scroll addSubview:title];
    y += 40;

    UILabel *sub = [self labelWithText:@"选过的词下次排最前 · 自动记忆 · 主流联想"
                                 font:[UIFont systemFontOfSize:13]
                                color:[UIColor secondaryLabelColor] lines:1];
    sub.frame = CGRectMake(pad, y, W - 2 * pad, 22);
    [self.scroll addSubview:sub];
    y += 34;
    self.headerBottom = y;

    // 1. 启用步骤：全部使用卡片本地坐标
    {
        UIView *card = [self cardAtTop:y height:10];
        CGFloat cy = 12;
        UILabel *gt = [self labelWithText:@"启用步骤（必做 3 步）"
                                    font:[UIFont boldSystemFontOfSize:16]
                                   color:[UIColor labelColor] lines:1];
        gt.frame = CGRectMake(ip, cy, innerW, 24);
        [card addSubview:gt];
        cy += 30;

        NSArray *steps = @[
            @"1. 打开 iOS 设置 → 通用 → 键盘 → 键盘 → 添加新键盘",
            @"2. 在键盘列表中选择「极跃输入法」",
            @"3. 打开任意输入框，长按地球键选中极跃输入法，并点「允许完全访问」"
        ];
        for (NSString *step in steps) {
            UILabel *l = [self labelWithText:step
                                       font:[UIFont systemFontOfSize:13]
                                      color:[UIColor labelColor] lines:0];
            CGFloat h = [self heightForLabel:l width:innerW];
            l.frame = CGRectMake(ip, cy, innerW, h);
            [card addSubview:l];
            cy += h + 8;
        }

        UIButton *openSettings = [UIButton buttonWithType:UIButtonTypeSystem];
        openSettings.frame = CGRectMake(ip, cy + 2, 210, 32);
        [openSettings setTitle:@"打开系统键盘设置 >" forState:UIControlStateNormal];
        openSettings.titleLabel.font = [UIFont boldSystemFontOfSize:13];
        [openSettings addTarget:self action:@selector(openSettings) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:openSettings];
        cy += 42;

        CGRect f = card.frame;
        f.size.height = cy;
        card.frame = f;
    }

    // 2. 键盘安装自检
    {
        UIView *card = [self cardAtTop:y height:10];
        CGFloat cy = 12;
        UILabel *dt = [self labelWithText:@"键盘安装自检（重签后核对）"
                                    font:[UIFont boldSystemFontOfSize:16]
                                   color:[UIColor labelColor] lines:1];
        dt.frame = CGRectMake(ip, cy, innerW, 24);
        [card addSubview:dt];
        cy += 30;

        self.diagLabel = [self labelWithText:@""
                                       font:[UIFont systemFontOfSize:11.5]
                                      color:[UIColor secondaryLabelColor] lines:0];
        self.diagLabel.frame = CGRectMake(ip, cy, innerW, 70);
        [card addSubview:self.diagLabel];
        cy += 82;

        self.diagDetailLabel = [self labelWithText:@""
                                             font:[UIFont systemFontOfSize:11]
                                            color:[UIColor secondaryLabelColor] lines:0];
        self.diagDetailLabel.frame = CGRectMake(ip, cy, innerW, 70);
        [card addSubview:self.diagDetailLabel];
        cy += 82;

        UIButton *uploadDiag = [UIButton buttonWithType:UIButtonTypeSystem];
        uploadDiag.frame = CGRectMake(ip, cy, 170, 32);
        [uploadDiag setTitle:@"立即上报后台诊断" forState:UIControlStateNormal];
        uploadDiag.titleLabel.font = [UIFont boldSystemFontOfSize:13];
        [uploadDiag addTarget:self action:@selector(uploadDiagnostics) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:uploadDiag];

        UIButton *copyDiag = [UIButton buttonWithType:UIButtonTypeSystem];
        copyDiag.frame = CGRectMake(ip + 178, cy, 140, 32);
        [copyDiag setTitle:@"复制诊断 JSON" forState:UIControlStateNormal];
        copyDiag.titleLabel.font = [UIFont systemFontOfSize:13];
        [copyDiag addTarget:self action:@selector(copyDiagnostics) forControlEvents:UIControlEventTouchUpInside];
        [card addSubview:copyDiag];
        cy += 42;

        CGRect f = card.frame;
        f.size.height = cy;
        card.frame = f;
    }

    // 3. 词库与记忆状态
    {
        UIView *card = [self cardAtTop:y height:10];
        CGFloat cy = 12;
        UILabel *st = [self labelWithText:@"词库与记忆状态"
                                    font:[UIFont boldSystemFontOfSize:16]
                                   color:[UIColor labelColor] lines:1];
        st.frame = CGRectMake(ip, cy, innerW, 24);
        [card addSubview:st];
        cy += 30;

        self.statsLabel = [self labelWithText:@""
                                        font:[UIFont systemFontOfSize:12.5]
                                       color:[UIColor secondaryLabelColor] lines:0];
        self.statsLabel.frame = CGRectMake(ip, cy, innerW, 70);
        [card addSubview:self.statsLabel];
        cy += 82;

        CGRect f = card.frame;
        f.size.height = cy;
        card.frame = f;
    }

    // 4. 白皙皮肤
    {
        UIView *card = [self cardAtTop:y height:96];
        UILabel *skTitle = [self labelWithText:@"白皙皮肤（点选即同步键盘）"
                                         font:[UIFont boldSystemFontOfSize:14]
                                        color:[UIColor labelColor] lines:1];
        skTitle.frame = CGRectMake(ip, 12, innerW, 22);
        [card addSubview:skTitle];

        NSArray *skins = [IMESkin allSkins];
        NSInteger n = MAX(1, skins.count);
        CGFloat gap = 6;
        CGFloat bw = (innerW - (n - 1) * gap) / n;
        for (NSInteger i = 0; i < skins.count; i++) {
            NSDictionary *s = skins[i];
            BOOL active = (i == [IMESkin shared].index);
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = CGRectMake(ip + i * (bw + gap), 42, bw, 40);
            [b setTitle:s[@"name"] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:11 weight:active ? UIFontWeightSemibold : UIFontWeightRegular];
            [b setTitleColor:active ? [UIColor whiteColor] : s[@"text"] forState:UIControlStateNormal];
            b.backgroundColor = active ? s[@"accent"] : s[@"kbd"];
            b.layer.cornerRadius = 8;
            b.layer.borderWidth = 1;
            b.layer.borderColor = [s[@"sep"] CGColor];
            b.tag = 5000 + i;
            [b addTarget:self action:@selector(tapSkin:) forControlEvents:UIControlEventTouchUpInside];
            [card addSubview:b];
        }
    }

    // 5. 试打区
    {
        UIView *card = [self cardAtTop:y height:90];
        UILabel *tt = [self labelWithText:@"试打区（切换极跃输入法后打字测试）"
                                    font:[UIFont boldSystemFontOfSize:14]
                                   color:[UIColor labelColor] lines:1];
        tt.frame = CGRectMake(ip, 12, innerW, 22);
        [card addSubview:tt];

        UITextField *tf = [[UITextField alloc] initWithFrame:CGRectMake(ip, 42, innerW, 36)];
        tf.placeholder = @"试试打 nihao，再改选别的词";
        tf.borderStyle = UITextBorderStyleRoundedRect;
        tf.backgroundColor = [UIColor whiteColor];
        tf.font = [UIFont systemFontOfSize:14];
        tf.autocorrectionType = UITextAutocorrectionTypeNo;
        [card addSubview:tf];
    }

    // 6. 我的记忆词库
    {
        UIView *card = [self cardAtTop:y height:364];
        UILabel *mt = [self labelWithText:@"我的记忆词库"
                                    font:[UIFont boldSystemFontOfSize:16]
                                   color:[UIColor labelColor] lines:1];
        mt.frame = CGRectMake(ip, 12, innerW, 24);
        [card addSubview:mt];

        self.searchField = [[UITextField alloc] initWithFrame:CGRectMake(ip, 42, innerW, 32)];
        self.searchField.placeholder = @"搜索记忆词或拼音";
        self.searchField.borderStyle = UITextBorderStyleRoundedRect;
        self.searchField.backgroundColor = [UIColor whiteColor];
        self.searchField.font = [UIFont systemFontOfSize:13];
        [self.searchField addTarget:self action:@selector(searchChanged) forControlEvents:UIControlEventEditingChanged];
        [card addSubview:self.searchField];

        self.table = [[UITableView alloc] initWithFrame:CGRectMake(ip, 82, innerW, 230) style:UITableViewStylePlain];
        self.table.backgroundColor = [UIColor whiteColor];
        self.table.dataSource = self;
        self.table.delegate = self;
        self.table.rowHeight = 36;
        self.table.tableFooterView = [UIView new];
        [card addSubview:self.table];

        NSArray *titles = @[@"导出记忆", @"导入记忆", @"清空记忆"];
        NSArray *sels = @[@"exportMemory", @"importMemory", @"clearMemory"];
        CGFloat bw = (innerW - 16) / 3.0;
        for (NSInteger i = 0; i < 3; i++) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
            b.frame = CGRectMake(ip + i * (bw + 8), 320, bw, 32);
            [b setTitle:titles[i] forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:13];
            b.backgroundColor = [UIColor colorWithRed:0.90 green:0.93 blue:0.97 alpha:1.0];
            b.layer.cornerRadius = 6;
            [b addTarget:self action:NSSelectorFromString(sels[i]) forControlEvents:UIControlEventTouchUpInside];
            [card addSubview:b];
        }
    }

    [self layoutCards];
}

- (void)layoutCards {
    CGFloat y = self.headerBottom;
    for (UIView *card in self.cards) {
        CGRect f = card.frame;
        f.origin.y = y;
        card.frame = f;
        y += f.size.height + 12;
    }
    self.scroll.contentSize = CGSizeMake(CGRectGetWidth(self.view.bounds), y + 24);
}

- (NSString *)keyboardDiagnostics {
    NSString *hostID = [[NSBundle mainBundle] bundleIdentifier] ?: @"未知";
    NSString *appex = [[NSBundle mainBundle] pathForResource:@"JiyueKeyboard"
                                                    ofType:@"appex"
                                               inDirectory:@"PlugIns"];
    NSString *os = [UIDevice currentDevice].systemVersion;
    if (appex.length == 0) {
        return [NSString stringWithFormat:@"宿主：%@\n键盘扩展：未嵌入（签名工具丢掉了 PlugIns）\n系统：iOS %@", hostID, os];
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
            @"宿主：%@\n扩展：%@\n注册点：%@ %@  入口：%@\n最低系统：%@  二进制：%@  前缀：%@\n系统：iOS %@",
            hostID, extID, point, pointOK ? @"✓" : @"✗", cls,
            minOS, binOK ? @"✓" : @"✗", prefixOK ? @"匹配 ✓" : @"不匹配 ✗", os];
}

- (void)refresh {
    self.diagLabel.text = [self keyboardDiagnostics];
    self.diagDetailLabel.text = [[IMEDiag shared] summaryText];
    IMEEngine *eng = [IMEEngine shared];
    NSDictionary *s = [eng stats];
    self.statsLabel.text = [NSString stringWithFormat:
        @"内置词库：%@ 条真实高频词\n主流联想：%@ 条接续规则\n个人记忆：%@ 个选词 / %@ 条联想\n存储模式：%@",
        s[@"builtinWords"], s[@"builtinBigrams"], s[@"personalWords"], s[@"personalPairs"],
        [s[@"appGroup"] boolValue] ? @"App Group 共享（与键盘实时同步）" : @"键盘独立容器（记忆持久保留）"];

    CGFloat innerW = MAX(120, CGRectGetWidth(self.view.bounds) - 2 * self.cardSide - 2 * self.innerPad);

    CGFloat dh = [self heightForLabel:self.diagLabel width:innerW];
    CGRect df = self.diagLabel.frame;
    df.size.height = MAX(70, dh);
    self.diagLabel.frame = df;
    CGFloat ddh = [self heightForLabel:self.diagDetailLabel width:innerW];
    CGRect ddf = self.diagDetailLabel.frame;
    ddf.size.height = MAX(70, ddh);
    self.diagDetailLabel.frame = ddf;
    UIView *diagCard = self.diagLabel.superview;
    CGRect dcf = diagCard.frame;
    dcf.size.height = CGRectGetMaxY(ddf) + 42;
    diagCard.frame = dcf;

    CGFloat sh = [self heightForLabel:self.statsLabel width:innerW];
    CGRect sf = self.statsLabel.frame;
    sf.size.height = MAX(70, sh);
    self.statsLabel.frame = sf;
    UIView *statCard = self.statsLabel.superview;
    CGRect scf = statCard.frame;
    scf.size.height = CGRectGetMaxY(sf) + 12;
    statCard.frame = scf;

    [self layoutCards];

    self.allRows = [eng personalWordsSorted];
    [self searchChanged];
}

- (void)searchChanged {
    NSString *q = self.searchField.text.lowercaseString ?: @"";
    if (q.length == 0) {
        NSInteger n = MIN(200, self.allRows.count);
        self.rows = [self.allRows subarrayWithRange:NSMakeRange(0, n)];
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

- (void)uploadDiagnostics {
    NSDictionary *res = [[IMEDiag shared] reportSync:@"host_manual" role:@"host" extra:nil];
    [self refresh];
    if ([res[@"code"] respondsToSelector:@selector(intValue)] && [res[@"code"] intValue] == 0) {
        [self toast:[NSString stringWithFormat:@"上报成功：%@", res[@"data"][@"id"] ?: @"已记录"]];
    } else {
        [self toast:[NSString stringWithFormat:@"上报返回：%@", res[@"error"] ?: [res description]]];
    }
}

- (void)copyDiagnostics {
    NSDictionary *snap = [[IMEDiag shared] snapshotForRole:@"host"];
    NSData *data = [NSJSONSerialization dataWithJSONObject:snap options:NSJSONWritingPrettyPrinted error:nil];
    if (!data) { [self toast:@"诊断数据生成失败"]; return; }
    [UIPasteboard generalPasteboard].string = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    [self toast:@"完整诊断 JSON 已复制"];
}

- (void)openSettings {
    NSURL *u = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
    UIApplication *app = [UIApplication sharedApplication];
    if (u && [app canOpenURL:u]) {
        [app openURL:u options:@{} completionHandler:nil];
    }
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
