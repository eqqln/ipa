//
//  ConfigEditor.h
//  插件 JSON 配置编辑器：一个可全屏编辑 JSON 的简单页面
//
#import <UIKit/UIKit.h>

@interface ConfigEditor : UIViewController

/**
 * 弹出配置编辑器
 * @param host    发起弹出的控制器
 * @param title   标题（插件名）
 * @param json    当前配置
 * @param onSave  保存回调（已校验为合法 JSON 字典）
 */
+ (void)presentFrom:(UIViewController *)host
              title:(NSString *)title
               json:(NSDictionary *)json
             onSave:(void (^)(NSDictionary *json))onSave;

@end
