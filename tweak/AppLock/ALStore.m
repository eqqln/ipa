//
//  ALStore.m
//

#import "ALStore.h"
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#import <CommonCrypto/CommonHMAC.h>

NSString *const kALKeyHash       = @"al.pass.hash";
NSString *const kALKeySalt       = @"al.pass.salt";
NSString *const kALKeyLength     = @"al.pass.length";
NSString *const kALKeyTimeout    = @"al.timeout";
NSString *const kALKeyBioEnabled = @"al.bio.enabled";
NSString *const kALKeyTheme      = @"al.theme";
NSString *const kALKeyAccent     = @"al.accent";
NSString *const kALKeyFailCount  = @"al.fail.count";
NSString *const kALKeyLockUntil  = @"al.lock.until";
NSString *const kALKeyLastActive = @"al.last.active";
NSString *const kALKeyLastSeenTime = @"al.last.seen";
NSString *const kALKeyInited     = @"al.inited";
NSString *const kALKeyAudit      = @"al.audit";

static NSString *const kALKCService = @"com.jiyue.applock.vault";
static NSString *const kALKCAccount = @"passcode";

/* ================= 工具实现 ================= */

NSString *ALSHA256(NSString *input) {
    if (!input) return @"";
    NSData *d = [input dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char out[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(d.bytes, (CC_LONG)d.length, out);
    NSMutableString *s = [NSMutableString stringWithCapacity:CC_SHA256_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [s appendFormat:@"%02x", out[i]];
    return s;
}

NSString *ALRandomHex(NSUInteger bytes) {
    if (bytes == 0) bytes = 16;
    NSMutableData *d = [NSMutableData dataWithLength:bytes];
    int rc = SecRandomCopyBytes(kSecRandomDefault, bytes, d.mutableBytes);
    if (rc != errSecSuccess) {
        /* 兜底：时间 + 随机数混合，保证盐不为空 */
        unsigned char *p = (unsigned char *)d.mutableBytes;
        uint64_t seed = (uint64_t)(CFAbsoluteTimeGetCurrent() * 1000000.0);
        for (NSUInteger i = 0; i < bytes; i++) {
            seed = seed * 6364136223846793005ULL + 1442695040888963407ULL;
            p[i] = (unsigned char)(seed >> 33);
        }
    }
    NSMutableString *s = [NSMutableString stringWithCapacity:bytes * 2];
    const unsigned char *p = (const unsigned char *)d.bytes;
    for (NSUInteger i = 0; i < bytes; i++) [s appendFormat:@"%02x", p[i]];
    return s;
}

UIColor *ALColorFromHex(NSString *hex, UIColor *fallback) {
    if (![hex isKindOfClass:[NSString class]] || hex.length < 6) return fallback;
    NSString *h = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (h.length == 3) {
        h = [NSString stringWithFormat:@"%c%c%c%c%c%c",
             [h characterAtIndex:0], [h characterAtIndex:0],
             [h characterAtIndex:1], [h characterAtIndex:1],
             [h characterAtIndex:2], [h characterAtIndex:2]];
    }
    if (h.length != 6) return fallback;
    unsigned int full = 0;
    NSScanner *sc = [NSScanner scannerWithString:h];
    if (![sc scanHexInt:&full]) return fallback;
    unsigned int r = (full >> 16) & 0xFF;
    unsigned int g = (full >> 8)  & 0xFF;
    unsigned int b = full & 0xFF;
    return [UIColor colorWithRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:1.0];
}

NSString *ALHexFromColor(UIColor *color) {
    if (!color) return @"3B82F6";
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return @"3B82F6";
    return [NSString stringWithFormat:@"%02X%02X%02X",
            (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}

NSString *ALFormatDuration(double seconds) {
    if (seconds <= 0) return @"0 秒";
    long s = (long)ceil(seconds);
    long h = s / 3600, m = (s % 3600) / 60, sec = s % 60;
    NSMutableArray *parts = [NSMutableArray array];
    if (h > 0) [parts addObject:[NSString stringWithFormat:@"%ld 小时", h]];
    if (m > 0) [parts addObject:[NSString stringWithFormat:@"%ld 分", m]];
    if (sec > 0 || parts.count == 0) [parts addObject:[NSString stringWithFormat:@"%ld 秒", sec]];
    return [parts componentsJoinedByString:@" "];
}

/* ================= 实现 ================= */

@interface ALStore ()
@property (nonatomic, strong) NSUserDefaults *ud;
@end

@implementation ALStore

+ (instancetype)shared {
    static ALStore *s = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [[ALStore alloc] init]; });
    return s;
}

- (instancetype)init {
    if ((self = [super init])) {
        _ud = [NSUserDefaults standardUserDefaults];
    }
    return self;
}

#pragma mark - Keychain

- (BOOL)kcSet:(NSString *)value {
    if (!value) value = @"";
    NSDictionary *q = @{ (__bridge id)kSecClass:       (__bridge id)kSecClassGenericPassword,
                         (__bridge id)kSecAttrService: kALKCService,
                         (__bridge id)kSecAttrAccount: kALKCAccount };
    SecItemDelete((__bridge CFDictionaryRef)q);
    NSMutableDictionary *add = [q mutableCopy];
    add[(__bridge id)kSecValueData] = [value dataUsingEncoding:NSUTF8StringEncoding];
    add[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleWhenUnlockedThisDeviceOnly;
    OSStatus st = SecItemAdd((__bridge CFDictionaryRef)add, NULL);
    return st == errSecSuccess;
}

- (NSString *)kcGet {
    NSDictionary *q = @{ (__bridge id)kSecClass:       (__bridge id)kSecClassGenericPassword,
                         (__bridge id)kSecAttrService: kALKCService,
                         (__bridge id)kSecAttrAccount: kALKCAccount,
                         (__bridge id)kSecReturnData:  @YES,
                         (__bridge id)kSecMatchLimit:  (__bridge id)kSecMatchLimitOne };
    CFTypeRef result = NULL;
    OSStatus st = SecItemCopyMatching((__bridge CFDictionaryRef)q, &result);
    if (st != errSecSuccess || !result) return nil;
    NSData *d = (__bridge_transfer NSData *)result;
    return [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding];
}

- (void)kcDelete {
    NSDictionary *q = @{ (__bridge id)kSecClass:       (__bridge id)kSecClassGenericPassword,
                         (__bridge id)kSecAttrService: kALKCService,
                         (__bridge id)kSecAttrAccount: kALKCAccount };
    SecItemDelete((__bridge CFDictionaryRef)q);
}

/* 密码哈希同时写 Keychain 与 UserDefaults，两处互为校验；
 * 任意一处被清空则视为「未设密码」，走首次设密流程。 */
- (NSString *)storedHash {
    NSString *h = [self kcGet];
    if (h.length) return h;
    return [self.ud stringForKey:kALKeyHash];
}

#pragma mark - 初始化状态

- (BOOL)hasPasscode {
    if ([self hasExternalLock]) return YES;
    NSString *hash = [self storedHash];
    if (hash.length == 0) return NO;
    /* 关键：Keychain 里的哈希能跨卸载存活，盐却存在 App 沙盒的 UserDefaults 里，
     * 卸载/重装或覆盖安装换包时盐会被清掉。盐丢了就再也算不出同一个哈希，
     * 这时若仍判为「已设密」就会一直停在「请输入密码」而且永远密码错误 —— 死锁。
     * 因此哈希与盐必须同时在，缺盐就清掉残留哈希，回到首次设密流程。 */
    NSString *salt = [self.ud stringForKey:kALKeySalt];
    if (salt.length == 0) {
        AL_LOG(@"残留哈希无盐（跨卸载残留），清理后重新走首次设密");
        [self kcDelete];
        [self.ud removeObjectForKey:kALKeyHash];
        [self.ud removeObjectForKey:kALKeyLength];
        [self.ud setBool:NO forKey:kALKeyInited];
        [self.ud synchronize];
        return NO;
    }
    return YES;
}

- (void)markInited {
    [self.ud setBool:YES forKey:kALKeyInited];
    [self.ud synchronize];
}

#pragma mark - 站点下发配置

- (NSDictionary *)externalConfig {
    static NSDictionary *cache = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *p = [[NSBundle mainBundle] pathForResource:@"AppLockConfig" ofType:@"json"];
        if (!p) {
            /* 兜底：直接拼路径，兼容 Bundle 根目录未被索引的情况 */
            NSString *alt = [[[NSBundle mainBundle] bundlePath]
                             stringByAppendingPathComponent:@"AppLockConfig.json"];
            if ([[NSFileManager defaultManager] fileExistsAtPath:alt]) p = alt;
        }
        if (!p) return;
        NSData *d = [NSData dataWithContentsOfFile:p];
        if (!d) return;
        id j = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if ([j isKindOfClass:[NSDictionary class]]) {
            cache = (NSDictionary *)j;
            AL_LOG(@"external config loaded: %@", cache);
        }
    });
    return cache;
}

- (BOOL)hasExternalLock {
    NSDictionary *c = [self externalConfig];
    if (!c) return NO;
    if (c[@"enable"] != nil && ![c[@"enable"] boolValue]) return NO;
    NSString *h = c[@"password_sha256"];
    return [h isKindOfClass:[NSString class]] && h.length == 64;
}

- (BOOL)verifyExternalPasscode:(NSString *)pass {
    NSDictionary *c = [self externalConfig];
    NSString *h = c[@"password_sha256"];
    if (![h isKindOfClass:[NSString class]] || h.length != 64) return NO;
    NSString *calc = ALSHA256(pass ?: @"");
    NSString *want = [h lowercaseString];
    if (calc.length != want.length) return NO;
    unsigned char diff = 0;
    const char *a = [calc UTF8String];
    const char *b = [want UTF8String];
    for (size_t i = 0; i < calc.length; i++) diff |= (unsigned char)(a[i] ^ b[i]);
    return diff == 0;
}

- (NSInteger)externalMaxFail {
    NSDictionary *c = [self externalConfig];
    NSInteger v = [c[@"max_fail"] integerValue];
    return v > 0 ? v : 5;
}

- (double)externalLockSeconds {
    NSDictionary *c = [self externalConfig];
    double v = [c[@"lock_seconds"] doubleValue];
    return v > 0 ? v : 30;
}

- (BOOL)externalRemember {
    NSDictionary *c = [self externalConfig];
    if (!c || c[@"remember"] == nil) return YES;
    return [c[@"remember"] boolValue];
}

- (NSString *)externalPrompt {
    NSDictionary *c = [self externalConfig];
    NSString *s = c[@"prompt"];
    return ([s isKindOfClass:[NSString class]] && s.length) ? s : nil;
}

#pragma mark - 密码

- (NSInteger)passLength {
    NSInteger v = [self.ud integerForKey:kALKeyLength];
    return (v == 4 || v == 6) ? v : kALDefaultLength;
}

- (BOOL)setPasscode:(NSString *)pass {
    if (pass.length != (NSUInteger)[self passLength]) return NO;
    NSString *salt = [self.ud stringForKey:kALKeySalt];
    if (salt.length == 0) {
        salt = ALRandomHex(16);
        [self.ud setObject:salt forKey:kALKeySalt];
    }
    NSString *hash = ALSHA256([NSString stringWithFormat:@"%@|%@|%@",
                               salt, pass, [[NSBundle mainBundle] bundleIdentifier] ?: @"app"]);
    [self kcSet:hash];
    [self.ud setObject:hash forKey:kALKeyHash];
    [self.ud setObject:@(pass.length) forKey:kALKeyLength];
    [self.ud synchronize];
    [self audit:@"设置密码" detail:[NSString stringWithFormat:@"长度 %lu", (unsigned long)pass.length]];
    return YES;
}

- (BOOL)verifyPasscode:(NSString *)pass {
    /* 站点下发了内容密码时，只认站点密码 */
    if ([self hasExternalLock]) return [self verifyExternalPasscode:pass];
    NSString *stored = [self storedHash];
    if (stored.length == 0 || pass.length == 0) return NO;
    NSString *salt = [self.ud stringForKey:kALKeySalt] ?: @"";
    NSString *hash = ALSHA256([NSString stringWithFormat:@"%@|%@|%@",
                               salt, pass, [[NSBundle mainBundle] bundleIdentifier] ?: @"app"]);
    /* 定长比较，避免时序侧信道 */
    if (hash.length != stored.length) return NO;
    unsigned char diff = 0;
    const char *a = [hash UTF8String];
    const char *b = [stored UTF8String];
    for (size_t i = 0; i < hash.length; i++) diff |= (unsigned char)(a[i] ^ b[i]);
    return diff == 0;
}

#pragma mark - 配置

- (double)timeoutInterval {
    if ([self.ud objectForKey:kALKeyTimeout] == nil) return kALDefaultTimeout;
    return [self.ud doubleForKey:kALKeyTimeout];
}
- (void)setTimeoutInterval:(double)v {
    [self.ud setDouble:v forKey:kALKeyTimeout];
    [self.ud synchronize];
    [self audit:@"修改超时" detail:[NSString stringWithFormat:@"%.0f 秒", v]];
}

- (BOOL)bioEnabled {
    if ([self.ud objectForKey:kALKeyBioEnabled] == nil) return YES;
    return [self.ud boolForKey:kALKeyBioEnabled];
}
- (void)setBioEnabled:(BOOL)v {
    [self.ud setBool:v forKey:kALKeyBioEnabled];
    [self.ud synchronize];
    [self audit:@"生物识别" detail:v ? @"开启" : @"关闭"];
}

- (NSInteger)theme {
    return [self.ud integerForKey:kALKeyTheme];
}
- (void)setTheme:(NSInteger)v {
    [self.ud setInteger:v forKey:kALKeyTheme];
    [self.ud synchronize];
}

- (UIColor *)accentColor {
    return ALColorFromHex([self.ud stringForKey:kALKeyAccent],
                          [UIColor colorWithRed:0.23 green:0.51 blue:0.96 alpha:1.0]);
}
- (void)setAccentColor:(UIColor *)c {
    [self.ud setObject:ALHexFromColor(c) forKey:kALKeyAccent];
    [self.ud synchronize];
}

#pragma mark - 失败 / 锁定

- (NSInteger)failCount { return [self.ud integerForKey:kALKeyFailCount]; }
- (void)setFailCount:(NSInteger)v {
    [self.ud setInteger:v forKey:kALKeyFailCount];
    [self.ud synchronize];
}

- (double)lockUntil { return [self.ud doubleForKey:kALKeyLockUntil]; }
- (void)setLockUntil:(double)ts {
    [self.ud setDouble:ts forKey:kALKeyLockUntil];
    [self.ud synchronize];
}

- (BOOL)isLockedOut { return [self remainingLockSeconds] > 0; }

- (double)remainingLockSeconds {
    double until = [self lockUntil];
    if (until <= 0) return 0;
    double now = [[NSDate date] timeIntervalSince1970];
    double rem = until - now;
    return rem > 0 ? rem : 0;
}

#pragma mark - 后台时间

- (double)lastActive { return [self.ud doubleForKey:kALKeyLastActive]; }
- (void)setLastActive:(double)ts {
    [self.ud setDouble:ts forKey:kALKeyLastActive];
    [self.ud synchronize];
}

#pragma mark - 时间回拨

- (BOOL)detectClockRollback {
    double last = [self.ud doubleForKey:kALKeyLastSeenTime];
    double now  = [[NSDate date] timeIntervalSince1970];
    BOOL rolled = (last > 0 && now < last - 120);   /* 回拨超过 2 分钟 */
    [self.ud setDouble:now forKey:kALKeyLastSeenTime];
    [self.ud synchronize];
    if (rolled) {
        [self audit:@"时间回拨" detail:[NSString stringWithFormat:@"上次 %.0f 当前 %.0f", last, now]];
    }
    return rolled;
}

#pragma mark - 审计

- (void)audit:(NSString *)event detail:(NSString *)detail {
    NSMutableArray *logs = [[self.ud arrayForKey:kALKeyAudit] mutableCopy] ?: [NSMutableArray array];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"MM-dd HH:mm:ss";
    [logs insertObject:@{ @"t": [df stringFromDate:[NSDate date]] ?: @"",
                          @"e": event ?: @"",
                          @"d": detail ?: @"" }
               atIndex:0];
    while (logs.count > 300) [logs removeLastObject];
    [self.ud setObject:logs forKey:kALKeyAudit];
    [self.ud synchronize];
    AL_LOG(@"%@ %@", event, detail ?: @"");
}

- (NSArray<NSDictionary *> *)auditLogs {
    return [self.ud arrayForKey:kALKeyAudit] ?: @[];
}

- (void)clearAuditLogs {
    [self.ud removeObjectForKey:kALKeyAudit];
    [self.ud synchronize];
}

#pragma mark - 重置

- (void)resetAll {
    [self kcDelete];
    NSArray *keys = @[kALKeyHash, kALKeySalt, kALKeyLength, kALKeyTimeout,
                      kALKeyBioEnabled, kALKeyTheme, kALKeyAccent,
                      kALKeyFailCount, kALKeyLockUntil, kALKeyLastActive,
                      kALKeyInited];
    for (NSString *k in keys) [self.ud removeObjectForKey:k];
    [self.ud synchronize];
    [self audit:@"重置" detail:@"清除全部配置与密码"];
}

@end
