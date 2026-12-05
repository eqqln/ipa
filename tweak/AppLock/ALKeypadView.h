//
//  ALKeypadView.h
//  AppLock · 数字键盘
//

#import "ALCommon.h"

@interface ALKeypadView : UIView

@property (nonatomic, copy) void (^onDigit)(NSString *digit);
@property (nonatomic, copy) void (^onDelete)(void);
@property (nonatomic, copy) void (^onClear)(void);

@property (nonatomic, strong) UIColor *tint;
@property (nonatomic, assign) BOOL showClear;   /* 左下角显示「清空」 */

@end
