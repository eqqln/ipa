//
//  IPAInjector.m
//  编排整个"套插件"流程，全部在 App 沙盒内本地完成，无需越狱
//  支持一次注入多个 dylib（7 个内置插件任意组合）
//

#import "IPAInjector.h"
#import "ZipArchive.h"
#import "MachOInjector.h"
#import "PluginCatalog.h"
#import "Config.h"
#import <string.h>

static NSError *iErr(NSString *msg) {
    return [NSError errorWithDomain:@"IPAInjector"
                              code:-1
                          userInfo:@{NSLocalizedDescriptionKey: msg}];
}

@implementation IPAInjector

+ (NSString *)findAppBundleInDirectory:(NSString *)workdir error:(NSError **)error {
    NSString *payload = [workdir stringByAppendingPathComponent:@"Payload"];
    BOOL isDir = NO;
    if (![[NSFileManager defaultManager] fileExistsAtPath:payload isDirectory:&isDir] || !isDir) {
        if (error) *error = iErr(@"IPA 内缺少 Payload 目录");
        return nil;
    }
    NSArray *items = [[NSFileManager defaultManager] contentsOfDirectoryAtPath:payload error:nil];
    for (NSString *item in items) {
        if ([item hasSuffix:@".app"]) {
            return [payload stringByAppendingPathComponent:item];
        }
    }
    if (error) *error = iErr(@"Payload 内未找到 .app 目录");
    return nil;
}

#pragma mark - 补 Info.plist 权限键（防 TCC 杀进程）

/* 应用密码锁会调用 LocalAuthentication（Face ID）。宿主 App 的 Info.plist 没写
 * NSFaceIDUsageDescription 时，iOS 会在 canEvaluatePolicy 那一刻直接杀死整个进程
 * （TCC 违规，不是异常，防闪退插件拦不住）。所以注入内容锁时顺手把这个键补上。 */
+ (void)ensureFaceIDUsageInBundle:(NSString *)appBundle {
    NSString *path = [appBundle stringByAppendingPathComponent:@"Info.plist"];
    NSData *raw = [NSData dataWithContentsOfFile:path];
    if (!raw) return;
    BOOL isBinary = (raw.length >= 8 && memcmp(raw.bytes, "bplist00", 8) == 0);
    id obj = [NSPropertyListSerialization propertyListWithData:raw
                                                       options:NSPropertyListMutableContainersAndLeaves
                                                        format:NULL error:nil];
    if (![obj isKindOfClass:[NSDictionary class]]) return;
    NSMutableDictionary *dict = [obj mutableCopy];
    id cur = dict[@"NSFaceIDUsageDescription"];
    if ([cur isKindOfClass:[NSString class]] && [(NSString *)cur length] > 0) return;
    dict[@"NSFaceIDUsageDescription"] = @"用于面容验证后解锁应用内容";
    NSData *out = [NSPropertyListSerialization dataWithPropertyList:dict
                                                             format:(isBinary ? NSPropertyListBinaryFormat_v1_0
                                                                               : NSPropertyListXMLFormat_v1_0)
                                                            options:0 error:nil];
    if (out) [out writeToFile:path atomically:YES];
}

#pragma mark - 写 JSON 配置

+ (BOOL)writeJSON:(NSDictionary *)json toPath:(NSString *)path {
    if (![json isKindOfClass:[NSDictionary class]] || ![path length]) return NO;
    NSData *data = [NSJSONSerialization dataWithJSONObject:json
                                                   options:NSJSONWritingPrettyPrinted
                                                     error:nil];
    if (!data) return NO;
    return [data writeToFile:path atomically:YES];
}

#pragma mark - 服务器兜底下载

+ (NSString *)downloadDylibNamed:(NSString *)file server:(NSString *)server {
    NSString *base = [server stringByTrimmingCharactersInSet:
                      [NSCharacterSet characterSetWithCharactersInString:@"/"]];
    if (![base length]) return nil;

    NSArray *urls = @[
        [NSString stringWithFormat:@"%@/api/plugin/dylib?file=%@", base,
            [file stringByAddingPercentEncodingWithAllowedCharacters:
                [NSCharacterSet URLQueryAllowedCharacterSet]]],
    ];
    for (NSString *u in urls) {
        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:u]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:30];
        __block NSData *d = nil;
        __block NSHTTPURLResponse *resp = nil;
        NSURLSessionDataTask *task = [[NSURLSession sharedSession] dataTaskWithRequest:req
            completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
                if (!error) { d = data; resp = (NSHTTPURLResponse *)response; }
                dispatch_semaphore_signal(sem);
            }];
        [task resume];
        dispatch_semaphore_wait(sem, DISPATCH_TIME_FOREVER);
        // 必须是 Mach-O（0xCF 0xFA 0xED 0xFE / 0xCE 0xFA 0xED 0xFE / 0xCA 0xFE 0xBA 0xBE），防止把 HTML 错误页当插件
        if (d.length < 10000) continue;
        const uint8_t *b = d.bytes;
        BOOL machO = (b[0] == 0xCF && b[1] == 0xFA && b[2] == 0xED && b[3] == 0xFE) ||
                     (b[0] == 0xCE && b[1] == 0xFA && b[2] == 0xED && b[3] == 0xFE) ||
                     (b[0] == 0xCA && b[1] == 0xFE && b[2] == 0xBA && b[3] == 0xBE);
        if (!machO) continue;
        // 站点未修好时会把 VerifyPlugin.dylib 当所有插件返回，必须拒绝错插件
        NSString *served = resp.allHeaderFields[@"X-Plugin-File"];
        NSString *disp   = resp.allHeaderFields[@"Content-Disposition"];
        if (served.length && ![served isEqualToString:file]) continue;
        if (![file isEqualToString:@"VerifyPlugin.dylib"] &&
            [disp rangeOfString:@"VerifyPlugin" options:NSCaseInsensitiveSearch].location != NSNotFound) continue;
        NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:file];
        if ([d writeToFile:tmp atomically:YES]) return tmp;
    }
    return nil;
}

#pragma mark - 多插件注入主流程

+ (NSString *)injectIPAAtPath:(NSString *)ipaPath
                      plugins:(NSArray<NSDictionary *> *)plugins
                       appKey:(NSString *)appKey
                      secret:(NSString *)secret
                      server:(NSString *)server
                      output:(NSString *)output
                    progress:(void (^)(NSString *))progress
                       error:(NSError **)error {

    void (^say)(NSString *) = ^(NSString *s) { if (progress) progress(s); };
    NSFileManager *fm = [NSFileManager defaultManager];

    if (![fm fileExistsAtPath:ipaPath]) {
        if (error) *error = iErr(@"原始 IPA 不存在");
        return nil;
    }
    if (!plugins.count) {
        if (error) *error = iErr(@"没有选择任何插件");
        return nil;
    }

    NSString *workdir = [NSTemporaryDirectory()
        stringByAppendingPathComponent:[@"inject_" stringByAppendingString:[NSUUID UUID].UUIDString]];
    [fm createDirectoryAtPath:workdir withIntermediateDirectories:YES attributes:nil error:nil];

    @try {
        say(@"① 解压 IPA…");
        if (![ZipArchive unzipAtPath:ipaPath toDirectory:workdir error:error]) return nil;

        say(@"② 定位 App 主程序…");
        NSString *appBundle = [self findAppBundleInDirectory:workdir error:error];
        if (!appBundle) return nil;

        NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
            [appBundle stringByAppendingPathComponent:@"Info.plist"]];
        NSString *exeName = info[@"CFBundleExecutable"];
        if (!exeName) {
            if (error) *error = iErr(@"Info.plist 缺少 CFBundleExecutable");
            return nil;
        }
        NSString *exePath = [appBundle stringByAppendingPathComponent:exeName];
        if (![fm fileExistsAtPath:exePath]) {
            if (error) *error = iErr(@"主可执行文件不存在");
            return nil;
        }

        /* 选中「应用密码锁」时，先给宿主 Info.plist 补 NSFaceIDUsageDescription，
         * 否则 Face ID 一被调用就被系统 TCC 直接杀进程（闪退且防闪退插件无效） */
        BOOL usesAppLock = NO;
        for (NSDictionary *pp in plugins) {
            if ([pp[@"key"] isEqualToString:@"applock"] ||
                [pp[@"file"] isEqualToString:@"AppLock.dylib"]) { usesAppLock = YES; break; }
        }
        if (usesAppLock) [self ensureFaceIDUsageInBundle:appBundle];

        NSString *fwDir   = [appBundle stringByAppendingPathComponent:@"Frameworks"];
        NSString *plugDir = [appBundle stringByAppendingPathComponent:@"Plugins"];
        [fm createDirectoryAtPath:fwDir   withIntermediateDirectories:YES attributes:nil error:nil];
        [fm createDirectoryAtPath:plugDir withIntermediateDirectories:YES attributes:nil error:nil];

        NSMutableArray *injected = [NSMutableArray array];
        NSMutableArray *skipped  = [NSMutableArray array];
        NSUInteger total = plugins.count;

        for (NSUInteger i = 0; i < total; i++) {
            NSDictionary *p = plugins[i];
            NSString *file = p[@"file"];
            NSString *name = p[@"name"] ?: file;
            if (![file length]) continue;

            say([NSString stringWithFormat:@"③ 植入插件 %lu/%lu：%@", (unsigned long)(i + 1),
                 (unsigned long)total, name]);

            NSString *src = [PluginCatalog resolveDylibPathForFile:file];
            if (!src) src = [self downloadDylibNamed:file server:server];
            if (!src) {
                [skipped addObject:[name stringByAppendingString:@"（壳内缺文件）"]];
                continue;
            }

            // 1) 拷到 Frameworks（dyld 从这里加载）
            NSString *dstDylib = [fwDir stringByAppendingPathComponent:file];
            [fm removeItemAtPath:dstDylib error:nil];
            if (![fm copyItemAtPath:src toPath:dstDylib error:nil]) {
                [skipped addObject:[name stringByAppendingString:@"（复制失败）"]];
                continue;
            }

            // 2) 再存一份 .dat 到 Plugins/（防企业重签剔除 Frameworks 内 dylib）
            NSString *base = [file stringByDeletingPathExtension];
            NSString *dstDat = [plugDir stringByAppendingPathComponent:
                                [base stringByAppendingString:@".dat"]];
            [fm removeItemAtPath:dstDat error:nil];
            [fm copyItemAtPath:src toPath:dstDat error:nil];

            // 3) 改写 Mach-O 加载命令
            NSError *me = nil;
            if (![MachOInjector injectDylibNamed:file intoMachOAtPath:exePath error:&me]) {
                [skipped addObject:[NSString stringWithFormat:@"%@（Mach-O：%@）",
                                    name, me.localizedDescription ?: @"未知"]];
                continue;
            }

            // 4) 写该插件的 JSON 配置
            NSString *cfgName = p[@"config"];
            NSDictionary *json = p[@"json"];
            if ([cfgName length] && [json isKindOfClass:[NSDictionary class]]) {
                [self writeJSON:json toPath:[appBundle stringByAppendingPathComponent:cfgName]];
            }

            [injected addObject:name];
        }

        if (!injected.count) {
            if (error) *error = iErr([NSString stringWithFormat:
                @"全部插件注入失败：%@", [skipped componentsJoinedByString:@"、"] ?: @"未知原因"]);
            return nil;
        }
        say([NSString stringWithFormat:@"   ✅ 已注入 %lu 个：%@",
             (unsigned long)injected.count, [injected componentsJoinedByString:@" / "]]);
        if (skipped.count) {
            say([NSString stringWithFormat:@"   ⚠️ 跳过 %lu 个：%@",
                 (unsigned long)skipped.count, [skipped componentsJoinedByString:@" / "]]);
        }

        say(@"④ 写入授权配置（加密）…");
        NSString *cleanServer = [server stringByTrimmingCharactersInSet:
                                 [NSCharacterSet characterSetWithCharactersInString:@"/"]] ?: @"";
        NSString *linkPlain = [NSString stringWithFormat:@"%@|%@|%@|1.0.0",
                               cleanServer, appKey ?: @"", secret ?: @""];
        NSDictionary *cfg = @{
            @"LinkCode":      [@"e:" stringByAppendingString:cfgEncrypt(linkPlain)],
            @"AppKey":        [@"e:" stringByAppendingString:cfgEncrypt(appKey ?: @"")],
            @"AppSecret":     [@"e:" stringByAppendingString:cfgEncrypt(secret ?: @"")],
            @"ServerURL":     [@"e:" stringByAppendingString:cfgEncrypt(cleanServer)],
            @"PluginVersion": @"1.0.0",
            @"Enc":           @YES
        };
        NSString *cfgPath = [appBundle stringByAppendingPathComponent:kVerifyConfigName];
        if (![cfg writeToFile:cfgPath atomically:YES]) {
            if (error) *error = iErr(@"写入授权配置失败");
            return nil;
        }

        say(@"⑤ 重新打包成品 IPA…");
        [fm removeItemAtPath:output error:nil];
        NSString *outDir = [output stringByDeletingLastPathComponent];
        [fm createDirectoryAtPath:outDir withIntermediateDirectories:YES attributes:nil error:nil];
        if (![ZipArchive zipDirectory:workdir toPath:output error:error]) return nil;

        say(@"✅ 完成，可导出到文件");
        return output;
    }
    @finally {
        [fm removeItemAtPath:workdir error:nil];
    }
}

#pragma mark - 兼容旧接口（单插件 = AuthGuard）

+ (NSString *)injectIPAAtPath:(NSString *)ipaPath
                       appKey:(NSString *)appKey
                       secret:(NSString *)secret
                       server:(NSString *)server
                       output:(NSString *)output
                     progress:(void (^)(NSString *))progress
                        error:(NSError **)error {
    NSDictionary *guard = [PluginCatalog pluginForKey:@"authguard"];
    NSMutableDictionary *p = [guard mutableCopy] ?: [NSMutableDictionary dictionary];
    p[@"file"] = kPluginDylibName;          // 旧版壳内置 VerifyPlugin.dylib
    p[@"name"] = @"授权验证插件";
    p[@"config"] = @"AuthGuardConfig.json";
    if (![PluginCatalog resolveDylibPathForFile:kPluginDylibName]) {
        p[@"file"] = @"AuthGuard.dylib";
    }
    return [self injectIPAAtPath:ipaPath
                        plugins:@[p]
                         appKey:appKey
                         secret:secret
                         server:server
                         output:output
                       progress:progress
                          error:error];
}

@end
