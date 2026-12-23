//
//  AccountViewController.h
//  会员账号页：注册 / 登录 / 当前套餐状态
//

#import <UIKit/UIKit.h>

@interface AccountViewController : UIViewController
@property (nonatomic, copy) void (^onClose)(void);
@end
