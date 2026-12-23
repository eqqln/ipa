#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface IMEVoiceRecorder : NSObject
@property (nonatomic, assign, readonly) BOOL recording;
@property (nonatomic, copy) void (^ _Nullable onPartial)(NSString *text);
@property (nonatomic, copy) void (^ _Nullable onFinish)(NSString *text, NSString * _Nullable errorMsg);
+ (instancetype)shared;
- (void)start;
- (void)stop;
- (void)cancel;
@end

NS_ASSUME_NONNULL_END
