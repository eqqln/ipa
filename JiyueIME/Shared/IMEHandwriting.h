#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// 本地离线手写识别：高频汉字字形模板 + 双向倒角距离匹配
@interface IMEHandwritingRecognizer : NSObject
+ (instancetype)shared;
/// 后台预建字形模板（键盘初始化时调用，写第一笔不卡）
- (void)warmUp;
- (BOOL)isReady;
+ (NSString *)readyNotificationName;
- (NSArray<NSString *> *)recognizeBitmap:(NSArray<NSNumber *> *)bitmap grid:(NSInteger)grid limit:(NSInteger)limit;
- (NSArray<NSNumber *> *)bitmapForStrokes:(NSArray<NSArray<NSValue *> *> *)strokes grid:(NSInteger)grid;
@end

/// 手写画布：支持多字分格书写
@interface IMEHandwritingView : UIView
@property (nonatomic, copy) void (^ _Nullable onStrokesChanged)(void);
- (void)clearAll;
- (void)deleteLastChar;
/// 撤销最后一笔（写错一笔只回退这一笔，不整字删掉）
- (void)deleteLastStroke;
- (NSArray<NSArray<NSArray<NSValue *> *> *> *)characterStrokes;
- (NSArray<NSString *> *)recognizeCandidatesWithLimit:(NSInteger)limit;
@end

NS_ASSUME_NONNULL_END
