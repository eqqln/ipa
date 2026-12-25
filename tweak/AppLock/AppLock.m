//
//  AppLock.m
//  AppLock · 全屏数字密码锁（入口）
//
//  设计要点：
//    1. 独立 UIWindow（UIWindowLevelAlert + 1）承载锁屏，与宿主 App 的窗口完全隔离，
//       宿主无论怎么重建 rootViewController 都盖不掉锁屏；
//    2. 密码只存 sha256(salt|pass|bundleId)，盐随机 16 字节，双写 Keychain +
//       UserDefaults，定长比较防时序侧信道；
//    3. 失败退避：30s → 60s → 5min → 30min → 1h → 每多一次 +1h，锁定期禁用键盘与生物识别；
//    4. 后台超时可配（立即 / 15s / 30s / 1min / 5min / 10min / 从不），默认 30s；
//    5. 系统时间回拨检测，回拨超过 2 分钟直接叠 5 分钟锁；
//    6. 进后台挂快照遮罩，防 App Switcher 泄露锁屏画面；
//    7. 录屏检测（iOS 11+ isCaptured）实时告警并写审计日志；
//    8. 长按标题 3 秒 → 校验密码 → 安全设置面板（改密 / 位数 / 生物识别 /
//       超时 / 主题 / 强调色 / 审计日志 / 重置）。
//
//  编译：
//    clang -dynamiclib -arch arm64 -isysroot $SDK -miphoneos-version-min=13.0 \
//          -fobjc-arc -O2 \
//          -framework Foundation -framework UIKit -framework QuartzCore \
//          -framework Security -framework LocalAuthentication -framework AudioToolbox \
//          tweak/AppLock/*.m -o AppLock.dylib
//

#import "ALCommon.h"
#import "ALLockManager.h"
#import "ALStore.h"

@interface ALBootstrap : NSObject @end

@implementation ALBootstrap

+ (void)load {
    @try {
      @autoreleasepool {
        AL_LOG(@"dylib loaded, bundle=%@", [[NSBundle mainBundle] bundleIdentifier]);

        /* App 可能还在启动阶段，等 runloop 稳定后再挂窗口；
         * 若此刻处于后台（后台唤醒），等下次 active 再挂。 */
        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidFinishLaunchingNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                @try { [[ALLockManager shared] start]; }
                @catch (NSException *e) { AL_LOG(@"start 异常: %@", e); }
            });
        }];

        /* 兜底：某些宿主不发 DidFinishLaunching（如插件化容器），2 秒后强制启动 */
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try {
                if ([UIApplication sharedApplication].applicationState == UIApplicationStateActive) {
                    [[ALLockManager shared] start];
                }
            } @catch (NSException *e) { AL_LOG(@"start 异常: %@", e); }
        });
      }
    } @catch (NSException *e) {
        AL_LOG(@"load 异常: %@", e);
    }
}

@end
