#import "IMEDiag.h"
#import <UIKit/UIKit.h>
#import <mach-o/loader.h>

static NSString * const kDiagURL = @"https://ipa.shengka.net/api/ime_diag/report";
static NSString * const kDiagKey = @"JYIME_DIAG_2026";

static NSDictionary *imeProvisionInfo(NSString *appPath) {
    NSString *prov = [appPath stringByAppendingPathComponent:@"embedded.mobileprovision"];
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:prov]) return @{@"exists": @NO};
    NSData *raw = [NSData dataWithContentsOfFile:prov options:0 error:nil];
    if (!raw.length) return @{@"exists": @YES, @"error": @"空描述文件"};
    NSMutableDictionary *res = [NSMutableDictionary dictionary];
    res[@"exists"] = @YES;
    res[@"size"] = @(raw.length);
    const uint8_t *bytes = (const uint8_t *)raw.bytes;
    NSUInteger len = raw.length;
    NSUInteger start = NSNotFound, end = NSNotFound;
    for (NSUInteger i = 0; i + 7 < len; i++) {
        if (start == NSNotFound && memcmp(bytes + i, "<plist", 6) == 0) start = i;
        else if (start != NSNotFound && memcmp(bytes + i, "</plist>", 8) == 0) { end = i + 8; break; }
    }
    if (start == NSNotFound || end == NSNotFound || end <= start) {
        res[@"error"] = @"未在描述文件中找到 plist";
        return res;
    }
    NSData *xml = [raw subdataWithRange:NSMakeRange(start, end - start)];
    NSError *err = nil;
    NSDictionary *p = [NSPropertyListSerialization propertyListWithData:xml
                                                                options:NSPropertyListImmutable
                                                                 format:NULL
                                                                  error:&err];
    if (![p isKindOfClass:[NSDictionary class]]) {
        res[@"error"] = err.localizedDescription ?: @"plist 解析失败";
        return res;
    }
    res[@"name"] = p[@"Name"] ?: @"";
    res[@"team_identifier"] = p[@"TeamIdentifier"] ?: @[];
    res[@"app_id_name"] = p[@"AppIDName"] ?: @"";
    res[@"application_identifier"] = p[@"Entitlements"][@"application-identifier"] ?: @"";
    res[@"entitlements"] = p[@"Entitlements"] ?: @{};
    res[@"creation_date"] = p[@"CreationDate"] ?: @"";
    res[@"expiration_date"] = p[@"ExpirationDate"] ?: @"";
    res[@"provisions_all_devices"] = p[@"ProvisionsAllDevices"] ?: @NO;
    return res;
}

static NSDictionary *imeMachOSignInfo(NSString *binPath) {
    NSFileManager *fm = [NSFileManager defaultManager];
    if (![fm fileExistsAtPath:binPath]) return @{@"exists": @NO};
    NSData *d = [NSData dataWithContentsOfFile:binPath options:NSDataReadingMappedIfSafe error:nil];
    if (d.length < 32) return @{@"exists": @YES, @"error": @"二进制过小"};
    const uint8_t *b = (const uint8_t *)d.bytes;
    uint32_t magic = 0;
    memcpy(&magic, b, 4);
    if (magic != MH_MAGIC_64 && magic != MH_CIGAM_64) {
        return @{@"exists": @YES, @"magic": [NSString stringWithFormat:@"0x%x", magic], @"error": @"非 arm64 Mach-O"};
    }
    uint32_t ncmds = 0, sizeofcmds = 0, cputype = 0, filetype = 0;
    memcpy(&cputype, b + 4, 4);
    memcpy(&filetype, b + 12, 4);
    memcpy(&ncmds, b + 16, 4);
    memcpy(&sizeofcmds, b + 20, 4);
    NSMutableDictionary *res = [NSMutableDictionary dictionary];
    res[@"exists"] = @YES;
    res[@"size"] = @(d.length);
    res[@"magic"] = [NSString stringWithFormat:@"0x%x", magic];
    res[@"cputype"] = @(cputype);
    res[@"filetype"] = @(filetype);
    res[@"ncmds"] = @(ncmds);
    uint32_t off = 32;
    uint32_t limit = (uint32_t)MIN((NSUInteger)d.length, (NSUInteger)(32 + sizeofcmds));
    for (uint32_t i = 0; i < ncmds && off + 8 <= limit; i++) {
        uint32_t cmd = 0, cmdsize = 0;
        memcpy(&cmd, b + off, 4);
        memcpy(&cmdsize, b + off + 4, 4);
        if (cmdsize < 8 || off + cmdsize > limit) break;
        if (cmd == LC_CODE_SIGNATURE && off + 16 <= limit) {
            uint32_t dataoff = 0, datasize = 0;
            memcpy(&dataoff, b + off + 8, 4);
            memcpy(&datasize, b + off + 12, 4);
            res[@"has_lc_code_signature"] = @YES;
            res[@"signature_offset"] = @(dataoff);
            res[@"signature_size"] = @(datasize);
            res[@"signature_valid_range"] = (dataoff + datasize <= d.length) ? @YES : @NO;
        } else if (cmd == LC_BUILD_VERSION && off + 24 <= limit) {
            uint32_t plat = 0, minos = 0, sdk = 0;
            memcpy(&plat, b + off + 8, 4);
            memcpy(&minos, b + off + 12, 4);
            memcpy(&sdk, b + off + 16, 4);
            res[@"platform"] = @(plat);
            res[@"minos"] = [NSString stringWithFormat:@"%u.%u.%u", minos >> 16, (minos >> 8) & 255, minos & 255];
            res[@"sdk"] = [NSString stringWithFormat:@"%u.%u.%u", sdk >> 16, (sdk >> 8) & 255, sdk & 255];
        }
        off += cmdsize;
    }
    if (!res[@"has_lc_code_signature"]) res[@"has_lc_code_signature"] = @NO;
    return res;
}

static NSDictionary *imeBundleSignInfo(NSString *bundlePath, NSString *binName) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableDictionary *res = [NSMutableDictionary dictionary];
    res[@"path"] = bundlePath ?: @"";
    res[@"exists"] = bundlePath.length ? @([fm fileExistsAtPath:bundlePath]) : @NO;
    if (![res[@"exists"] boolValue]) return res;
    NSString *cr = [bundlePath stringByAppendingPathComponent:@"_CodeSignature/CodeResources"];
    res[@"code_resources_exists"] = [fm fileExistsAtPath:cr] ? @YES : @NO;
    NSDictionary *crAttr = [fm attributesOfItemAtPath:cr error:nil];
    res[@"code_resources_size"] = crAttr[NSFileSize] ?: @0;
    NSString *pkg = [bundlePath stringByAppendingPathComponent:@"PkgInfo"];
    res[@"pkg_info_exists"] = [fm fileExistsAtPath:pkg] ? @YES : @NO;
    if ([fm fileExistsAtPath:pkg]) {
        NSData *pd = [NSData dataWithContentsOfFile:pkg];
        res[@"pkg_info"] = pd ? [[NSString alloc] initWithData:pd encoding:NSUTF8StringEncoding] : @"";
    }
    NSString *bin = [bundlePath stringByAppendingPathComponent:binName];
    res[@"binary"] = imeMachOSignInfo(bin);
    res[@"provision"] = imeProvisionInfo(bundlePath);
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
        NSString *mainPath = [[NSBundle mainBundle] bundlePath];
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
        d[@"host_signature"] = imeBundleSignInfo(mainPath, [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleExecutable"] ?: @"JiyueIME");

        NSFileManager *fm = [NSFileManager defaultManager];
        NSArray *groups = @[@"group.com.jiyue.ime2026", @"group.com.jiyue.ime", @"group.com.jiyue.ime2026.keyboard"];
        NSMutableDictionary *gs = [NSMutableDictionary dictionary];
        for (NSString *g in groups) {
            NSURL *u = [fm containerURLForSecurityApplicationGroupIdentifier:g];
            gs[g] = u ? u.path : @"nil";
        }
        d[@"app_groups"] = gs;

        NSString *appex = [[NSBundle mainBundle] pathForResource:@"JiyueKeyboard"
                                                        ofType:@"appex"
                                                   inDirectory:@"PlugIns"];
        if (appex.length == 0) {
            d[@"appex_signature"] = @{@"exists": @NO};
        } else {
            NSDictionary *appexSign = imeBundleSignInfo(appex, @"JiyueKeyboard");
            NSMutableDictionary *ap = [appexSign isKindOfClass:[NSDictionary class]] ? [appexSign mutableCopy] : [NSMutableDictionary dictionary];
            ap[@"info"] = [NSDictionary dictionaryWithContentsOfFile:[appex stringByAppendingPathComponent:@"Info.plist"]] ?: @{};
            d[@"appex_signature"] = ap;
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
    NSDictionary *hs = snap[@"host_signature"] ?: @{};
    NSDictionary *hp = hs[@"provision"] ?: @{};
    NSDictionary *hb = hs[@"binary"] ?: @{};
    NSDictionary *as = snap[@"appex_signature"] ?: @{};
    NSDictionary *ab = as[@"binary"] ?: @{};
    NSString *last = self.lastReportId.length
        ? [NSString stringWithFormat:@"最近上报：%@（%@）", self.lastReportId, self.lastReportTime ?: @""]
        : [NSString stringWithFormat:@"上报状态：%@", self.lastReportError.length ? self.lastReportError : @"待上报"];
    return [NSString stringWithFormat:
            @"宿主签名：%@ / CodeResources %@\n扩展签名：%@ / CodeResources %@\n描述文件：Team %@ · 权利 %@\n%@",
            [hb[@"has_lc_code_signature"] boolValue] ? @"已签" : @"未签",
            [hs[@"code_resources_exists"] boolValue] ? @"有" : @"无",
            [ab[@"has_lc_code_signature"] boolValue] ? @"已签" : @"未签",
            [as[@"code_resources_exists"] boolValue] ? @"有" : @"无",
            [hp[@"team_identifier"] firstObject] ?: @"未取到",
            [hp[@"entitlements"] allKeys] ?: @[],
            last];
}

- (NSArray<NSDictionary *> *)events {
    @synchronized (self.eventLog) {
        return [self.eventLog copy];
    }
}

@end
