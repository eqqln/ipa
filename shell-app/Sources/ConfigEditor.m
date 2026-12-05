//
//  ConfigEditor.m
//  插件 JSON 配置编辑器
//

#import "ConfigEditor.h"

@interface ConfigEditor ()
@property (nonatomic, strong) UITextView *textView;
@property (nonatomic, strong) NSDictionary *origin;
@property (nonatomic, copy) void (^onSave)(NSDictionary *json);
@end

@implementation ConfigEditor

+ (void)presentFrom:(UIViewController *)host
              title:(NSString *)title
               json:(NSDictionary *)json
             onSave:(void (^)(NSDictionary *))onSave {
    ConfigEditor *vc = [ConfigEditor new];
    vc.title = title ?: @"插件配置";
    vc.origin = json ?: @{};
    vc.onSave = onSave;

    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.modalPresentationStyle = UIModalPresentationPageSheet;
    [host presentViewController:nav animated:YES completion:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.97 alpha:1];

    self.navigationItem.leftBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"取消"
                                         style:UIBarButtonItemStylePlain
                                        target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem =
        [[UIBarButtonItem alloc] initWithTitle:@"保存"
                                         style:UIBarButtonItemStyleDone
                                        target:self action:@selector(save)];

    UILabel *tip = [[UILabel alloc] initWithFrame:CGRectMake(16, 88, self.view.bounds.size.width - 32, 40)];
    tip.text = @"编辑 JSON 后点「保存」。字段含义见插件说明，删掉的字段会回落到插件内置默认值。";
    tip.font = [UIFont systemFontOfSize:12];
    tip.textColor = [UIColor darkGrayColor];
    tip.numberOfLines = 0;
    tip.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.view addSubview:tip];

    CGFloat top = 130;
    self.textView = [[UITextView alloc] initWithFrame:CGRectMake(12, top,
        self.view.bounds.size.width - 24,
        self.view.bounds.size.height - top - 24)];
    self.textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.textView.font = [UIFont fontWithName:@"Menlo" size:13] ?: [UIFont systemFontOfSize:13];
    self.textView.backgroundColor = [UIColor whiteColor];
    self.textView.layer.cornerRadius = 8;
    self.textView.layer.borderWidth = 1;
    self.textView.layer.borderColor = [UIColor colorWithWhite:0.88 alpha:1].CGColor;
    self.textView.textContainerInset = UIEdgeInsetsMake(10, 8, 10, 8);
    self.textView.autocapitalizationType = UITextAutocapitalizationTypeNone;
    self.textView.autocorrectionType = UITextAutocorrectionTypeNo;
    self.textView.keyboardType = UIKeyboardTypeASCIICapable;
    [self.view addSubview:self.textView];

    NSData *d = [NSJSONSerialization dataWithJSONObject:self.origin
                                               options:NSJSONWritingPrettyPrinted
                                                 error:nil];
    self.textView.text = d ? [[NSString alloc] initWithData:d encoding:NSUTF8StringEncoding] : @"{}";
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)save {
    NSString *txt = self.textView.text ?: @"";
    NSData *d = [txt dataUsingEncoding:NSUTF8StringEncoding];
    NSError *err = nil;
    id obj = d ? [NSJSONSerialization JSONObjectWithData:d options:0 error:&err] : nil;

    if (![obj isKindOfClass:[NSDictionary class]]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"JSON 格式不对"
            message:(err.localizedDescription ?: @"顶层必须是 { } 对象")
            preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"继续编辑" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }

    if (self.onSave) self.onSave((NSDictionary *)obj);
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
