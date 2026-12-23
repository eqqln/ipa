//
//  PluginCatalog.m
//  壳 App 内置插件清单
//

#import "PluginCatalog.h"
#import "ZipArchive.h"

@implementation PluginCatalog

+ (NSArray<NSDictionary *> *)plugins {
    static NSArray *list = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        list = @[
          @{ @"key": @"applock",
             @"name": @"应用密码锁",
             @"desc": @"首次进入强制设密码，全屏不透明遮罩锁死整个界面，输对才露出软件内容；右上角可改密码",
             @"file": @"AppLock.dylib",
             @"config": @"AppLockConfig.json",
             @"defaultJson": @{ @"enable": @YES,
                                @"password_sha256": @"",
                                @"prompt": @"请输入密码查看内容",
                                @"max_fail": @5,
                                @"lock_seconds": @30,
                                @"remember": @YES } },

          @{ @"key": @"adblock",
             @"name": @"去广告大全",
             @"desc": @"三层拦截：视图 / 请求 / 网页，覆盖主流广告 SDK",
             @"file": @"AdBlock.dylib",
             @"config": @"AdBlockConfig.json",
             @"defaultJson": @{ @"log": @NO,
                                @"block_view": @YES,
                                @"block_request": @YES,
                                @"block_splash": @YES,
                                @"block_reward": @YES,
                                @"block_web": @YES,
                                @"class_keywords": @"",
                                @"url_keywords": @"" } },

          @{ @"key": @"authguard",
             @"name": @"授权防封",
             @"desc": @"本地授权码校验 + 设备绑定 + 防代理 / 防越狱",
             @"file": @"AuthGuard.dylib",
             @"config": @"AuthGuardConfig.json",
             @"defaultJson": @{ @"license": @"",
                                @"bind_device": @YES,
                                @"block_proxy": @YES,
                                @"block_jailbreak": @YES } },

          @{ @"key": @"brandkit",
             @"name": @"品牌信息替换",
             @"desc": @"运行时把旧域名 / 旧品牌名 / App 显示名替换成你的品牌；用顶部「🏷 品牌信息替换设置」填写后勾选即生效",
             @"file": @"BrandKit.dylib",
             @"config": @"BrandKitConfig.json",
             @"defaultJson": @{ @"enable": @YES,
                                @"old_domain": @"",
                                @"new_domain": @"",
                                @"old_brand": @"",
                                @"new_brand": @"",
                                @"display_name": @"" } },

          @{ @"key": @"antidebug",
             @"name": @"防调试防护",
             @"desc": @"检测调试器 / Frida / 代理 / 越狱，可配置强制退出",
             @"file": @"AntiDebug.dylib",
             @"config": @"AntiDebugConfig.json",
             @"defaultJson": @{ @"kill_on_detect": @NO,
                                @"check_frida": @YES,
                                @"check_proxy": @YES,
                                @"check_jailbreak": @YES,
                                @"check_ptrace": @YES } },

          @{ @"key": @"anticrash",
             @"name": @"超级防闪退",
             @"desc": @"八层兜底：拦自杀、吞异常、集合与 KVC 保护",
             @"file": @"AntiCrash.dylib",
             @"config": @"AntiCrashConfig.json",
             @"defaultJson": @{ @"swallow_ns_exception": @YES,
                                @"block_jailbreak": @YES,
                                @"block_debugger": @YES,
                                @"block_suicide": @YES,
                                @"safe_collections": @YES,
                                @"safe_kvc": @YES,
                                @"suppress_asserts": @YES,
                                @"log": @NO } },

          @{ @"key": @"verify",
             @"name": @"🔐 添加授权码（激活验证）",
             @"desc": @"打开成品必须输入你的激活码，通过 ipa.shengka.net 网络验证",
             @"file": @"VerifyPlugin.dylib",
             @"config": @"" },

          @{ @"key": @"swipeback",
             @"name": @"滑动返回手势",
             @"desc": @"全屏左滑 / 右滑返回，弹窗下滑关闭，网页手势前进后退",
             @"file": @"SwipeBack.dylib",
             @"config": @"SwipeBackConfig.json",
             @"defaultJson": @{ @"enable": @YES,
                                @"fullscreen": @YES,
                                @"swipe_left_back": @YES,
                                @"swipe_right_back": @YES,
                                @"webview_gesture": @YES,
                                @"dismiss_modal": @YES,
                                @"tab_swipe": @NO,
                                @"haptic": @YES,
                                @"edge_width": @0,
                                @"exclude_classes": @"" } },
        ];
    });
    return list;
}

+ (NSDictionary *)pluginForKey:(NSString *)key {
    for (NSDictionary *p in [self plugins]) {
        if ([p[@"key"] isEqualToString:key]) return p;
    }
    return nil;
}

#pragma mark - Plugins.zip 兜底解包

+ (NSString *)unpackedRoot {
    static NSString *root = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:@"shell_plugins_unzip"];
        NSFileManager *fm = [NSFileManager defaultManager];
        [fm removeItemAtPath:tmp error:nil];
        [fm createDirectoryAtPath:tmp withIntermediateDirectories:YES attributes:nil error:nil];

        NSString *zip = [[[NSBundle mainBundle] bundlePath] stringByAppendingPathComponent:@"Plugins.zip"];
        if ([fm fileExistsAtPath:zip]) {
            [ZipArchive unzipAtPath:zip toDirectory:tmp error:nil];
        }
        root = tmp;
    });
    return root;
}

#pragma mark - 路径解析

+ (NSString *)resolveDylibPathForFile:(NSString *)file {
    if (![file length]) return nil;
    NSString *bundle = [[NSBundle mainBundle] bundlePath];
    NSString *base = [file stringByDeletingPathExtension];
    NSString *unz = [self unpackedRoot];

    NSArray *cands = @[
        [bundle stringByAppendingPathComponent:[@"Plugins/" stringByAppendingString:file]],
        [bundle stringByAppendingPathComponent:
            [NSString stringWithFormat:@"Plugins/%@.dat", base]],
        [bundle stringByAppendingPathComponent:[@"Frameworks/" stringByAppendingString:file]],
        [bundle stringByAppendingPathComponent:file],
        [bundle stringByAppendingPathComponent:[base stringByAppendingString:@".dat"]],
        [unz stringByAppendingPathComponent:file],
        [unz stringByAppendingPathComponent:[@"Plugins/" stringByAppendingString:file]],
        [unz stringByAppendingPathComponent:[base stringByAppendingString:@".dat"]],
    ];

    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *p in cands) {
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:p isDirectory:&isDir] && !isDir) {
            NSDictionary *attr = [fm attributesOfItemAtPath:p error:nil];
            unsigned long long size = [attr[NSFileSize] unsignedLongLongValue];
            if (size > 4096) return p;   // 太小的不是 dylib
        }
    }
    return nil;
}

+ (NSInteger)resolvedCount {
    NSInteger n = 0;
    for (NSDictionary *p in [self plugins]) {
        if ([self resolveDylibPathForFile:p[@"file"]]) n++;
    }
    return n;
}

@end
