//
//  VerifyPlugin.m
//  iOS 网络验证 / 卡密激活 / 远程公告 插件（注入 dylib）
//
//  编译：Theos（见 Makefile）。编译出的 dylib 交给 ipa-injector/inject.py 注入。
//  配置：插件从 App Bundle 内的 IPAVerifyConfig.plist 读取 AppKey/AppSecret/ServerURL，
//        这些值由 inject.py 在生成 IPA 时自动写入，无需硬编码。
//
//  流程：dylib 加载 -> 读取本地缓存激活码 -> 请求 /api/verify -> 成功放行 + 展示公告 + 启动心跳
//        失败 -> 弹窗提示并重新输入激活码 -> 连续失败 3 次退出 App
//

#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonHMAC.h>
#import <sys/sysctl.h>
#import <stdlib.h>
#import <string.h>

static NSString *const kCardKey   = @"__ipa_verify_card_v1";
static NSString *const kUdidKey   = @"__ipa_verify_udid_v1";
static NSString *const kAnnKey    = @"__ipa_verify_ann_seen_v1";
static NSString *const kConfigRes = @"IPAVerifyConfig";
static NSString *const kUiTextKey = @"__ipa_verify_ui_v1"; // 缓存服务端下发的弹窗文案

// 与壳 App Config.h 中的密钥/算法完全一致：把加密代码串还原成明文
static NSString * const kCfgSecret = @"SK-verify-2026!x9#Kq";
static NSString * vpDecrypt(NSString *cipher) {
    if (!cipher) return @"";
    NSData *d = [[NSData alloc] initWithBase64EncodedString:cipher options:0];
    if (!d) return @"";
    NSMutableData *out = [NSMutableData dataWithLength:d.length];
    const unsigned char *src = (const unsigned char *)d.bytes;
    unsigned char *dst = (unsigned char *)out.mutableBytes;
    const char *k = [kCfgSecret UTF8String];
    size_t kl = strlen(k);
    for (NSUInteger i = 0; i < d.length; i++) dst[i] = src[i] ^ (unsigned char)k[i % kl];
    return [[NSString alloc] initWithData:out encoding:NSUTF8StringEncoding] ?: @"";
}

@interface VerifyPlugin : NSObject
@property (nonatomic, strong) NSTimer *heartbeatTimer;
@property (nonatomic, assign) int failCount;
+ (instancetype)shared;
@end

@implementation VerifyPlugin

+ (instancetype)shared {
    static VerifyPlugin *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[VerifyPlugin alloc] init]; });
    return inst;
}

// dylib 被加载时自动触发
+ (void)load {
    @try {
        VerifyPlugin *vp = [VerifyPlugin shared];
        // 先拉取后台自定义文案（异步），稍后再启动验证，让文案有机会生效
        [vp fetchUiTexts];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            @try { [vp start]; } @catch (NSException *e) { NSLog(@"[Verify] start 异常: %@", e); }
        });
    } @catch (NSException *e) {
        NSLog(@"[Verify] load 异常: %@", e);
    }
}

#pragma mark - 基础工具

- (NSDictionary *)config {
    NSString *path = [[NSBundle mainBundle] pathForResource:kConfigRes ofType:@"plist"];
    if (!path) return nil;
    NSDictionary *raw = [NSDictionary dictionaryWithContentsOfFile:path];
    if (!raw) return nil;
    NSMutableDictionary *cfg = [raw mutableCopy];
    // 优先解密整串加密链接 LinkCode：格式为 e:<base64(server|appKey|secret|version)>
    NSString *link = raw[@"LinkCode"];
    if ([link isKindOfClass:[NSString class]] && [link hasPrefix:@"e:"]) {
        NSString *plain = vpDecrypt([link substringFromIndex:2]);
        NSArray *parts = [plain componentsSeparatedByString:@"|"];
        if (parts.count >= 3) {
            cfg[@"ServerURL"] = parts[0];
            cfg[@"AppKey"]    = parts[1];
            cfg[@"AppSecret"] = parts[2];
        }
    }
    // 逐个字段解密（e: 前缀），兼容旧明文配置
    for (NSString *k in @[@"ServerURL", @"AppKey", @"AppSecret"]) {
        id v = cfg[k];
        if ([v isKindOfClass:[NSString class]] && [(NSString *)v hasPrefix:@"e:"]) {
            cfg[k] = vpDecrypt([(NSString *)v substringFromIndex:2]);
        }
    }
    return cfg;
}

// 读取服务端下发的自定义文案；没下发则用默认值
- (NSString *)uiText:(NSString *)key default:(NSString *)def {
    NSDictionary *ui = [[NSUserDefaults standardUserDefaults] dictionaryForKey:kUiTextKey];
    NSString *v = ui[key];
    return (v && v.length) ? v : def;
}

// 启动时从 announcement 接口拉取文案并缓存（该接口现在也返回 ui 字段）
- (void)fetchUiTexts {
    NSDictionary *cfg = [self config];
    NSString *srv = cfg[@"ServerURL"];
    NSString *appKey = cfg[@"AppKey"];
    if (!srv.length || !appKey.length) return;
    NSString *urlStr = [NSString stringWithFormat:@"%@/api/announcement?app_key=%@",
                        srv, [appKey stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]
                                                      cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                  timeoutInterval:10];
    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        if (error || !data) return;
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSDictionary *ui = json[@"data"][@"ui"];
        if ([ui isKindOfClass:[NSDictionary class]] && ui.count) {
            [[NSUserDefaults standardUserDefaults] setObject:ui forKey:kUiTextKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [weakSelf logUiApplied];
        }
    }];
    [task resume];
}

- (void)logUiApplied { /* 文案已更新，下次弹窗生效 */ }

- (NSString *)udid {
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *u = [ud stringForKey:kUdidKey];
    if (!u || u.length == 0) {
        u = [NSUUID UUID].UUIDString;
        [ud setObject:u forKey:kUdidKey];
        [ud synchronize];
    }
    return u;
}

- (NSString *)hmacSha256:(NSString *)data key:(NSString *)key {
    const char *cKey = [key UTF8String];
    const char *cData = [data UTF8String];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CCHmac(kCCHmacAlgSHA256, cKey, strlen(cKey), cData, strlen(cData), digest);
    NSMutableString *out = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) {
        [out appendFormat:@"%02x", digest[i]];
    }
    return out;
}

- (UIViewController *)topViewController {
    /* 同时兼容「UIScene 生命周期」和「老式 AppDelegate 窗口」两种宿主：
       只要拿到任意一个在屏幕上的 window，就沿 presentedViewController 取最顶层 */
    UIWindow *win = nil;

    /* 1) 场景式宿主：优先前台活跃场景的 keyWindow */
    if (@available(iOS 13.0, *)) {
        for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]] &&
                scene.activationState == UISceneActivationStateForegroundActive) {
                UIWindow *kw = ((UIWindowScene *)scene).keyWindow;
                if (kw) { win = kw; break; }
            }
        }
    }
    /* 2) 老式宿主：遍历所有 window，取 keyWindow / 可见 window */
    if (!win) {
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (w.isKeyWindow && !w.hidden && w.rootViewController) { win = w; break; }
        }
    }
    if (!win) {
        for (UIWindow *w in [UIApplication sharedApplication].windows) {
            if (!w.hidden && w.rootViewController) { win = w; break; }
        }
    }
    if (!win) {
        @try { win = [UIApplication sharedApplication].keyWindow; } @catch (NSException *e) { win = nil; }
    }
    if (!win) return nil;

    UIViewController *vc = win.rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) {
        vc = vc.presentedViewController;
    }
    return vc;
}

- (void)showAlertTitle:(NSString *)title
               message:(NSString *)message
           inputCard:(BOOL)input
           handler:(void (^)(NSString * _Nullable card))handler {
    static NSInteger sAlertRetry = 0;
    UIViewController *host = [self topViewController];
    if (!host || host.view.window == nil) {
        if (sAlertRetry >= 15) return;   /* 最多等 15 秒，绝不无限递归把 App 拖死 */
        sAlertRetry++;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 1.0 * NSEC_PER_SEC),
                       dispatch_get_main_queue(), ^{
            [self showAlertTitle:title message:message inputCard:input handler:handler];
        });
        return;
    }
    sAlertRetry = 0;

    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title
                                                                message:message
                                                         preferredStyle:UIAlertControllerStyleAlert];
    if (input) {
        [ac addTextFieldWithConfigurationHandler:^(UITextField *tf) {
            tf.placeholder = [self uiText:@"act_placeholder" default:@"请输入激活码"];
            tf.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;
            tf.clearButtonMode = UITextFieldViewModeWhileEditing;
        }];
        UIAlertAction *ok = [UIAlertAction actionWithTitle:[self uiText:@"act_button" default:@"激活"]
                                                     style:UIAlertActionStyleDefault
                                                   handler:^(UIAlertAction *a) {
            NSString *card = ac.textFields.firstObject.text;
            handler(card);
        }];
        [ac addAction:ok];
    } else {
        [ac addAction:[UIAlertAction actionWithTitle:@"知道了"
                                               style:UIAlertActionStyleDefault
                                             handler:^(UIAlertAction *a) { handler(nil); }]];
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        /* 宿主 VC 可能已被销毁，present 失败只记日志，绝不让异常带走宿主 App */
        if (host.isBeingDismissed || host.view.window == nil) return;
        @try {
            [host presentViewController:ac animated:YES completion:nil];
        } @catch (NSException *e) {
            NSLog(@"[Verify] 弹窗异常: %@", e);
        }
    });
}

#pragma mark - 启动 / 验证

- (void)start {
    NSDictionary *cfg = [self config];
    if (!cfg || !cfg[@"AppKey"] || !cfg[@"ServerURL"]) {
        [self showAlertTitle:[self uiText:@"act_missing_title" default:@"验证配置缺失"]
                     message:[self uiText:@"act_missing_msg" default:@"插件内置配置未找到，请重新安装正版插件。"]
                     inputCard:NO handler:^(NSString *c) { exit(0); }];
        return;
    }
    NSString *cached = [[NSUserDefaults standardUserDefaults] stringForKey:kCardKey];
    if (cached && cached.length > 0) {
        [self verifyCard:cached];
    } else {
        [self askForCard:[self uiText:@"act_welcome" default:@"欢迎使用，请输入激活码以继续"]];
    }
}

- (void)askForCard:(NSString *)message {
    __weak typeof(self) weakSelf = self;
    [self showAlertTitle:[self uiText:@"act_title" default:@"软件激活"] message:message inputCard:YES handler:^(NSString *card) {
        NSString *clean = [[card stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
        if (clean.length < 8) {
            [weakSelf askForCard:[weakSelf uiText:@"act_invalid" default:@"激活码格式不正确，请重新输入"]];
            return;
        }
        [[NSUserDefaults standardUserDefaults] setObject:clean forKey:kCardKey];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [weakSelf verifyCard:clean];
    }];
}

- (void)verifyCard:(NSString *)card {
    NSDictionary *cfg = [self config];
    NSString *appKey  = cfg[@"AppKey"];
    NSString *secret  = cfg[@"AppSecret"] ?: @"";
    NSString *server  = [cfg[@"ServerURL"] stringByAppendingString:@"/api/verify"];
    NSString *udid    = [self udid];
    long ts = (long)[[NSDate date] timeIntervalSince1970];
    NSString *nonce = [NSUUID UUID].UUIDString;
    NSString *raw = [NSString stringWithFormat:@"%@|%@|%@|%ld|%@", appKey, card, udid, ts, nonce];
    NSString *sign = [self hmacSha256:raw key:secret];

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:server]
                                                      cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                  timeoutInterval:15];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:appKey forHTTPHeaderField:@"X-App-Key"];
    [req setValue:@(ts).stringValue forHTTPHeaderField:@"X-Timestamp"];
    [req setValue:nonce forHTTPHeaderField:@"X-Nonce"];
    [req setValue:sign forHTTPHeaderField:@"X-Sign"];

    NSDictionary *body = @{ @"card": card, @"udid": udid,
                            @"bundle_id": [[NSBundle mainBundle] bundleIdentifier] ?: @"",
                            @"model": [self deviceModel] };
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];

    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
        completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        if (error || !data) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showAlertTitle:[weakSelf uiText:@"act_net_title" default:@"网络错误"]
                                 message:[weakSelf uiText:@"act_net_msg" default:@"无法连接验证服务器，请检查网络后重试。"]
                                 inputCard:NO handler:^(NSString *c) { [weakSelf verifyCard:card]; }];
            });
            return;
        }
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        NSInteger code = [json[@"code"] integerValue];
        NSDictionary *info = json[@"data"];
        // 顺手缓存响应里下发的文案（verify 响应也带 ui），下次弹窗即用新文案
        NSDictionary *ui = info[@"ui"];
        if ([ui isKindOfClass:[NSDictionary class]] && ui.count) {
            [[NSUserDefaults standardUserDefaults] setObject:ui forKey:kUiTextKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }
        if (code == 0 && [info[@"valid"] boolValue]) {
            dispatch_async(dispatch_get_main_queue(), ^{
                weakSelf.failCount = 0;
                [weakSelf startHeartbeat];
                [weakSelf showAnnouncement:info[@"announcement"]];
            });
        } else {
            NSString *msg = json[@"msg"] ?: [weakSelf uiText:@"act_fail_title" default:@"验证失败"];
            dispatch_async(dispatch_get_main_queue(), ^{
                weakSelf.failCount++;
                [[NSUserDefaults standardUserDefaults] removeObjectForKey:kCardKey];
                [[NSUserDefaults standardUserDefaults] synchronize];
                if (weakSelf.failCount >= 3) {
                    [weakSelf showAlertTitle:[weakSelf uiText:@"act_fail_title" default:@"验证失败"]
                                     message:[weakSelf uiText:@"act_exit_msg" default:@"连续验证失败，软件即将退出。"]
                                   inputCard:NO handler:^(NSString *c) { exit(0); }];
                } else {
                    NSString *suffix = [weakSelf uiText:@"act_retry_suffix" default:@"，请重新输入激活码"];
                    [weakSelf askForCard:[NSString stringWithFormat:@"%@%@", msg, suffix]];
                }
            });
        }
    }];
    [task resume];
}

- (NSString *)deviceModel {
    size_t size = 0;
    sysctlbyname("hw.model", NULL, &size, NULL, 0);
    char *model = malloc(size);
    sysctlbyname("hw.model", model, &size, NULL, 0);
    NSString *s = [NSString stringWithUTF8String:model] ?: @"unknown";
    free(model);
    return s;
}

#pragma mark - 心跳 & 公告

- (void)startHeartbeat {
    if (self.heartbeatTimer) return;
    self.heartbeatTimer = [NSTimer scheduledTimerWithTimeInterval:60
                                                          repeats:YES
                                                            block:^(NSTimer *t) {
        [self heartbeat];
    }];
}

- (void)stopHeartbeat {
    if (self.heartbeatTimer) {
        [self.heartbeatTimer invalidate];
        self.heartbeatTimer = nil;
    }
}

- (void)heartbeat {
    NSDictionary *cfg = [self config];
    NSString *card = [[NSUserDefaults standardUserDefaults] stringForKey:kCardKey] ?: @"";
    NSString *udid = [self udid];
    long ts = (long)[[NSDate date] timeIntervalSince1970];
    NSString *nonce = [NSUUID UUID].UUIDString;
    NSString *raw = [NSString stringWithFormat:@"%@|%@|%@|%ld|%@", cfg[@"AppKey"], card, udid, ts, nonce];
    NSString *sign = [self hmacSha256:raw key:cfg[@"AppSecret"] ?: @""];

    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:
        [NSURL URLWithString:[cfg[@"ServerURL"] stringByAppendingString:@"/api/heartbeat"]]];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:cfg[@"AppKey"] forHTTPHeaderField:@"X-App-Key"];
    [req setValue:@(ts).stringValue forHTTPHeaderField:@"X-Timestamp"];
    [req setValue:nonce forHTTPHeaderField:@"X-Nonce"];
    [req setValue:sign forHTTPHeaderField:@"X-Sign"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:@{@"card": card, @"udid": udid} options:0 error:nil];
    __weak typeof(self) weakSelf = self;
    NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
        if (e || !d) return;   /* 网络异常不管，等下一次心跳，避免误锁 */
        NSDictionary *j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if (![j isKindOfClass:[NSDictionary class]]) return;
        NSInteger code = [j[@"code"] integerValue];
        if (code == 0) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [weakSelf showAnnouncement:j[@"data"][@"announcement"]];
            });
            return;
        }
        /* 服务端明确拒绝：1006 已过期 / 1005 已冻结 / 1004 不存在 / 1007 设备超限 / 1008 应用不匹配
           → 立即锁定：停心跳 + 清缓存卡号 + 弹窗要求重新输入激活码（临时卡过期不再继续可用） */
        NSString *msg = [j[@"msg"] isKindOfClass:[NSString class]] ? j[@"msg"] : @"激活码已失效";
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf stopHeartbeat];
            [[NSUserDefaults standardUserDefaults] removeObjectForKey:kCardKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
            [weakSelf showAlertTitle:[weakSelf uiText:@"act_fail_title" default:@"验证失败"]
                             message:[NSString stringWithFormat:@"%@，请重新输入激活码", msg]
                           inputCard:YES
                             handler:^(NSString *card) {
                NSString *clean = [[(card ?: @"") stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
                if (clean.length < 8) {
                    [weakSelf askForCard:[weakSelf uiText:@"act_invalid" default:@"激活码格式不正确，请重新输入"]];
                    return;
                }
                [[NSUserDefaults standardUserDefaults] setObject:clean forKey:kCardKey];
                [[NSUserDefaults standardUserDefaults] synchronize];
                [weakSelf verifyCard:clean];
            }];
        });
    }];
    [task resume];
}

- (void)showAnnouncement:(NSDictionary *)ann {
    if (!ann || ![ann isKindOfClass:[NSDictionary class]]) return;
    id updated = ann[@"updated_at"];
    NSString *seen = [[NSUserDefaults standardUserDefaults] stringForKey:kAnnKey];
    NSString *cur = [NSString stringWithFormat:@"%@", updated ?: @"0"];
    if (seen && [seen isEqualToString:cur]) return; // 同一条公告只弹一次
    [[NSUserDefaults standardUserDefaults] setObject:cur forKey:kAnnKey];
    [[NSUserDefaults standardUserDefaults] synchronize];

    [self showAlertTitle:ann[@"title"] ?: @"公告"
                 message:ann[@"content"] ?: @""
               inputCard:NO handler:^(NSString *c) {}];
}

@end
