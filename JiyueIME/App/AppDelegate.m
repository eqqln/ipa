#import "AppDelegate.h"
#import "ViewController.h"
#import "IMEStore.h"
#import "IMEVoice.h"
#import <AVFoundation/AVFoundation.h>
#import <Speech/Speech.h>

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[UINavigationController alloc] initWithRootViewController:[ViewController new]];
    self.window.backgroundColor = [UIColor systemBackgroundColor];
    [self.window makeKeyAndVisible];
    // 在宿主 App 里一次性申请麦克风与语音识别授权：
    // 键盘扩展自己弹不出系统授权框，扩展会继承宿主 App 的授权结果
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [IMEVoiceRecorder requestPermissionsInHostApp];
    });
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
