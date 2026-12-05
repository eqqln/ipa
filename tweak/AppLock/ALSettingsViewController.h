//
//  ALSettingsViewController.h
//  AppLock · 安全设置面板
//

#import "ALCommon.h"

@interface ALSettingsViewController : UIViewController

@property (nonatomic, copy) void (^onClose)(void);

@end
