#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface IMEVoiceRecorder : NSObject
@property (nonatomic, assign, readonly) BOOL recording;
/// 本次录音的音频数据（未识别出文字时交给宿主 App 兜底识别）
@property (nonatomic, strong, readonly, nullable) NSData *lastAudioData;
@property (nonatomic, copy) void (^ _Nullable onPartial)(NSString *text);
@property (nonatomic, copy) void (^ _Nullable onFinish)(NSString *text, NSString * _Nullable errorMsg);
+ (instancetype)shared;
- (void)start;
- (void)stop;
- (void)cancel;
@end

/// 键盘扩展 ↔ 宿主 App 语音交接：扩展内 SFSpeech 常拿不到授权/服务不可用，
/// 把录音经剪贴板交给 App，在 App 里用 SFSpeechRecognizer 识别后把文字写回剪贴板，
/// 键盘回来读结果，用户点「上屏」插入。
@interface IMEVoiceBridge : NSObject
+ (NSString *)beginHandoffWithAudio:(NSData *)audio;
+ (NSString *)takeResultForToken:(NSString *)token;
+ (void)handleURL:(NSURL *)url completion:(void (^)(NSString * _Nullable text, NSString * _Nullable errMsg))completion;
@end

NS_ASSUME_NONNULL_END
