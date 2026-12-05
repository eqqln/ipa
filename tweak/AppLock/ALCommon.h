//
//  ALCommon.h
//  AppLock · 全屏数字密码锁
//
//  公共宏 / 常量 / 工具声明。
//

#ifndef AL_COMMON_H
#define AL_COMMON_H

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import <math.h>

#define AL_LOG(fmt, ...) NSLog(@"[AppLock] " fmt, ##__VA_ARGS__)

/* ---------------- 配置键 ---------------- */
extern NSString *const kALKeyHash;          /* 密码哈希（sha256(salt|pass)） */
extern NSString *const kALKeySalt;          /* 随机盐 */
extern NSString *const kALKeyLength;        /* 密码位数 4 / 6 */
extern NSString *const kALKeyTimeout;       /* 后台超时秒数，-1 = 不锁，0 = 立即 */
extern NSString *const kALKeyBioEnabled;    /* 生物识别开关 */
extern NSString *const kALKeyTheme;         /* 0 深色 1 浅色 2 跟随系统 */
extern NSString *const kALKeyAccent;        /* 强调色 RGB hex 字符串 */
extern NSString *const kALKeyFailCount;     /* 累计失败次数 */
extern NSString *const kALKeyLockUntil;     /* 锁定截止时间戳（double） */
extern NSString *const kALKeyLastActive;    /* 上次退到后台的时间戳 */
extern NSString *const kALKeyLastSeenTime;  /* 上次运行时间戳，用于检测时间回拨 */
extern NSString *const kALKeyInited;        /* 已完成首次设密 */
extern NSString *const kALKeyAudit;         /* 审计日志数组 */

/* ---------------- 常量 ---------------- */
#define kALDefaultLength   ((NSInteger)4)
#define kALDefaultTimeout  ((double)30.0)

/* 失败次数 → 锁定时长（秒）。指数退避，越试越久。 */
static inline double ALBackoffSeconds(NSInteger fails) {
    if (fails <= 0)  return 0;
    if (fails == 1)  return 30;
    if (fails == 2)  return 60;
    if (fails == 3)  return 300;
    if (fails == 4)  return 1800;
    if (fails == 5)  return 3600;
    return 3600.0 * (fails - 4);      /* 6 次起每多一次加 1 小时 */
}

/* ---------------- 工具 ---------------- */
NSString *ALSHA256(NSString *input);
NSString *ALRandomHex(NSUInteger bytes);
UIColor  *ALColorFromHex(NSString *hex, UIColor *fallback);
NSString *ALHexFromColor(UIColor *color);
NSString *ALFormatDuration(double seconds);

#endif /* AL_COMMON_H */
