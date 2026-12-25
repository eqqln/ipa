#import "IMEVoice.h"
#import <AVFoundation/AVFoundation.h>
#import <Speech/Speech.h>
#import <UIKit/UIKit.h>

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
@property (nonatomic, strong) AVAudioFile *audioFile;
@property (nonatomic, strong) NSURL *audioFileURL;
@property (nonatomic, strong, readwrite) NSData *lastAudioData;
@property (nonatomic, assign) BOOL localSupported;
@property (nonatomic, assign) BOOL triedOnline;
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

+ (BOOL)permissionsGranted {
    if ([SFSpeechRecognizer authorizationStatus] != SFSpeechRecognizerAuthorizationStatusAuthorized) return NO;
    if ([[AVAudioSession sharedInstance] recordPermission] != AVAudioSessionRecordPermissionGranted) return NO;
    return YES;
}

+ (void)requestPermissionsInHostApp {
    AVAudioSession *session = [AVAudioSession sharedInstance];
    void (^askSpeech)(void) = ^{
        [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus st) {
            NSLog(@"[JiyueIME] 语音识别授权：%ld", (long)st);
        }];
    };
    if ([session respondsToSelector:@selector(requestRecordPermission:)]) {
        [session requestRecordPermission:^(BOOL granted) {
            NSLog(@"[JiyueIME] 麦克风授权：%@", granted ? @"YES" : @"NO");
            dispatch_async(dispatch_get_main_queue(), ^{ askSpeech(); });
        }];
    } else {
        askSpeech();
    }
}

+ (instancetype)shared {
    static IMEVoiceRecorder *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[IMEVoiceRecorder alloc] init]; });
    return inst;
}

- (void)start {
    // 优先本机离线识别：不依赖 Apple 服务器（国内网络经常连不上），失败再切在线
    BOOL local = NO;
    if (@available(iOS 13.0, *)) {
        SFSpeechRecognizer *probe = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:@"zh-CN"]];
        local = probe.supportsOnDeviceRecognition;
    }
    self.triedOnline = NO;
    [self startWithOnDevice:local];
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
    self.lastAudioData = nil;
    NSInteger attempt = ++self.attemptId;

    // 中文优先；识别器必须按会话现建，避免键盘扩展常驻后 recognizer 失效
    SFSpeechRecognizer *rec = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:@"zh-CN"]];
    if (!rec) {
        [self finishWithText:@"" message:@"中文语音识别不可用，请检查系统语音识别设置"];
        return;
    }
    BOOL supportsLocal = NO;
    if (@available(iOS 13.0, *)) supportsLocal = rec.supportsOnDeviceRecognition;
    self.localSupported = supportsLocal;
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
    // 同时把音频落盘：扩展内识别失败时把这段录音交给宿主 App 识别
    NSString *cafPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"jiyue_voice_rec.caf"];
    [[NSFileManager defaultManager] removeItemAtPath:cafPath error:nil];
    self.audioFileURL = [NSURL fileURLWithPath:cafPath];
    NSError *afErr = nil;
    @try {
        NSDictionary *afSettings = fmt.settings;
        if (afSettings.count == 0) {
            afSettings = @{AVFormatIDKey: @(kAudioFormatLinearPCM),
                           AVSampleRateKey: @(fmt.sampleRate),
                           AVNumberOfChannelsKey: @(MAX((NSInteger)1, (NSInteger)fmt.channelCount)),
                           AVLinearPCMBitDepthKey: @16,
                           AVLinearPCMIsFloatKey: @NO,
                           AVLinearPCMIsBigEndianKey: @NO};
        }
        self.audioFile = [[AVAudioFile alloc] initForWriting:self.audioFileURL
                                                   settings:afSettings
                                               commonFormat:fmt.commonFormat
                                                  interleaved:fmt.isInterleaved
                                                        error:&afErr];
    } @catch (NSException *e) {
        self.audioFile = nil;
    }
    AVAudioFile *af = self.audioFile;
    __weak typeof(self) weak = self;
    [node installTapOnBus:0 bufferSize:1024 format:fmt block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        if (buffer && buffer.frameLength > 0) {
            [req appendAudioPCMBuffer:buffer];
            if (af) {
                NSError *we = nil;
                @try { [af writeFromBuffer:buffer error:&we]; } @catch (NSException *e) {}
            }
        }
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
            // 识别失败无缝换通道：本机离线失败 → 在线；在线失败 → 本机离线（各试一次）
            if (error && !ss.finishing && ss.lastText.length == 0) {
                NSString *desc = error.localizedDescription ?: @"";
                BOOL retry = (error.code == 1101 || error.code == 1110 || error.code == 203 ||
                              [desc rangeOfString:@"No speech" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                              [desc rangeOfString:@"network" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                              [desc rangeOfString:@"Retry" options:NSCaseInsensitiveSearch].location != NSNotFound ||
                              ss.onDeviceAttempt);
                if (retry) {
                    if (ss.onDeviceAttempt && !ss.triedOnline) {
                        SFSpeechRecognizer *probe = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:@"zh-CN"]];
                        if (probe.isAvailable) {
                            ss.triedOnline = YES;
                            [ss cleanup];
                            [ss startWithOnDevice:NO];
                            return;
                        }
                    } else if (!ss.onDeviceAttempt && ss.localSupported) {
                        [ss cleanup];
                        [ss startWithOnDevice:YES];
                        return;
                    }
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
    self.lastAudioData = nil;
    if (self.audioFileURL) {
        [[NSFileManager defaultManager] removeItemAtURL:self.audioFileURL error:nil];
        self.audioFileURL = nil;
    }
}

- (void)finishWithText:(NSString *)text message:(NSString *)message {
    if (self.finishedNotified) return;
    self.finishedNotified = YES;
    self.lastText = text ?: @"";
    [self cleanup];
    if (self.lastText.length == 0) [self captureAudioData];
    if (self.onFinish) self.onFinish(self.lastText ?: @"", message);
}

- (void)captureAudioData {
    if (!self.audioFileURL) return;
    NSData *d = [NSData dataWithContentsOfURL:self.audioFileURL];
    if (d.length > 2048) self.lastAudioData = d;
    self.audioFileURL = nil;
}

- (void)cleanup {
    self.recording = NO;
    self.finishing = NO;
    if (self.engine) {
        @try { [self.engine.inputNode removeTapOnBus:0]; } @catch (NSException *e) {}
        [self.engine stop];
        self.engine = nil;
    }
    self.audioFile = nil;
    self.request = nil;
    self.task = nil;
    [[AVAudioSession sharedInstance] setActive:NO
                                   withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation
                                         error:nil];
}

@end

#pragma mark - 语音交接（键盘扩展 ↔ 宿主 App）

static NSString *const kIMEVoiceAudioType = @"com.jiyue.voice.audio";
static NSString *const kIMEVoiceTokenType = @"com.jiyue.voice.token";
static NSString *const kIMEVoiceResultTextType = @"com.jiyue.voice.result.text";
static NSString *const kIMEVoiceResultTokenType = @"com.jiyue.voice.result.token";

static SFSpeechRecognizer *gVBRecognizer = nil;
static SFSpeechRecognitionTask *gVBRecTask = nil;

static void imeVBRecognizeFile(NSURL *fileURL, BOOL preferLocal, void (^done)(NSString *text, NSString *errMsg)) {
    SFSpeechRecognizer *rec = [[SFSpeechRecognizer alloc] initWithLocale:[NSLocale localeWithLocaleIdentifier:@"zh-CN"]];
    if (!rec) { done(nil, @"中文语音识别不可用"); return; }
    BOOL effLocal = NO;
    if (@available(iOS 13.0, *)) effLocal = preferLocal && rec.supportsOnDeviceRecognition;
    if (!effLocal && !rec.isAvailable) {
        done(nil, @"语音识别服务暂不可用，请检查网络后重试");
        return;
    }
    SFSpeechURLRecognitionRequest *req = [[SFSpeechURLRecognitionRequest alloc] initWithURL:fileURL];
    req.shouldReportPartialResults = YES;
    if ([req respondsToSelector:@selector(setTaskHint:)]) req.taskHint = SFSpeechRecognitionTaskHintDictation;
    if ([req respondsToSelector:@selector(setAddsPunctuation:)]) req.addsPunctuation = YES;
    if (@available(iOS 13.0, *)) req.requiresOnDeviceRecognition = effLocal;
    gVBRecognizer = rec;
    __block BOOL doneOnce = NO;
    __block NSString *latest = @"";
    gVBRecTask = [rec recognitionTaskWithRequest:req resultHandler:^(SFSpeechRecognitionResult * _Nullable result, NSError * _Nullable error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (doneOnce) return;
            if (result) {
                NSString *t = result.bestTranscription.formattedString ?: @"";
                if (t.length) latest = t;
            }
            BOOL finalNow = (result.isFinal) || (error != nil);
            if (!finalNow) return;
            if (latest.length) { doneOnce = YES; done(latest, nil); return; }
            if (error && effLocal) {
                // 本机离线失败（缺离线包/无语音）→ 在线再试一次
                doneOnce = YES;
                imeVBRecognizeFile(fileURL, NO, done);
                return;
            }
            doneOnce = YES;
            done(nil, error ? (error.localizedDescription ?: @"语音识别失败") : @"没听清声音");
        });
    }];
}

@implementation IMEVoiceBridge

+ (NSString *)beginHandoffWithAudio:(NSData *)audio {
    if (audio.length == 0) return @"";
    NSString *token = [[NSUUID UUID] UUIDString];
    UIPasteboard *pb = [UIPasteboard generalPasteboard];
    [pb setData:audio forPasteboardType:kIMEVoiceAudioType];
    [pb setData:[token dataUsingEncoding:NSUTF8StringEncoding] forPasteboardType:kIMEVoiceTokenType];
    return token;
}

+ (NSString *)takeResultForToken:(NSString *)token {
    if (token.length == 0) return @"";
    UIPasteboard *pb = [UIPasteboard generalPasteboard];
    NSData *td = [pb dataForPasteboardType:kIMEVoiceResultTokenType];
    NSString *rt = td.length ? [[NSString alloc] initWithData:td encoding:NSUTF8StringEncoding] : @"";
    if (![rt isEqualToString:token]) return @"";
    NSData *txt = [pb dataForPasteboardType:kIMEVoiceResultTextType];
    if (txt.length == 0) return @"";
    return [[NSString alloc] initWithData:txt encoding:NSUTF8StringEncoding] ?: @"";
}

+ (void)handleURL:(NSURL *)url completion:(void (^)(NSString * _Nullable, NSString * _Nullable))completion {
    if (!completion) return;
    void (^work)(void) = ^{
        UIPasteboard *pb = [UIPasteboard generalPasteboard];
        NSData *audioData = [pb dataForPasteboardType:kIMEVoiceAudioType];
        NSData *tokData = [pb dataForPasteboardType:kIMEVoiceTokenType];
        NSString *token = tokData.length ? [[NSString alloc] initWithData:tokData encoding:NSUTF8StringEncoding] : @"";
        if (token.length == 0 && url.query.length) {
            for (NSString *kv in [url.query componentsSeparatedByString:@"&"]) {
                if ([kv hasPrefix:@"token="]) { token = [kv substringFromIndex:6]; break; }
            }
        }
        if (audioData.length == 0) {
            completion(nil, @"没有收到录音，请回到键盘重新录一次");
            return;
        }
        NSURL *tmp = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"jiyue_voice_in.caf"]];
        NSError *we = nil;
        if (![audioData writeToURL:tmp options:NSDataWritingAtomic error:&we]) {
            completion(nil, @"录音写入失败，请重试");
            return;
        }
        void (^run)(void) = ^{
            if (gVBRecTask) { [gVBRecTask cancel]; gVBRecTask = nil; }
            imeVBRecognizeFile(tmp, YES, ^(NSString *text, NSString *err) {
                if (text.length) {
                    UIPasteboard *p2 = [UIPasteboard generalPasteboard];
                    [p2 setData:[text dataUsingEncoding:NSUTF8StringEncoding] forPasteboardType:kIMEVoiceResultTextType];
                    [p2 setData:[(token ?: @"") dataUsingEncoding:NSUTF8StringEncoding] forPasteboardType:kIMEVoiceResultTokenType];
                    completion(text, nil);
                } else {
                    completion(nil, err ?: @"没听清声音");
                }
            });
        };
        SFSpeechRecognizerAuthorizationStatus st = [SFSpeechRecognizer authorizationStatus];
        if (st == SFSpeechRecognizerAuthorizationStatusAuthorized) { run(); return; }
        [SFSpeechRecognizer requestAuthorization:^(SFSpeechRecognizerAuthorizationStatus ns) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (ns == SFSpeechRecognizerAuthorizationStatusAuthorized) run();
                else completion(nil, @"请先在极跃输入法 App 里允许语音识别");
            });
        }];
    };
    if ([NSThread isMainThread]) work(); else dispatch_async(dispatch_get_main_queue(), work);
}

@end
