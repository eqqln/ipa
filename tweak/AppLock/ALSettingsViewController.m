//
//  ALSettingsViewController.m
//

#import "ALSettingsViewController.h"
#import "ALStore.h"
#import "ALBiometric.h"
#import "ALLockViewController.h"

@interface ALSettingsViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, strong) NSArray *sections;
@end

@implementation ALSettingsViewController

- (BOOL)prefersStatusBarHidden { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithRed:0.06 green:0.07 blue:0.10 alpha:1];
    [self buildSections];
    [self buildTable];
}

- (void)buildSections {
    self.sections = @[
        @{ @"title": @"安全",
           @"rows": @[ @{ @"k": @"change",  @"t": @"修改密码" },
                       @{ @"k": @"length",  @"t": @"密码位数" },
                       @{ @"k": @"bio",     @"t": @"生物识别解锁" } ] },
        @{ @"title": @"锁定策略",
           @"rows": @[ @{ @"k": @"timeout", @"t": @"离开后自动锁定" },
                       @{ @"k": @"fail",    @"t": @"失败次数 / 锁定状态" } ] },
        @{ @"title": @"外观",
           @"rows": @[ @{ @"k": @"theme",   @"t": @"主题" },
                       @{ @"k": @"accent",  @"t": @"强调色" } ] },
        @{ @"title": @"审计",
           @"rows": @[ @{ @"k": @"logs",    @"t": @"解锁日志" },
                       @{ @"k": @"reset",   @"t": @"重置全部设置" } ] },
        @{ @"title": @"关于",
           @"rows": @[ @{ @"k": @"about",   @"t": @"AppLock · 全屏密码锁" } ] },
    ];
}

- (void)buildTable {
    self.table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStyleInsetGrouped];
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.backgroundColor = [UIColor clearColor];
    self.table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.table.separatorColor = [UIColor colorWithWhite:1 alpha:0.08];
    [self.view addSubview:self.table];

    UILabel *head = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 54)];
    head.text = @"  安全设置";
    head.textColor = [UIColor whiteColor];
    head.font = [UIFont systemFontOfSize:28 weight:UIFontWeightBold];
    head.textAlignment = NSTextAlignmentLeft;
    self.table.tableHeaderView = head;

    /* 导航栏隐藏，关闭按钮自绘在右上角 */
    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    [done setTitle:@"关闭" forState:UIControlStateNormal];
    [done setTitleColor:[[ALStore shared] accentColor] forState:UIControlStateNormal];
    done.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    done.frame = CGRectMake(self.view.bounds.size.width - 76, 44, 60, 40);
    done.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleBottomMargin;
    [done addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:done];
}

- (void)close {
    if (self.onClose) self.onClose();
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tv { return self.sections.count; }

- (NSString *)tableView:(UITableView *)tv titleForHeaderInSection:(NSInteger)s {
    return self.sections[s][@"title"];
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s {
    return [self.sections[s][@"rows"] count];
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    static NSString *cid = @"ALSetCell";
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:cid];
    if (!c) c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:cid];
    NSDictionary *row = self.sections[ip.section][@"rows"][ip.row];
    c.textLabel.text = row[@"t"];
    c.textLabel.textColor = [UIColor whiteColor];
    c.backgroundColor = [UIColor colorWithWhite:1 alpha:0.055];
    c.selectionStyle = UITableViewCellSelectionStyleNone;
    c.detailTextLabel.textColor = [UIColor colorWithWhite:1 alpha:0.45];
    c.accessoryView = nil;
    c.accessoryType = UITableViewCellAccessoryNone;

    ALStore *st = [ALStore shared];
    NSString *k = row[@"k"];

    if ([k isEqualToString:@"length"]) {
        c.detailTextLabel.text = [NSString stringWithFormat:@"%ld 位", (long)[st passLength]];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if ([k isEqualToString:@"bio"]) {
        UISwitch *sw = [[UISwitch alloc] init];
        sw.onTintColor = [st accentColor];
        sw.on = [st bioEnabled];
        sw.tag = 1001;
        [sw addTarget:self action:@selector(bioChanged:) forControlEvents:UIControlEventValueChanged];
        c.accessoryView = sw;
        c.detailTextLabel.text = [ALBiometric available] ? [ALBiometric biometryName] : @"设备不支持";
        if (![ALBiometric available]) sw.enabled = NO;
    } else if ([k isEqualToString:@"timeout"]) {
        double t = [st timeoutInterval];
        c.detailTextLabel.text = [self timeoutText:t];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if ([k isEqualToString:@"fail"]) {
        c.detailTextLabel.text = [self failText];
    } else if ([k isEqualToString:@"theme"]) {
        NSInteger t = [st theme];
        c.detailTextLabel.text = (t == 0 ? @"深色" : (t == 1 ? @"浅色" : @"跟随系统"));
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if ([k isEqualToString:@"accent"]) {
        UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 22, 22)];
        dot.backgroundColor = [st accentColor];
        dot.layer.cornerRadius = 11;
        c.accessoryView = dot;
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if ([k isEqualToString:@"logs"]) {
        c.detailTextLabel.text = [NSString stringWithFormat:@"%lu 条",
                                  (unsigned long)[[st auditLogs] count]];
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    } else if ([k isEqualToString:@"reset"]) {
        c.textLabel.textColor = [UIColor colorWithRed:0.95 green:0.32 blue:0.34 alpha:1];
    } else if ([k isEqualToString:@"about"]) {
        c.detailTextLabel.text = @"v2.0";
    } else if ([k isEqualToString:@"change"]) {
        c.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    }
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    NSDictionary *row = self.sections[ip.section][@"rows"][ip.row];
    NSString *k = row[@"k"];
    if ([k isEqualToString:@"change"])       [self changePasscode];
    else if ([k isEqualToString:@"length"])  [self chooseLength];
    else if ([k isEqualToString:@"timeout"]) [self chooseTimeout];
    else if ([k isEqualToString:@"theme"])   [self chooseTheme];
    else if ([k isEqualToString:@"accent"])  [self chooseAccent];
    else if ([k isEqualToString:@"logs"])    [self showLogs];
    else if ([k isEqualToString:@"reset"])   [self confirmReset];
}

- (NSString *)timeoutText:(double)t {
    if (t < 0) return @"从不";
    if (t == 0) return @"立即";
    return ALFormatDuration(t);
}

- (NSString *)failText {
    ALStore *st = [ALStore shared];
    double rem = [st remainingLockSeconds];
    if (rem > 0) return [NSString stringWithFormat:@"%ld 次 · 锁 %@",
                         (long)[st failCount], ALFormatDuration(rem)];
    return [NSString stringWithFormat:@"%ld 次", (long)[st failCount]];
}

#pragma mark - 动作

- (void)bioChanged:(UISwitch *)sw {
    [[ALStore shared] setBioEnabled:sw.on];
    if (sw.on) {
        [ALBiometric authenticate:@"开启生物识别解锁" completion:^(BOOL ok, NSString *err) {
            if (!ok) { sw.on = NO; [[ALStore shared] setBioEnabled:NO]; }
        }];
    }
}

- (void)changePasscode {
    ALLockViewController *v = [[ALLockViewController alloc] initWithMode:ALLockModeChange];
    v.modalPresentationStyle = UIModalPresentationFullScreen;
    __weak typeof(self) ws = self;
    __weak ALLockViewController *wv = v;
    v.onSuccess = ^{
        [wv dismissViewControllerAnimated:YES completion:^{ [ws.table reloadData]; }];
    };
    v.onCancel = ^{ [wv dismissViewControllerAnimated:YES completion:nil]; };
    [self presentViewController:v animated:YES completion:nil];
}

- (void)chooseLength {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"密码位数"
                                                               message:@"修改位数会清空当前密码，需要重新设置"
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *n in @[@4, @6]) {
        [ac addAction:[UIAlertAction actionWithTitle:[NSString stringWithFormat:@"%@ 位", n]
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
            ALStore *st = [ALStore shared];
            if ([st passLength] == n.integerValue) return;
            [st resetAll];
            [[NSUserDefaults standardUserDefaults] setInteger:n.integerValue forKey:kALKeyLength];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [self reSetup];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.sourceView = self.view;
    ac.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)reSetup {
    ALLockViewController *v = [[ALLockViewController alloc] initWithMode:ALLockModeSetup];
    v.modalPresentationStyle = UIModalPresentationFullScreen;
    __weak typeof(self) ws = self;
    __weak ALLockViewController *wv = v;
    v.onSuccess = ^{
        [wv dismissViewControllerAnimated:YES completion:^{ [ws.table reloadData]; }];
    };
    [self presentViewController:v animated:YES completion:nil];
}

- (void)chooseTimeout {
    NSArray *opts = @[ @(-1), @0, @15, @30, @60, @300, @600 ];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"离开后自动锁定"
                                                               message:nil
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *n in opts) {
        double v = n.doubleValue;
        [ac addAction:[UIAlertAction actionWithTitle:[self timeoutText:v]
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
            [[ALStore shared] setTimeoutInterval:v];
            [self.table reloadData];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.sourceView = self.view;
    ac.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)chooseTheme {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"主题"
                                                               message:nil
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *names = @[@"深色", @"浅色", @"跟随系统"];
    for (NSInteger i = 0; i < names.count; i++) {
        [ac addAction:[UIAlertAction actionWithTitle:names[i]
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
            [[ALStore shared] setTheme:i];
            [self.table reloadData];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.sourceView = self.view;
    ac.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)chooseAccent {
    NSArray *hexes = @[@"3B82F6", @"22C55E", @"F59E0B", @"EF4444",
                       @"A855F7", @"06B6D4", @"EC4899", @"EAB308"];
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"强调色"
                                                               message:nil
                                                        preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSString *h in hexes) {
        UIColor *c = ALColorFromHex(h, [UIColor blueColor]);
        [ac addAction:[UIAlertAction actionWithTitle:h
                                              style:UIAlertActionStyleDefault
                                            handler:^(UIAlertAction *a) {
            [[ALStore shared] setAccentColor:c];
            [self.table reloadData];
        }]];
    }
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    ac.popoverPresentationController.sourceView = self.view;
    ac.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)showLogs {
    NSArray *logs = [[ALStore shared] auditLogs];
    NSMutableString *s = [NSMutableString string];
    if (logs.count == 0) [s appendString:@"暂无记录"];
    for (NSDictionary *d in logs) {
        [s appendFormat:@"%@  %@\n%@\n\n", d[@"t"], d[@"e"], d[@"d"]];
    }
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"解锁日志"
                                                               message:s
                                                        preferredStyle:UIAlertControllerStyleAlert];
    ac.view.tintColor = [[ALStore shared] accentColor];
    [ac addAction:[UIAlertAction actionWithTitle:@"清空" style:UIAlertActionStyleDestructive
                                        handler:^(UIAlertAction *a) {
        [[ALStore shared] clearAuditLogs];
        [self.table reloadData];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"关闭" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)confirmReset {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"重置全部设置"
                                                               message:@"将清除密码、锁定状态、审计日志。清除后需重新设置密码。"
                                                        preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:@"重置" style:UIAlertActionStyleDestructive
                                        handler:^(UIAlertAction *a) {
        [[ALStore shared] resetAll];
        [self.table reloadData];
        [self reSetup];
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

@end
