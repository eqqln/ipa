//
//  PluginCatalog.h
//  壳 App 内置插件清单：7 个 dylib 的元信息、配置文件名与默认配置
//
#import <Foundation/Foundation.h>

@interface PluginCatalog : NSObject

/// 全部内置插件（有序）：key / name / desc / file / config / defaultJson
+ (NSArray<NSDictionary *> *)plugins;

/// 按 key 取插件元信息，没有返回 nil
+ (NSDictionary *)pluginForKey:(NSString *)key;

/// 解析 dylib 真实路径（多重兜底：Plugins/*.dylib → Plugins/*.dat → 根目录 → Plugins.zip 解压）
/// 找不到返回 nil
+ (NSString *)resolveDylibPathForFile:(NSString *)file;

/// 已解析到的插件数量（用于界面提示）
+ (NSInteger)resolvedCount;

@end
