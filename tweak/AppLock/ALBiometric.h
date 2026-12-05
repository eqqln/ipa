//
//  ALBiometric.h
//  AppLock · Face ID / Touch ID
//

#import "ALCommon.h"

@interface ALBiometric : NSObject

/* 设备是否支持且已录入生物特征 */
+ (BOOL)available;
/* 生物特征类型名：面容 ID / 触控 ID / 密码 */
+ (NSString *)biometryName;
/* 发起验证，回调在主线程 */
+ (void)authenticate:(NSString *)reason completion:(void (^)(BOOL ok, NSString *err))completion;

@end
