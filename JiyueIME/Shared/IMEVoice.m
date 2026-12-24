#import "IMEVoice.h"
#import <AVFoundation/AVFoundation.h>
#import <Speech/Speech.h>

@interface IMEVoiceRecorder ()
@property (nonatomic, strong) AVAudioEngine *engine;
@property (nonatomic, strong) SFSpeechRecognizer *recognizer;
@property (nonatomic, strong) SFSpeechAudioBufferRecognitionRequest *request;
@property (nonatomic, strong) SFSpeechRecognitionTask *task;
@property (nonatomic, copy) NSString *lastText;
@property (nonatomic, assign) BOOL recording;
@property (nonatomic, assign) BOOL finishing;
@property (nonatomic, assign) BOOL onDeviceAttempt;
@property (nonatomic, assign) BOOL finishedNotified;
@property (nonatomic, assign) NSInteger attemptId;
@end

static NSString *imeVoiceErrorMessage(NSError *error) {
    if (!error) return nil;
    NSString *desc = error.localizedDescription ?: @"";
    if (error.code == 1101 || error.code == 1110 ||
        [desc rangeOfString:@"No speech detected" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return @"没听清声音，请靠近麦克风再说一次";
    }
    if ([desc rangeOfString:@"network" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [desc rangeOfString:@"internet" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return @"网络不可用，请检查网络后重试";
    }
    if ([desc rangeOfString:@"microphone" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        error.code == 561017449) {
        return @"麦克风启动失败，请在系统设置中允许麦克风权限";
    }
    if ([desc rangeOfString:@"Siri" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [desc rangeOfString:@"restricted" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return @"系统语音识别未开启，请到 设置 → Siri 与搜索 中开启听写";
    }
    return [@"语音识别失败：" stringByAppendingString:desc];
}

@implementation IMEVoiceRecorder

+ (instancetype)shared {
    static IMEVoiceRecorder *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[IMEVoiceRecorder alloc] init]; });
    return inst;
}

- (void)start {
    [self startWithOnDevice:NO];
}

- (void)startWithOnDevice:(BOOL)onDevice {
    @try {
        [self startSafeOnDevice:onDevice];
    } @catch (NSException *e) {
        NSLog(@"[JiyueIME] 语音启动异常：%@", e.reason);
        [self finishWithText:@"" message:@"语音输入启动失败，请重试"];
    }
}

- (void)startSafeOnDevice:(BOOL)onDevice {
    if (self.recording) return;
    self.finishing = NO;
    self.finishedNotified = NO;
    self.onDeviceAttempt = onDevice;
    self.lastText = @"";
    NSInteger attempt = ++self.attemptId;

    // 中文优先；识别器必须按会话现建，避免键盘扩展常驻后 recognizer 失效
    SFSpeechRecognizer *rec = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:@"zh-CN"]];
    if (!rec) {
        [self finishWithText:@"" message:@"中文语音识别不可用，请检查系统语音识别设置"];
        return;
    }
    BOOL supportsLocal = NO;
    if (@available(iOS 13.0, *)) supportsLocal = rec.supportsOnDeviceRecognition;
    if (onDevice) {
        if (!supportsLocal) {
            [self finishWithText:@"" message:@"本机离线识别不可用，请检查网络后重试"];
            return;
        }
    } else if (!rec.isAvailable) {
        [self finishWithText:@"" message:@"语音识别服务暂不可用，请检查网络连接后重试"];
        return;
    }
    self.recognizer = rec;

    SFSpeechRecognizerAuthorizationStatus st = [SFSpeechRecognizer authorizationStatus];
    if (st != SFSpeechRecognizerAuthorizationStatusAuthorized) {
        // 先确认已获得麦克风权限，避免只弹一个授权框就静默失败
        AVAudioSession *probe = [AVAudioSession sharedInstance];
        if ([probe respondsToSelector:@selector(requestRecordPermission:)]) {
            [probe requestRecordPermission:^(BOOL granted) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (!granted) {
                        [self finishWithText:@"" message:@"请先在系统设置中允许「极跃输入法」使用麦克风"];
                        return;
                    }
                    [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus newSt) {
                        dispatch_async(dispatch_get_main_queue(), ^{
                            if (newSt == SFSpeechRecognizerAuthorizationStatusAuthorized) {
                                [self startSafeOnDevice:onDevice];
                            } else {
                                [self finishWithText:@"" message:@"请在 设置 → 通用 → 键盘 → 极跃输入法 开启完全访问，并允许语音识别"];
                            }
                        });
                    }];
                });
            }];
        } else {
            [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus newSt) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (newSt == SFSpeechRecognizerAuthorizationStatusAuthorized) {
                        [self startSafeOnDevice:onDevice];
                    } else {
                        [self finishWithText:@"" message:@"请在 设置 → 通用 → 键盘 → 极跃输入法 开启完全访问，并允许语音识别"];
                    }
                });
            }];
        }
        return;
    }

    AVAudioSession *session = [AVAudioSession sharedInstance];
    NSError *catErr = nil;
    BOOL catOK = [session setCategory:AVAudioSessionCategoryPlayAndRecord
                                 mode:AVAudioSessionModeDefault
                              options:AVAudioSessionCategoryOptionDefaultToSpeaker | AVAudioSessionCategoryOptionAllowBluetooth
                                error:&catErr];
    if (!catOK) {
        [self finishWithText:@"" message:@"语音通道初始化失败，请重试"];
        return;
    }
    [session setActive:YES withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];

    AVAudioEngine *engine = [AVAudioEngine new];
    self.engine = engine;
    SFSpeechAudioBufferRecognitionRequest *req = [SFSpeechAudioBufferRecognitionRequest new];
    req.shouldReportPartialResults = YES;
    if ([req respondsToSelector:@selector(setTaskHint:)]) req.taskHint = SFSpeechRecognitionTaskHintDictation;
    if ([req respondsToSelector:@selector(setAddsPunctuation:)]) req.addsPunctuation = YES;
    if (onDevice && supportsLocal) {
        if (@available(iOS 13.0, *)) {
            req.requiresOnDeviceRecognition = YES;
        }
    }
    self.request = req;

    AVAudioInputNode *node = engine.inputNode;
    AVAudioFormat *fmt = [node outputFormatForBus:0];
    if (!fmt || fmt.channelCount == 0 || fmt.sampleRate <= 0) {
        fmt = [node inputFormatForBus:0];
    }
    if (!fmt || fmt.channelCount == 0 || fmt.sampleRate <= 0) {
        [self finishWithText:@"" message:@"未检测到可用麦克风，请检查麦克风权限后重试"];
        return;
    }
    __weak typeof(self) weak = self;
    [node installTapOnBus:0 bufferSize:1024 format:fmt block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        if (buffer && buffer.frameLength > 0) [req appendAudioPCMBuffer:buffer];
    }];

    NSError *err = nil;
    [engine prepare];
    if (![engine startAndReturnError:&err]) {
        NSString *detail = err.localizedDescription ?: @"";
        NSString *msg = [detail rangeOfString:@"microphone" options:NSCaseInsensitiveSearch].location != NSNotFound
                      ? @"麦克风启动失败，请允许麦克风权限"
                      : @"麦克风启动失败，请检查麦克风是否被其他应用占用后重试";
        [self finishWithText:@"" message:msg];
        return;
    }

    self.recording = YES;
    self.task = [rec recognitionTaskWithRequest:req resultHandler:^(SFSpeechRecognitionResult * _Nullable result, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            IMEVoiceRecorder *ss = weak;
            if (!ss || ss.attemptId != attempt) return;
            if (result) {
                NSString *txt = result.bestTranscription.formattedString ?: @"";
                if (txt.length) {
                    ss.lastText = txt;
                    if (ss.onPartial) ss.onPartial(txt);
                }
            }
            BOOL isFinal = (result && result.isFinal) || error != nil;
            if (!isFinal) return;
            // 在线识别失败（无语音/网络/重试）→ 自动切本机离线识别再试一次
            if (error && !ss.finishing && !ss.onDeviceAttempt) {
                NSString *desc = error.localizedDescription ?: @"";
                BOOL retry = (error.code == 1101 || error.code == 1110 || error.code == 203 ||
                              [desc rangeOfString:@"No speech" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                              [desc rangeOfString:@"network" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                              [desc rangeOfString:@"Retry" options:NSCaseInsensitiveSearch].location != NSNotFound);
                if (retry && supportsLocal && ss.lastText.length == 0) {
                    [ss cleanup];
                    [ss startWithOnDevice:YES];
                    return;
                }
            }
            NSString *msg = nil;
            if (error && ss.lastText.length == 0) msg = imeVoiceErrorMessage(error);
            [ss finishWithText:ss.lastText ?: @"" message:msg];
        });
    }];
}

- (void)stop {
    if (!self.recording || self.finishing) return;
    self.finishing = YES;
    // 只 endAudio，等系统把最后一段识别完；旧代码立刻 task finish 会把尾音直接掐掉
    [self.request endAudio];
    NSInteger attempt = self.attemptId;
    __weak typeof(self) weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        IMEVoiceRecorder *ss = weak;
        if (!ss || ss.attemptId != attempt || ss.finishedNotified) return;
        if (ss.recording) {
            NSString *msg = ss.lastText.length ? nil : @"没听清声音，请靠近麦克风再说一次";
            [ss finishWithText:ss.lastText ?: @"" message:msg];
        }
    });
}

- (void)cancel {
    self.attemptId++;
    [self.task cancel];
    [self cleanup];
    self.lastText = @"";
}

- (void)finishWithText:(NSString *)text message:(NSString *)message {
    if (self.finishedNotified) return;
    self.finishedNotified = YES;
    self.lastText = text ?: @"";
    [self cleanup];
    if (self.onFinish) self.onFinish(self.lastText ?: @"", message);
}

- (void)cleanup {
    self.recording = NO;
    self.finishing = NO;
    if (self.engine) {
        @try { [self.engine.inputNode removeTapOnBus:0]; } @catch (NSException *e) {}
        [self.engine stop];
        self.engine = nil;
    }
    self.request = nil;
    self.task = nil;
    [[AVAudioSession sharedInstance] setActive:NO
                                   withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                         error:nil];
}

@end
