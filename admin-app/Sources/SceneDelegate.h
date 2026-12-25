//
//  SceneDelegate.h
//  iOS 26 SDK 强制 UIScene 生命周期：不接 Scene 会在启动瞬间被系统杀进程（闪退）
//
#import <UIKit/UIKit.h>

@interface SceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (strong, nonatomic) UIWindow *window;
@end
