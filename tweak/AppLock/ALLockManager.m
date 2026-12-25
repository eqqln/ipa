//
//  ALLockManager.m
//

#import "ALLockManager.h"
#import "ALStore.h"
#import "ALLockViewController.h"
#import "ALSettingsViewController.h"

@interface ALLockManager ()
@property (nonatomic, strong) UIWindow *lockWindow;
@property (nonatomic, strong) UINavigationController *nav;
@property (nonatomic, strong) UIView *snapshotShield;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL presenting;
@property (nonatomic, assign) BOOL unlocked;
@property (nonatomic, assign) BOOL inBackground;
@end

@implementation ALLockManager

+ (instancetype)shared {
    static ALLockManager *m = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ m = [[ALLockManager alloc] init]; });
    return m;
}

- (instancetype)init {
    if ((self = [super init])) {
        _unlocked = NO;
    }
    return self;
}

#pragma mark - 窗口

- (UIWindow *)makeWindow {
    UIWindow *w = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]]) {
                w = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)s];
                break;
            }
        }
    }
    if (!w) w = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    w.windowLevel = UIWindowLevelAlert + 1;
    w.backgroundColor = [UIColor blackColor];
    w.rootViewController = [[UIViewController alloc] init];   /* 占位，避免 nil root */
    return w;
}

- (UIViewController *)topMost {
    UIWindow *kw = nil;
    if (@available(iOS 13.0, *)) {
        for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
            if ([s isKindOfClass:[UIWindowScene class]]) {
                for (UIWindow *w in ((UIWindowScene *)s).windows) {
                    if (w.isKeyWindow) { kw = w; break; }
                }
                if (kw) break;
            }
        }
    }
    if (!kw) kw = [UIApplication sharedApplication].keyWindow;
    UIViewController *vc = kw.rootViewController;
    while (vc.presentedViewController) vc = vc.presentedViewController;
    return vc;
}

#pragma mark - 启动

- (void)start {
    if (self.started) return;
    self.started = YES;

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self selector:@selector(appDidBecomeActive:)
               name:UIApplicationDidBecomeActiveNotification object:nil];
    [nc addObserver:self selector:@selector(appWillResignActive:)
               name:UIApplicationWillResignActiveNotification object:nil];
    [nc addObserver:self selector:@selector(appDidEnterBackground:)
               name:UIApplicationDidEnterBackgroundNotification object:nil];
    [nc addObserver:self selector:@selector(appWillEnterForeground:)
               name:UIApplicationWillEnterForegroundNotification object:nil];
    if (@available(iOS 11.0, *)) {
        [nc addObserver:self selector:@selector(screenCaptureChanged:)
                   name:UIScreenCapturedDidChangeNotification object:nil];
    }

    /* 首次启动立即判定 */
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @try { [self evaluateInitial]; }
        @catch (NSException *e) { AL_LOG(@"evaluateInitial 异常: %@", e); }
    });
}

- (void)evaluateInitial {
    ALStore *st = [ALStore shared];
    BOOL rollback = [st detectClockRollback];
    if (rollback) {
        /* 系统时间被回拨，视为可疑，直接上锁并叠加锁定 */
        [st setLockUntil:[[NSDate date] timeIntervalSince1970] + 300];
        [st audit:@"防回拨" detail:@"检测到系统时间倒退，强制加锁 5 分钟"];
    }
    if (![st hasPasscode]) {
        [self showLockWithMode:ALLockModeSetup];
    } else {
        [self showLockWithMode:ALLockModeUnlock];
    }
}

#pragma mark - 上锁 / 解锁

- (void)lockNow {
    self.unlocked = NO;
    [self showLockWithMode:ALLockModeUnlock];
}

- (BOOL)isUnlocked { return self.unlocked; }

- (void)showLockWithMode:(ALLockMode)mode {
    if (self.presenting) return;
    /* 已经在锁屏页且模式相同，不重复构建 */
    if (!self.lockWindow.isHidden &&
        [self.nav.topViewController isKindOfClass:[ALLockViewController class]] &&
        ((ALLockViewController *)self.nav.topViewController).mode == mode) {
        return;
    }
    self.presenting = YES;
    self.unlocked = NO;

    dispatch_async(dispatch_get_main_queue(), ^{
      @try {
        if (!self.lockWindow) self.lockWindow = [self makeWindow];

        ALLockViewController *vc = [[ALLockViewController alloc] initWithMode:mode];
        __weak typeof(self) ws = self;
        vc.onSuccess = ^{ [ws handleSuccess]; };
        vc.onCancel  = ^{ if (mode != ALLockModeUnlock) [ws handleCancel]; };
        vc.onRequestSettings = ^{ [ws openSettings]; };

        self.nav = [[UINavigationController alloc] initWithRootViewController:vc];
        self.nav.navigationBarHidden = YES;
        self.lockWindow.rootViewController = self.nav;
        self.lockWindow.hidden = NO;
        [self.lockWindow makeKeyAndVisible];

        self.presenting = NO;
        AL_LOG(@"lock presented mode=%ld", (long)mode);
      } @catch (NSException *e) {
        self.presenting = NO;
        AL_LOG(@"showLock 异常: %@", e);   /* 锁屏构建失败放行，绝不把宿主 App 带走 */
      }
    });
}

- (void)handleSuccess {
    ALStore *st = [ALStore shared];
    [st setLastActive:[[NSDate date] timeIntervalSince1970]];
    self.unlocked = YES;
    [UIView animateWithDuration:0.22 animations:^{
        self.lockWindow.alpha = 0;
    } completion:^(BOOL finished) {
        self.lockWindow.hidden = YES;
        self.lockWindow.alpha = 1;
        self.lockWindow.rootViewController = [[UIViewController alloc] init];
    }];
    AL_LOG(@"unlocked");
}

- (void)handleCancel {
    /* 设置/改密流程被取消：回到解锁页 */
    [self showLockWithMode:ALLockModeUnlock];
}

#pragma mark - 设置面板

- (void)presentSettings {
    [self openSettings];
}

- (void)openSettings {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (!self.lockWindow) self.lockWindow = [self makeWindow];
        self.lockWindow.hidden = NO;
        [self.lockWindow makeKeyAndVisible];

        ALSettingsViewController *s = [[ALSettingsViewController alloc] init];
        UINavigationController *n = [[UINavigationController alloc] initWithRootViewController:s];
        n.navigationBarHidden = YES;
        __weak typeof(self) ws = self;
        s.onClose = ^{
            [ws showLockWithMode:ALLockModeUnlock];
        };
        self.nav = n;                       /* 同步引用，否则 showLock 的去重逻辑会误判 */
        self.lockWindow.rootViewController = n;
    });
}

#pragma mark - 生命周期

- (void)appDidBecomeActive:(NSNotification *)n {
    if (self.snapshotShield) {
        [self.snapshotShield removeFromSuperview];
        self.snapshotShield = nil;
    }
    if (self.inBackground) {
        self.inBackground = NO;
        ALStore *st = [ALStore shared];
        double timeout = [st timeoutInterval];
        double last = [st lastActive];
        double now  = [[NSDate date] timeIntervalSince1970];
        double away = (last > 0) ? (now - last) : 1e9;

        BOOL shouldLock = NO;
        if (timeout >= 0 && away >= timeout) shouldLock = YES;
        if ([st remainingLockSeconds] > 0) shouldLock = YES;
        if (!self.unlocked) shouldLock = YES;
        /* 站点内容密码 + 不记住解锁：每次回到前台都要重新验证 */
        if ([st hasExternalLock] && ![st externalRemember]) shouldLock = YES;

        if (shouldLock && [st hasPasscode]) {
            AL_LOG(@"relock: away=%.0fs timeout=%.0fs", away, timeout);
            [self showLockWithMode:ALLockModeUnlock];
        }
    }
}

- (void)appWillResignActive:(NSNotification *)n {
    [[ALStore shared] setLastActive:[[NSDate date] timeIntervalSince1970]];
    [self installSnapshotShield];
}

- (void)appDidEnterBackground:(NSNotification *)n {
    self.inBackground = YES;
    [[ALStore shared] setLastActive:[[NSDate date] timeIntervalSince1970]];
    [self installSnapshotShield];
}

- (void)appWillEnterForeground:(NSNotification *)n {
    /* 统一在 didBecomeActive 里判定，这里只清遮罩 */
}

#pragma mark - 快照遮罩

- (void)installSnapshotShield {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *kw = nil;
        if (@available(iOS 13.0, *)) {
            for (UIScene *s in [UIApplication sharedApplication].connectedScenes) {
                if ([s isKindOfClass:[UIWindowScene class]]) {
                    for (UIWindow *w in ((UIWindowScene *)s).windows) {
                        if (w.isKeyWindow) { kw = w; break; }
                    }
                    if (kw) break;
                }
            }
        }
        if (!kw) kw = [UIApplication sharedApplication].keyWindow;
        if (!kw) return;
        if (self.snapshotShield) [self.snapshotShield removeFromSuperview];

        UIView *shield = [[UIView alloc] initWithFrame:kw.bounds];
        shield.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        shield.backgroundColor = [UIColor colorWithRed:0.04 green:0.05 blue:0.08 alpha:1.0];
        shield.userInteractionEnabled = NO;

        UILabel *logo = [[UILabel alloc] init];
        logo.text = @"🔒";
        logo.font = [UIFont systemFontOfSize:52];
        logo.textAlignment = NSTextAlignmentCenter;
        logo.frame = shield.bounds;
        [shield addSubview:logo];

        [kw addSubview:shield];
        self.snapshotShield = shield;
    });
}

#pragma mark - 录屏检测

- (void)screenCaptureChanged:(NSNotification *)n {
    BOOL captured = NO;
    if (@available(iOS 11.0, *)) captured = [UIScreen mainScreen].isCaptured;
    if (captured) {
        [[ALStore shared] audit:@"屏幕录制" detail:@"检测到录屏行为"];
        dispatch_async(dispatch_get_main_queue(), ^{
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:@"检测到屏幕录制"
                                                                       message:@"当前画面正在被录制，请注意隐私。"
                                                                preferredStyle:UIAlertControllerStyleAlert];
            [ac addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
            UIViewController *top = [self topMost];
            if (top) [top presentViewController:ac animated:YES completion:nil];
        });
    }
}

@end
