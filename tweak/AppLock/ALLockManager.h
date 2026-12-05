//
//  ALLockManager.h
//  AppLock · 生命周期 / 窗口 / 锁定调度
//

#import "ALCommon.h"

@interface ALLockManager : NSObject

+ (instancetype)shared;

/* 启动（幂等，重复调用无副作用） */
- (void)start;

/* 立即上锁 */
- (void)lockNow;

/* 解锁状态 */
- (BOOL)isUnlocked;

/* 手动打开设置面板（会先校验密码） */
- (void)presentSettings;

@end
