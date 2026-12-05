//
//  ALStore.h
//  AppLock · 配置 / 密码 / 审计日志 存储层
//

#import "ALCommon.h"

@interface ALStore : NSObject

+ (instancetype)shared;

/* ---- 初始化状态 ---- */
- (BOOL)hasPasscode;
- (void)markInited;

/* ---- 密码 ---- */
- (BOOL)setPasscode:(NSString *)pass;
- (BOOL)verifyPasscode:(NSString *)pass;
- (NSInteger)passLength;

/* ---- 配置 ---- */
- (double)timeoutInterval;
- (void)setTimeoutInterval:(double)v;
- (BOOL)bioEnabled;
- (void)setBioEnabled:(BOOL)v;
- (NSInteger)theme;                       /* 0 深 1 浅 2 系统 */
- (void)setTheme:(NSInteger)v;
- (UIColor *)accentColor;
- (void)setAccentColor:(UIColor *)c;

/* ---- 失败计数 / 锁定 ---- */
- (NSInteger)failCount;
- (void)setFailCount:(NSInteger)v;
- (double)lockUntil;                      /* 时间戳，0 = 未锁 */
- (void)setLockUntil:(double)ts;
- (BOOL)isLockedOut;
- (double)remainingLockSeconds;

/* ---- 后台时间 ---- */
- (double)lastActive;
- (void)setLastActive:(double)ts;

/* ---- 时间回拨检测 ---- */
- (BOOL)detectClockRollback;

/* ---- 审计日志 ---- */
- (void)audit:(NSString *)event detail:(NSString *)detail;
- (NSArray<NSDictionary *> *)auditLogs;
- (void)clearAuditLogs;

/* ---- 重置 ---- */
- (void)resetAll;

@end
