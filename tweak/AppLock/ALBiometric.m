//
//  ALBiometric.m
//  AppLock · Face ID / Touch ID
//
//  重要：iOS 会在调用 LocalAuthentication（canEvaluatePolicy /
//  evaluatePolicy）时校验宿主 Info.plist 是否有 NSFaceIDUsageDescription。
//  宿主 App 没声明该键时，系统会直接按 TCC 违规杀掉整个进程
//  （"attempted to access privacy-sensitive data without a usage description"），
//  这种终止不是 NSException，任何防闪退插件都拦不住。
//  所以这里先检查 Info.plist：没有声明就当作「不支持生物识别」，只走数字密码。
//

#import "ALBiometric.h"
#import <LocalAuthentication/LocalAuthentication.h>

@implementation ALBiometric

/* 宿主 Info.plist 是否声明了面容 ID 用途说明 */
+ (BOOL)hasFaceIDUsage {
    id v = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"NSFaceIDUsageDescription"];
    return [v isKindOfClass:[NSString class]] && [(NSString *)v length] > 0;
}

+ (LAContext *)freshContext {
    LAContext *ctx = [[LAContext alloc] init];
    ctx.localizedFallbackTitle = @"输入密码";
    ctx.localizedCancelTitle = @"取消";
    return ctx;
}

+ (BOOL)available {
    if (![self hasFaceIDUsage]) return NO;   /* 没声明用途 → 绝不触碰 LAContext */
    @try {
        LAContext *ctx = [self freshContext];
        NSError *err = nil;
        BOOL ok = [ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:&err];
        return ok;
    } @catch (NSException *e) {
        return NO;
    }
}

+ (NSString *)biometryName {
    if (![self hasFaceIDUsage]) return @"密码";
    @try {
        LAContext *ctx = [self freshContext];
        NSError *err = nil;
        if (![ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:&err]) {
            return @"密码";
        }
        if (@available(iOS 11.0, *)) {
            switch (ctx.biometryType) {
                case LABiometryTypeFaceID: return @"面容 ID";
                case LABiometryTypeTouchID: return @"触控 ID";
                default: return @"生物识别";
            }
        }
        return @"触控 ID";
    } @catch (NSException *e) {
        return @"密码";
    }
}

+ (void)authenticate:(NSString *)reason completion:(void (^)(BOOL, NSString *))completion {
    if (![self hasFaceIDUsage]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(NO, @"请使用密码解锁");
        });
        return;
    }
    @try {
        LAContext *ctx = [self freshContext];
        NSError *err = nil;
        if (![ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:&err]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(NO, err.localizedDescription ?: @"不可用");
            });
            return;
        }
        [ctx evaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics
            localizedReason:reason ?: @"解锁应用"
                      reply:^(BOOL success, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) {
                    completion(success, success ? nil : (error.localizedDescription ?: @"验证失败"));
                }
            });
        }];
    } @catch (NSException *e) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(NO, @"请使用密码解锁");
        });
    }
}

@end
