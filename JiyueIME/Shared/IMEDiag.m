#import "IMEDiag.h"
#import <UIKit/UIKit.h>
#import <Security/Security.h>

static NSString * const kDiagURL = @"https://ipa.shengka.net/api/ime_diag/report";
static NSString * const kDiagKey = @"JYIME_DIAG_2026";

static id imeConvertCF(CFTypeRef ref) {
    if (!ref) return @{};
    if (CFGetTypeID(ref) == CFDictionaryGetTypeID()) {
        CFDictionaryRef d = (CFDictionaryRef)ref;
        NSMutableDictionary *out = [NSMutableDictionary dictionaryWithCapacity:CFDictionaryGetCount(d)];
        CFIndex n = CFDictionaryGetCount(d);
        const void **keys = (const void **)malloc((size_t)n * sizeof(void *));
        const void **vals = (const void **)malloc((size_t)n * sizeof(void *));
        CFDictionaryGetKeysAndValues(d, keys, vals);
        for (CFIndex i = 0; i < n; i++) {
            const char *k = keys[i] && CFGetTypeID((CFTypeRef)keys[i]) == CFStringGetTypeID()
                ? CFStringGetCStringPtr((CFStringRef)keys[i], kCFStringEncodingUTF8) : NULL;
            NSString *ks = k ? [NSString stringWithUTF8String:k] : [NSString stringWithFormat:@"key_%ld", (long)i];
            id v = imeConvertCF((CFTypeRef)vals[i]);
            if (v) out[ks] = v;
        }
        free(keys); free(vals);
        return out;
    }
    if (CFGetTypeID(ref) == CFStringGetTypeID()) {
        return [NSString stringWithString:(__bridge NSString *)ref];
    }
    if (CFGetTypeID(ref) == CFNumberGetTypeID()) {
        return (__bridge NSNumber *)ref;
    }
    if (CFGetTypeID(ref) == CFBooleanGetTypeID()) {
        return CFBooleanGetValue((CFBooleanRef)ref) ? @YES : @NO;
    }
    if (CFGetTypeID(ref) == CFArrayGetTypeID()) {
        CFArrayRef a = (CFArrayRef)ref;
        NSMutableArray *out = [NSMutableArray arrayWithCapacity:CFArrayGetCount(a)];
        for (CFIndex i = 0; i < CFArrayGetCount(a); i++) {
            id v = imeConvertCF(CFArrayGetValueAtIndex(a, i));
            if (v) [out addObject:v];
        }
        return out;
    }
    if (CFGetTypeID(ref) == CFDataGetTypeID()) {
        CFDataRef dd = (CFDataRef)ref;
        return [NSString stringWithFormat:@"<data %ld bytes>", (long)CFDataGetLength(dd)];
    }
    return @"<other>";
}

static NSDictionary *imeCodeInfoPath(NSString *binaryPath) {
    if (binaryPath.length == 0) return @{@"error": @"空路径"};
    SecStaticCodeRef code = NULL;
    OSStatus cr = SecStaticCodeCreateWithPath((__bridge CFURLRef)[NSURL fileURLWithPath:binaryPath],
                                              kSecCSDefaultFlags, &code);
    if (cr != errSecSuccess || !code) {
        return @{@"error": [NSString stringWithFormat:@"SecStaticCodeCreateWithPath=%d", (int)cr]};
    }
    OSStatus vr = SecCodeCheckValidity(code, kSecCSDefaultFlags, NULL);
    CFDictionaryRef info = NULL;
    OSStatus ir = SecCodeCopySigningInformation(code, kSecCSDefaultFlags, &info);
    NSMutableDictionary *res = [NSMutableDictionary dictionary];
    res[@"path"] = binaryPath;
    res[@"validity_osstatus"] = @((int)vr);
    res[@"validity_ok"] = vr == errSecSuccess ? @YES : @NO;
    res[@"signinfo_osstatus"] = @((int)ir);
    if (ir == errSecSuccess && info) {
        NSDictionary *d = imeConvertCF(info);
        res[@"identifier"] = d[@"identifier"] ?: @"";
        res[@"team_identifier"] = d[@"team-identifier"] ?: @"";
        res[@"entitlements"] = d[@"entitlements"] ?: @{};
        res[@"flags"] = d[@"flags"] ?: @"";
        id certs = d[@"certificates"];
        res[@"cert_count"] = [certs isKindOfClass:[NSArray class]] ? @(((NSArray *)certs).count) : @0;
        CFRelease(info);
    }
    CFRelease(code);
    return res;
}

static NSDictionary *imeSelfCodeInfo(void) {
    SecCodeRef code = NULL;
    OSStatus cr = SecCodeCopySelf(kSecCSDefaultFlags, &code);
    if (cr != errSecSuccess || !code) {
        return @{@"error": [NSString stringWithFormat:@"SecCodeCopySelf=%d", (int)cr]};
    }
    OSStatus vr = SecCodeCheckValidity(code, kSecCSDefaultFlags, NULL);
    CFDictionaryRef info = NULL;
    OSStatus ir = SecCodeCopySigningInformation(code, kSecCSDefaultFlags, &info);
    NSMutableDictionary *res = [NSMutableDictionary dictionary];
    res[@"validity_osstatus"] = @((int)vr);
    res[@"validity_ok"] = vr == errSecSuccess ? @YES : @NO;
    res[@"signinfo_osstatus"] = @((int)ir);
    if (ir == errSecSuccess && info) {
        NSDictionary *d = imeConvertCF(info);
        res[@"identifier"] = d[@"identifier"] ?: @"";
        res[@"team_identifier"] = d[@"team-identifier"] ?: @"";
        res[@"entitlements"] = d[@"entitlements"] ?: @{};
        res[@"flags"] = d[@"flags"] ?: @"";
        id certs = d[@"certificates"];
        res[@"cert_count"] = [certs isKindOfClass:[NSArray class]] ? @(((NSArray *)certs).count) : @0;
        CFRelease(info);
    }
    CFRelease(code);
    return res;
}

@interface IMEDiag ()
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *eventLog;
@property (nonatomic, copy) NSString *lastException;
@property (nonatomic, copy) NSString *lastReportId;
@property (nonatomic, copy) NSString *lastReportError;
@property (nonatomic, copy) NSString *lastReportTime;
@end

@implementation IMEDiag

+ (instancetype)shared {
    static IMEDiag *inst = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ inst = [[IMEDiag alloc] init]; });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _eventLog = [NSMutableArray array];
    }
    return self;
}

- (void)logEvent:(NSString *)event info:(NSDictionary *)info {
    @try {
        NSMutableDictionary *e = [NSMutableDictionary dictionary];
        e[@"t"] = [NSDateFormatter localizedStringFromDate:[NSDate date]
                                                 dateStyle:NSDateFormatterNoStyle
                                                 timeStyle:NSDateFormatterMediumStyle];
        e[@"event"] = event ?: @"";
        if (info.count) e[@"info"] = info;
        @synchronized (self.eventLog) {
            [self.eventLog addObject:e];
            if (self.eventLog.count > 60) [self.eventLog removeObjectsInRange:NSMakeRange(0, self.eventLog.count - 60)];
        }
    } @catch (NSException *ex) {
        self.lastException = ex.reason;
    }
}

- (NSDictionary *)snapshotForRole:(NSString *)role {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    @try {
        d[@"role"] = role ?: @"unknown";
        d[@"time"] = [NSDateFormatter localizedStringFromDate:[NSDate date]
                                                    dateStyle:NSDateFormatterShortStyle
                                                    timeStyle:NSDateFormatterMediumStyle];
        d[@"device"] = [UIDevice currentDevice].model ?: @"";
        d[@"os_version"] = [UIDevice currentDevice].systemVersion ?: @"";
        d[@"locale"] = [NSLocale currentLocale].localeIdentifier ?: @"";
        d[@"screen"] = NSStringFromCGRect([UIScreen mainScreen].bounds);
        d[@"bundle_id"] = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
        d[@"display_name"] = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleDisplayName"] ?: @"";
        d[@"version"] = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
        d[@"build"] = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleVersion"] ?: @"";
        d[@"home_dir"] = NSHomeDirectory() ?: @"";
        NSArray *paths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
        d[@"caches_dir"] = paths.firstObject ?: @"";
        d[@"info_keys"] = [[[NSBundle mainBundle] infoDictionary] allKeys] ?: @[];
        d[@"signature"] = imeSelfCodeInfo();

        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray *groups = @[
            @"group.com.jiyue.ime2026",
            @"group.com.jiyue.ime",
            @"group.com.jiyue.ime2026.keyboard"
        ];
        NSMutableDictionary *gs = [NSMutableDictionary dictionary];
        for (NSString *g in groups) {
            NSURL *u = [fm containerURLForSecurityApplicationGroupIdentifier:g];
            gs[g] = u ? u.path : @"nil";
        }
        d[@"app_groups"] = gs;

        if ([role isEqualToString:@"host"]) {
            NSString *appex = [[NSBundle mainBundle] pathForResource:@"JiyueKeyboard"
                                                            ofType:@"appex"
                                                       inDirectory:@"PlugIns"];
            if (appex.length == 0) {
                d[@"appex"] = @{@"exists": @NO};
            } else {
                NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:[appex stringByAppendingPathComponent:@"Info.plist"]];
                NSString *bin = [appex stringByAppendingPathComponent:@"JiyueKeyboard"];
                d[@"appex"] = @{
                    @"exists": @YES,
                    @"path": appex,
                    @"info": info ?: @{},
                    @"pkg_info": [fm fileExistsAtPath:[appex stringByAppendingPathComponent:@"PkgInfo"]] ? @YES : @NO,
                    @"binary_exists": [fm fileExistsAtPath:bin] ? @YES : @NO,
                    @"signature": imeCodeInfoPath(bin)
                };
            }
        }
        @synchronized (self.eventLog) {
            d[@"events"] = [self.eventLog copy];
        }
        if (self.lastException.length) d[@"last_exception"] = self.lastException;
    } @catch (NSException *e) {
        d[@"diag_error"] = e.reason ?: @"unknown";
    }
    return d;
}

- (NSDictionary *)reportSync:(NSString *)event role:(NSString *)role extra:(NSDictionary *)extra {
    NSMutableDictionary *p = [[self snapshotForRole:role] mutableCopy];
    p[@"event"] = event ?: @"report";
    if (extra.count) [p addEntriesFromDictionary:extra];
    NSData *body = nil;
    @try {
        body = [NSJSONSerialization dataWithJSONObject:p options:NSJSONWritingPrettyPrinted error:nil];
    } @catch (NSException *e) {
        self.lastReportError = e.reason;
        return @{@"error": e.reason ?: @"json"};
    }
    if (!body) {
        self.lastReportError = @"json serialization failed";
        return @{@"error": @"json serialization failed"};
    }
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kDiagURL]
                                                     cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                 timeoutInterval:5.0];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    [req setValue:kDiagKey forHTTPHeaderField:@"X-IME-Diag-Key"];
    req.HTTPBody = body;
    NSURLResponse *resp = nil;
    NSError *err = nil;
    NSData *data = [NSURLConnection sendSynchronousRequest:req returningResponse:&resp error:&err];
    if (err || !data) {
        self.lastReportError = err.localizedDescription ?: @"无响应";
        self.lastReportTime = [NSDateFormatter localizedStringFromDate:[NSDate date]
                                                            dateStyle:NSDateFormatterNoStyle
                                                            timeStyle:NSDateFormatterMediumStyle];
        return @{@"error": self.lastReportError};
    }
    NSDictionary *j = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if ([j isKindOfClass:[NSDictionary class]] && [j[@"code"] respondsToSelector:@selector(intValue)] && [j[@"code"] intValue] == 0) {
        self.lastReportId = j[@"data"][@"id"] ?: @"";
        self.lastReportError = @"";
    } else {
        self.lastReportError = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] ?: @"服务返回异常";
    }
    self.lastReportTime = [NSDateFormatter localizedStringFromDate:[NSDate date]
                                                        dateStyle:NSDateFormatterNoStyle
                                                        timeStyle:NSDateFormatterMediumStyle];
    return j ?: @{};
}

- (void)report:(NSString *)event role:(NSString *)role extra:(NSDictionary *)extra synchronous:(BOOL)sync {
    if (sync) {
        [self reportSync:event role:role extra:extra];
        return;
    }
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        @try {
            [self reportSync:event role:role extra:extra];
        } @catch (NSException *e) {
            self.lastReportError = e.reason;
        }
    });
}

- (NSString *)summaryText {
    NSDictionary *snap = [self snapshotForRole:@"host"];
    NSDictionary *sig = snap[@"signature"] ?: @{};
    NSDictionary *app = snap[@"appex"] ?: @{};
    NSDictionary *esig = app[@"signature"] ?: @{};
    NSString *teams = [NSString stringWithFormat:@"宿主 Team：%@（签名校验 %@）\n扩展 Team：%@（签名校验 %@）",
                       sig[@"team_identifier"] ?: @"未取到",
                       [sig[@"validity_ok"] boolValue] ? @"通过" : [NSString stringWithFormat:@"异常 %@", sig[@"validity_osstatus"] ?: @"?"],
                       esig[@"team_identifier"] ?: @"未取到",
                       [esig[@"validity_ok"] boolValue] ? @"通过" : [NSString stringWithFormat:@"异常 %@", esig[@"validity_osstatus"] ?: @"?"]];
    NSString *last = self.lastReportId.length
        ? [NSString stringWithFormat:@"最近上报：%@（%@）", self.lastReportId, self.lastReportTime ?: @""]
        : [NSString stringWithFormat:@"上报状态：%@", self.lastReportError.length ? self.lastReportError : @"待上报"];
    return [NSString stringWithFormat:@"%@\n宿主权利：%@\n扩展权利：%@\n%@",
            teams,
            [sig[@"entitlements"] allKeys] ?: @[],
            [esig[@"entitlements"] allKeys] ?: @[],
            last];
}

- (NSArray<NSDictionary *> *)events {
    @synchronized (self.eventLog) {
        return [self.eventLog copy];
    }
}

@end
