//
//  ALLockViewController.h
//  AppLock · 全屏锁屏主界面
//

#import "ALCommon.h"

typedef NS_ENUM(NSInteger, ALLockMode) {
    ALLockModeUnlock = 0,   /* 解锁 */
    ALLockModeSetup,        /* 首次设置密码（输入 + 确认） */
    ALLockModeChange,       /* 修改密码（旧 + 新 + 确认） */
    ALLockModeVerifyOnly    /* 仅校验，成功后回调，不改任何状态 */
};

@interface ALLockViewController : UIViewController

@property (nonatomic, assign) ALLockMode mode;
@property (nonatomic, copy) void (^onSuccess)(void);
@property (nonatomic, copy) void (^onCancel)(void);

/* 进入设置面板（长按标题 3 秒触发，需先通过密码校验） */
@property (nonatomic, copy) void (^onRequestSettings)(void);

- (instancetype)initWithMode:(ALLockMode)mode;

@end
