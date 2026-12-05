//
//  ALPasscodeView.h
//  AppLock · 密码圆点指示器
//

#import "ALCommon.h"

@interface ALPasscodeView : UIView

@property (nonatomic, assign) NSInteger length;      /* 4 或 6 */
@property (nonatomic, assign) NSInteger filled;      /* 已输入位数 */
@property (nonatomic, strong) UIColor *tint;         /* 填充色 */

- (void)rebuildWithLength:(NSInteger)length;
- (void)setFilledCount:(NSInteger)count animated:(BOOL)animated;
- (void)shake;
- (void)flashError;                                  /* 变红后回落 */

@end
