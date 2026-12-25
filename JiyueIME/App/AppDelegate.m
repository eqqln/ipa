#import "AppDelegate.h"
#import "ViewController.h"
#import "IMEStore.h"
#import "IMEVoice.h"

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[UINavigationController alloc] initWithRootViewController:[ViewController new]];
    self.window.backgroundColor = [UIColor systemBackgroundColor];
    [self.window makeKeyAndVisible];
    return YES;
}

- (BOOL)application:(UIApplication *)application
            openURL:(NSURL *)url
            options:(NSDictionary<UIApplicationOpenURLOptionsKey, id> *)options {
    if ([[url.scheme lowercaseString] isEqualToString:@"jiyueime"]) {
        // 键盘把录音经剪贴板交过来：在 App 里跑系统语音识别，结果写回剪贴板并弹窗展示
        __weak typeof(self) weakSelf = self;
        [IMEVoiceBridge handleURL:url completion:^(NSString *text, NSString *errMsg) {
            NSString *msg = text.length ? text : (errMsg ?: @"没听清声音");
            UIAlertController *ac = [UIAlertController alertControllerWithTitle:(text.length ? @"语音识别完成，回键盘点「上屏」" : @"语音识别")
                                                                         message:msg
                                                                  preferredStyle:UIAlertControllerStyleAlert];
            [ac addAction:[UIAlertAction actionWithTitle:@"好的" style:UIAlertActionStyleDefault handler:nil]];
            [weakSelf.window.rootViewController presentViewController:ac animated:YES completion:nil];
        }];
        return YES;
    }
    return NO;
}

- (void)applicationWillTerminate:(UIApplication *)application {
    [[IMEStore shared] flush];
}

@end
