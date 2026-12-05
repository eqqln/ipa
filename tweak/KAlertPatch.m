//
//  KAlertPatch.m
//  台球世界 6.92 · KAlert 试用锁解除（辅助功能全保留）
//
//  设计原则：
//    1. KAlert 本体（TG：iOSKUKA.dylib）一个字节都不改
//       —— 它内置 __bpseal 对自身 __TEXT 做 SHA256 自校验，改代码必然被反查；
//    2. 主二进制只加一条 LC_LOAD_DYLIB，改的是 Mach-O 头区（0x37d0 之后）
//       —— __TEXT 各 section 从 0x4000 起，头区不在任何 section 内，
//          所以主二进制对 dylib 的 pluginTextSHA256 校验也不受影响；
//    3. 本 dylib 排在 KAlert 之后加载，此时 KAlertRemoteConfig 类已注册，
//       在 +load 里直接接管它的状态位；
//    4. getter 与 setter 双向接管：即使 KAlert 内部已经写过 trialExpired=YES，
//       读出来永远是 NO；即使它再写一次，也被强制改回。
//
//  编译：clang -dynamiclib -arch arm64 -isysroot $SDK -miphoneos-version-min=15.0
//              -fobjc-arc -framework Foundation tweak/KAlertPatch.m -o KAlertPatch.dylib
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreLocation/CoreLocation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <dispatch/dispatch.h>
#import <unistd.h>

#define KP_LOG(fmt, ...) NSLog(@"[KAlertPatch] " fmt, ##__VA_ARGS__)

typedef void (*SetBoolIMP)(id, SEL, BOOL);
typedef void (*SetObjIMP)(id, SEL, id);

/* 原实现备份 */
static SetBoolIMP o_setTrialExpired        = NULL;
static SetBoolIMP o_setFeatureAuthorized   = NULL;
static SetBoolIMP o_setNetworkError        = NULL;
static SetBoolIMP o_setRemoteTerminate     = NULL;
static SetBoolIMP o_setNeedsTelegram       = NULL;
static SetBoolIMP o_setFeatureEnable       = NULL;
static SetBoolIMP o_setEnable              = NULL;
static SetObjIMP  o_setGateReason          = NULL;
static SetObjIMP  o_setTrialEndAction      = NULL;
static SetObjIMP  o_setLicenseExpiresAt    = NULL;
static SetObjIMP  o_setFailAction          = NULL;

/* ============ 强制 getter ============ */
static BOOL kp_NO (id s, SEL c) { return NO;  }
static BOOL kp_YES(id s, SEL c) { return YES; }
static id   kp_nil(id s, SEL c) { return nil; }

/* licenseExpiresAt 是 double（NSTimeInterval），不能用 id/nil 接管：
 * 返回 0 会被判为「早已过期」。这里给 2100-01-01，等于永久授权。 */
static double kp_farFuture(id s, SEL c) { return 4102444800.0; }

/* ============ 强制 setter ============ */
static void kp_setTrialExpired(id s, SEL c, BOOL v) {
    if (o_setTrialExpired) o_setTrialExpired(s, c, NO);
}
static void kp_setFeatureAuthorized(id s, SEL c, BOOL v) {
    if (o_setFeatureAuthorized) o_setFeatureAuthorized(s, c, YES);
}
static void kp_setNetworkError(id s, SEL c, BOOL v) {
    if (o_setNetworkError) o_setNetworkError(s, c, NO);
}
static void kp_setRemoteTerminate(id s, SEL c, BOOL v) {
    if (o_setRemoteTerminate) o_setRemoteTerminate(s, c, NO);
}
static void kp_setNeedsTelegram(id s, SEL c, BOOL v) {
    if (o_setNeedsTelegram) o_setNeedsTelegram(s, c, NO);
}
static void kp_setFeatureEnable(id s, SEL c, BOOL v) {
    if (o_setFeatureEnable) o_setFeatureEnable(s, c, YES);
}
static void kp_setEnable(id s, SEL c, BOOL v) {
    if (o_setEnable) o_setEnable(s, c, YES);
}
static void kp_setGateReason(id s, SEL c, id v) {
    if (o_setGateReason) o_setGateReason(s, c, nil);
}
static void kp_setTrialEndAction(id s, SEL c, id v) {
    if (o_setTrialEndAction) o_setTrialEndAction(s, c, nil);
}
static void kp_setLicenseExpiresAt(id s, SEL c, id v) {
    if (o_setLicenseExpiresAt) o_setLicenseExpiresAt(s, c, nil);
}
static void kp_setFailAction(id s, SEL c, id v) {
    if (o_setFailAction) o_setFailAction(s, c, nil);
}

/* ============ 跳过整个授权校验（含联网） ============ */
static void kp_verify(id s, SEL c, id arg) {
    KP_LOG(@"verifyFeatureAuthorization: skipped (%s)", arg ? [[arg description] UTF8String] : "nil");
}

/* ============ hook 工具 ============ */
static IMP kp_hook(Class cls, const char *name, IMP repl, IMP *orig) {
    if (!cls || !name) return NULL;
    Method m = class_getInstanceMethod(cls, sel_registerName(name));
    if (!m) {
        KP_LOG(@"miss -%s", name);
        return NULL;
    }
    IMP old = method_getImplementation(m);
    if (orig) *orig = old;
    method_setImplementation(m, repl);
    return old;
}

static void kp_install(Class c) {
    if (!c) return;

    /* --- 读取侧：无条件返回放行状态 --- */
    kp_hook(c, "trialExpired",        (IMP)kp_NO,  NULL);
    kp_hook(c, "featureAuthorized",   (IMP)kp_YES, NULL);
    kp_hook(c, "verificationNetworkError", (IMP)kp_NO, NULL);
    kp_hook(c, "remoteTerminate",     (IMP)kp_NO,  NULL);
    kp_hook(c, "needsTelegramBinding",(IMP)kp_NO,  NULL);
    kp_hook(c, "needsProfileEnrollment", (IMP)kp_NO, NULL);
    kp_hook(c, "telegramBindingRequiredForCurrentApp", (IMP)kp_NO, NULL);
    kp_hook(c, "featureEnable",       (IMP)kp_YES, NULL);
    kp_hook(c, "enable",              (IMP)kp_YES, NULL);
    kp_hook(c, "popupEnable",         (IMP)kp_NO,  NULL);
    kp_hook(c, "updateEnable",        (IMP)kp_NO,  NULL);
    kp_hook(c, "forceUpdate",         (IMP)kp_NO,  NULL);
    kp_hook(c, "featureGateReason",   (IMP)kp_nil, NULL);
    kp_hook(c, "trialEndAction",      (IMP)kp_nil, NULL);
    kp_hook(c, "verificationFailureAction", (IMP)kp_nil, NULL);
    kp_hook(c, "licenseExpiresAt",    (IMP)kp_farFuture, NULL);

    /* --- 写入侧：任何写入都被改写成放行值 --- */
    kp_hook(c, "setTrialExpired:",        (IMP)kp_setTrialExpired,      (IMP *)&o_setTrialExpired);
    kp_hook(c, "setFeatureAuthorized:",   (IMP)kp_setFeatureAuthorized, (IMP *)&o_setFeatureAuthorized);
    kp_hook(c, "setVerificationNetworkError:", (IMP)kp_setNetworkError, (IMP *)&o_setNetworkError);
    kp_hook(c, "setRemoteTerminate:",     (IMP)kp_setRemoteTerminate,   (IMP *)&o_setRemoteTerminate);
    kp_hook(c, "setNeedsTelegramBinding:",(IMP)kp_setNeedsTelegram,     (IMP *)&o_setNeedsTelegram);
    kp_hook(c, "setFeatureEnable:",       (IMP)kp_setFeatureEnable,     (IMP *)&o_setFeatureEnable);
    kp_hook(c, "setEnable:",              (IMP)kp_setEnable,            (IMP *)&o_setEnable);
    kp_hook(c, "setFeatureGateReason:",   (IMP)kp_setGateReason,        (IMP *)&o_setGateReason);
    kp_hook(c, "setTrialEndAction:",      (IMP)kp_setTrialEndAction,    (IMP *)&o_setTrialEndAction);
    kp_hook(c, "setVerificationFailureAction:", (IMP)kp_setFailAction,  (IMP *)&o_setFailAction);
    /* setLicenseExpiresAt: 的参数是 double，签名不匹配会写坏栈，故不做写入侧接管，
     * 由 licenseExpiresAt 的 getter 恒返回 4102444800.0 覆盖。 */

    /* --- 整段校验直接跳过，不联网、不判时间 --- */
    kp_hook(c, "verifyFeatureAuthorization:", (IMP)kp_verify, NULL);

    KP_LOG(@"installed on %s", class_getName(c));
}

/* ============ 主动拉起定位授权 ============
 * 主二进制里 requestWhenInUseAuthorization 的引用数为 0 —— 游戏只查
 * authorizationStatus，从不主动申请权限。而「选择约战城市」必须拿到定位，
 * 状态停在 notDetermined 时城市列表恒为空，表现就是进不去城市。
 * 这里由插件代它申请一次；用户点「允许」后状态变 authorized，城市功能恢复。
 */
static CLLocationManager *gLocMgr = nil;
static BOOL gLocAsked = NO;

static void kp_askLocation(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gLocAsked) return;
        gLocAsked = YES;

        if (!gLocMgr) gLocMgr = [[CLLocationManager alloc] init];

        CLAuthorizationStatus st = kCLAuthorizationStatusNotDetermined;
        if ([CLLocationManager respondsToSelector:@selector(authorizationStatus)]) {
            st = [CLLocationManager authorizationStatus];
        }
        KP_LOG(@"location authorizationStatus = %d", (int)st);

        if (st == kCLAuthorizationStatusNotDetermined) {
            if ([gLocMgr respondsToSelector:@selector(requestWhenInUseAuthorization)]) {
                [gLocMgr requestWhenInUseAuthorization];
                KP_LOG(@"requested WhenInUse authorization");
            }
        } else if (st == kCLAuthorizationStatusAuthorizedWhenInUse ||
                   st == kCLAuthorizationStatusAuthorizedAlways) {
            [gLocMgr startUpdatingLocation];
            KP_LOG(@"already authorized, startUpdatingLocation");
        } else {
            KP_LOG(@"location denied/restricted, user must enable in Settings");
        }
    });
}

/* ============ 加载器 ============ */
@interface KAlertPatchLoader : NSObject @end
@implementation KAlertPatchLoader
+ (void)load {
    @autoreleasepool {
        Class c = objc_getClass("KAlertRemoteConfig");
        if (c) {
            kp_install(c);
        } else {
            /* 万一加载顺序被改动，后台轮询兜底（最多 10 秒） */
            dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_HIGH, 0), ^{
                for (int i = 0; i < 500; i++) {
                    Class cc = objc_getClass("KAlertRemoteConfig");
                    if (cc) { kp_install(cc); KP_LOG(@"installed delayed at i=%d", i); return; }
                    usleep(20000);
                }
                KP_LOG(@"KAlertRemoteConfig not found after 10s");
            });
        }

        /* App 进入前台后再申请定位权限，避免在启动早期弹框被系统吞掉 */
        [[NSNotificationCenter defaultCenter]
            addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil
                         queue:[NSOperationQueue mainQueue]
                    usingBlock:^(NSNotification *note) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                kp_askLocation();
            });
        }];

        /* 兜底：即使通知没来，启动 5 秒后也尝试一次 */
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            kp_askLocation();
        });
    }
}
@end
