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
@end

static NSString *imeVoiceErrorMessage(NSError *error) {
    if (!error) return nil;
    NSString *desc = error.localizedDescription ?: @"";
    if (error.code == 1101 || [desc rangeOfString:@"No speech detected" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return @"没听清声音，请靠近麦克风再说一次";
    }
    if ([desc rangeOfString:@"network" options:NSCaseInsensitiveSearch].location != NSNotFound ||
        [desc rangeOfString:@"internet" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return @"网络不可用，请检查网络后重试";
    }
    if ([desc rangeOfString:@"microphone" options:NSCaseInsensitiveSearch].location != NSNotFound) {
        return @"麦克风启动失败，请允许麦克风权限";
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
        [self cleanup];
        if (self.onFinish) self.onFinish(@"", @"语音输入启动失败，请重试");
    }
}

- (void)startSafeOnDevice:(BOOL)onDevice {
    if (self.recording) return;
    self.finishing = NO;
    self.onDeviceAttempt = onDevice;
    self.lastText = @"";

    SFSpeechRecognizer *rec = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:@"zh-CN"]];
    if (!rec || !rec.isAvailable) {
        if (self.onFinish) self.onFinish(@"", @"当前设备语音识别不可用，请检查网络或系统语音识别设置");
        return;
    }
    self.recognizer = rec;

    SFSpeechRecognizerAuthorizationStatus st = [SFSpeechRecognizer authorizationStatus];
    if (st != SFSpeechRecognizerAuthorizationStatusAuthorized) {
        [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus newSt) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (newSt == SFSpeechRecognizerAuthorizationStatusAuthorized) {
                    [self start];
                } else if (self.onFinish) {
                    self.onFinish(@"", @"请在系统设置中允许「极跃输入法」使用语音识别与麦克风");
                }
            });
        }];
        return;
    }

    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryRecord
                    mode:AVAudioSessionModeMeasurement
                 options:AVAudioSessionCategoryOptionDuckOthers
                   error:nil];
    [session setActive:YES withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];

    AVAudioEngine *engine = [AVAudioEngine new];
    self.engine = engine;
    SFSpeechAudioBufferRecognitionRequest *req = [SFSpeechAudioBufferRecognitionRequest new];
    req.shouldReportPartialResults = YES;
    if ([req respondsToSelector:@selector(setTaskHint:)]) req.taskHint = SFSpeechRecognitionTaskHintDictation;
    // 在线识别准确率更高；No speech detected 时自动切设备端离线重试一次
    if (onDevice && @available(iOS 16.0, *)) {
        if (rec.supportsOnDeviceRecognition) req.requiresOnDeviceRecognition = YES;
    }
    self.request = req;

    AVAudioInputNode *node = engine.inputNode;
    AVAudioFormat *fmt = [node outputFormatForBus:0];
    __weak typeof(self) weak = self;
    [node installTapOnBus:0 bufferSize:1024 format:fmt block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        [req appendAudioPCMBuffer:buffer];
    }];

    NSError *err = nil;
    [engine prepare];
    if (![engine startAndReturnError:&err]) {
        [self cleanup];
        if (self.onFinish) self.onFinish(@"", @"麦克风启动失败，请允许麦克风权限");
        return;
    }

    self.recording = YES;
    self.task = [rec recognitionTaskWithRequest:req resultHandler:^(SFSpeechRecognitionResult * _Nullable result, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (result) {
                NSString *txt = result.bestTranscription.formattedString ?: @"";
                weak.lastText = txt;
                if (weak.onPartial) weak.onPartial(txt);
            }
            if (error || result.isFinal) {
                if (error && !onDevice && !weak.finishing) {
                    NSString *desc = error.localizedDescription ?: @"";
                    BOOL retry = (error.code == 1101 ||
                                  [desc rangeOfString:@"No speech detected" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                                  [desc rangeOfString:@"network" options:NSCaseInsensitiveSearch].location != NSNotFound);
                    if (retry && @available(iOS 16.0, *) && rec.supportsOnDeviceRecognition) {
                        [weak cleanup];
                        [weak startWithOnDevice:YES];
                        return;
                    }
                }
                NSString *msg = (error && error.code != 203) ? imeVoiceErrorMessage(error) : nil;
                [weak cleanup];
                if (weak.onFinish) weak.onFinish(weak.lastText ?: @"", msg);
            }
        });
    }];
}

- (void)stop {
    if (!self.recording || self.finishing) return;
    self.finishing = YES;
    [self.request endAudio];
    [self.task finish];
    __weak typeof(self) weak = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (weak.recording) {
            [weak cleanup];
            if (weak.onFinish) weak.onFinish(weak.lastText ?: @"", nil);
        }
    });
}

- (void)cancel {
    [self.task cancel];
    [self cleanup];
    self.lastText = @"";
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
