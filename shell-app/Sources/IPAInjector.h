//
//  IPAInjector.h
//  注入流程编排：解压 IPA -> 逐个复制插件 dylib -> 逐个注入 Mach-O -> 写配置 -> 重打包
//
#import <Foundation/Foundation.h>

@interface IPAInjector : NSObject

/**
 * 多插件注入（主入口）
 * @param ipaPath   用户选择的原始 IPA 路径
 * @param plugins   插件数组，每项：@{file, config, json(可选), name(可选)}
 * @param appKey    后台应用 AppKey
 * @param secret    后台应用 AppSecret
 * @param server    验证服务器地址
 * @param output    输出成品 IPA 路径
 * @param progress  进度回调（主线程展示）
 * @param error     错误
 * @return 成品 IPA 路径，失败返回 nil
 */
+ (NSString *)injectIPAAtPath:(NSString *)ipaPath
                      plugins:(NSArray<NSDictionary *> *)plugins
                       appKey:(NSString *)appKey
                      secret:(NSString *)secret
                       server:(NSString *)server
                       output:(NSString *)output
                     progress:(void (^)(NSString *step))progress
                        error:(NSError **)error;

/**
 * 单插件注入（兼容旧调用，等价于只注入 AuthGuard）
 */
+ (NSString *)injectIPAAtPath:(NSString *)ipaPath
                       appKey:(NSString *)appKey
                       secret:(NSString *)secret
                       server:(NSString *)server
                       output:(NSString *)output
                     progress:(void (^)(NSString *step))progress
                        error:(NSError **)error;

@end
