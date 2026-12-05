//
//  ALBiometric.m
//

#import "ALBiometric.h"
#import <LocalAuthentication/LocalAuthentication.h>

@implementation ALBiometric

+ (LAContext *)freshContext {
    LAContext *ctx = [[LAContext alloc] init];
    ctx.localizedFallbackTitle = @"输入密码";
    ctx.localizedCancelTitle = @"取消";
    return ctx;
}

+ (BOOL)available {
    LAContext *ctx = [self freshContext];
    NSError *err = nil;
    BOOL ok = [ctx canEvaluatePolicy:LAPolicyDeviceOwnerAuthenticationWithBiometrics error:&err];
    return ok;
}

+ (NSString *)biometryName {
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
}

+ (void)authenticate:(NSString *)reason completion:(void (^)(BOOL, NSString *))completion {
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
}

@end
