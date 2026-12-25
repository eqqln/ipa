//
//  ALBiometric.h
//  AppLock · Face ID / Touch ID
//

#import "ALCommon.h"

@interface ALBiometric : NSObject

/* 宿主 Info.plist 是否声明了 NSFaceIDUsageDescription（没声明就不能碰 LAContext，否则被 TCC 杀进程） */
+ (BOOL)hasFaceIDUsage;

/* 设备是否支持且已录入生物特征 */
+ (BOOL)available;
/* 生物特征类型名：面容 ID / 触控 ID / 密码 */
+ (NSString *)biometryName;
/* 发起验证，回调在主线程 */
+ (void)authenticate:(NSString *)reason completion:(void (^)(BOOL ok, NSString *err))completion;

@end
