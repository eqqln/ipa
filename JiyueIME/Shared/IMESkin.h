#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

@interface IMESkin : NSObject
+ (instancetype)shared;
+ (NSArray<NSDictionary *> *)allSkins;
@property (nonatomic, assign, readonly) NSInteger index;
@property (nonatomic, copy, readonly) NSString *name;
@property (nonatomic, strong, readonly) UIColor *keyboardBg;
@property (nonatomic, strong, readonly) UIColor *keyBg;
@property (nonatomic, strong, readonly) UIColor *specialKeyBg;
@property (nonatomic, strong, readonly) UIColor *barBg;
@property (nonatomic, strong, readonly) UIColor *accent;
@property (nonatomic, strong, readonly) UIColor *textColor;
@property (nonatomic, strong, readonly) UIColor *separator;
- (void)setIndex:(NSInteger)idx;
- (void)nextSkin;
@end

NS_ASSUME_NONNULL_END
