#import "KeyboardViewController.h"
#import <objc/runtime.h>
#import <math.h>
#include <string.h>
#import "IMEEngine.h"
#import "IMEStore.h"
#import "IMESkin.h"
#import "IMEHandwriting.h"
#import "IMEVoice.h"
#import "IMEDiag.h"

static CGFloat const kBaseKeyboardHeight = 300.0;
static CGFloat const kTopBarHeight = 38.0;
static CGFloat const kCandidateHeight = 46.0;
static CGFloat const kModeBarHeight = 30.0;

static CGFloat const kSkinStripHeight = 42.0;

typedef NS_ENUM(NSInteger, IMEKeyboardMode) {
    IMEKeyboardModeChinese9 = 0,
    IMEKeyboardModeChinese26,
    IMEKeyboardModeEnglish26,
    IMEKeyboardModeHandwriting,
    IMEKeyboardModeVoice,
    IMEKeyboardModeNumbers,
    IMEKeyboardModeSymbols,
    IMEKeyboardModeNumeric9
};

typedef NS_ENUM(NSInteger, IMECandidateSource) {
    IMECandidateSourceNone = 0,
    IMECandidateSourcePinyin,
    IMECandidateSourceHandwriting
};


/* 符号分类全集：每类第一屏 29 个（第 30 键固定为删除），其余进「更多符号」全屏面板。
   分类：常用 / 英文 / 中文括号 / 数学 / 箭头 / 序号 / 圈号罗马 / 货币 / 单位 / 图形 / 分数 / 拼音 / 字母 / 希腊 */
static NSArray<NSDictionary *> *imeSymbolCategories(void) {
    static NSArray<NSDictionary *> *cats = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cats = @[
        @{@"name": @"常用", @"items": @[@"，", @"。", @"！", @"？", @"、", @"；", @"：", @"“", @"”", @"‘", @"’", @"（", @"）", @"【", @"】", @"《", @"》", @"—", @"…", @"·", @"～", @"／", @"＼", @"￥", @"＄", @"＃", @"＠", @"＆", @"＊", @"＋", @"－", @"×", @"÷", @"＝"]},
        @{@"name": @"英文", @"items": @[@"/", @"\\", @"~", @"^", @"_", @"|", @"`", @"!", @"@", @"#", @"$", @"%", @"&", @"*", @"(", @")", @"-", @"+", @"=", @"[", @"]", @"{", @"}", @";", @":", @"'", @"\"", @",", @".", @"<", @">", @"?"]},
        @{@"name": @"中文括号", @"items": @[@"“", @"”", @"‘", @"’", @"（", @"）", @"【", @"】", @"《", @"》", @"「", @"」", @"『", @"』", @"〈", @"〉", @"〔", @"〕", @"〖", @"〗", @"〘", @"〙", @"〚", @"〛", @"﹁", @"﹂", @"＂", @"＇", @"［", @"］", @"｛", @"｝", @"﹙", @"﹚"]},
        @{@"name": @"数学", @"items": @[@"+", @"−", @"×", @"÷", @"=", @"≠", @"≈", @"±", @"∓", @"<", @">", @"≤", @"≥", @"∞", @"√", @"∛", @"∜", @"∑", @"∏", @"∫", @"∮", @"∂", @"∆", @"∇", @"∈", @"∉", @"⊂", @"⊃", @"∪", @"∩", @"∧", @"∨", @"¬", @"⊥", @"∥", @"∠", @"∟", @"⊙"]},
        @{@"name": @"箭头", @"items": @[@"←", @"↑", @"→", @"↓", @"↔", @"↕", @"↖", @"↗", @"↘", @"↙", @"⇐", @"⇑", @"⇒", @"⇓", @"⇔", @"⇕", @"↺", @"↻", @"⟲", @"⟳", @"⤴", @"⤵", @"↩", @"↪", @"⬅", @"⬆", @"⬇", @"➡", @"➤", @"➔", @"➜", @"➝", @"➞", @"➟", @"➠", @"➢", @"➣"]},
        @{@"name": @"序号", @"items": @[@"①", @"②", @"③", @"④", @"⑤", @"⑥", @"⑦", @"⑧", @"⑨", @"⑩", @"⑪", @"⑫", @"⑬", @"⑭", @"⑮", @"⑯", @"⑰", @"⑱", @"⑲", @"⑳", @"❶", @"❷", @"❸", @"❹", @"❺", @"❻", @"❼", @"❽", @"❾", @"❿", @"⓫", @"⓬", @"⓭", @"⓮", @"⓯", @"⓰", @"⓱", @"⓲", @"⓳", @"⓴"]},
        @{@"name": @"圈号罗马", @"items": @[@"Ⅰ", @"Ⅱ", @"Ⅲ", @"Ⅳ", @"Ⅴ", @"Ⅵ", @"Ⅶ", @"Ⅷ", @"Ⅸ", @"Ⅹ", @"Ⅺ", @"Ⅻ", @"ⅰ", @"ⅱ", @"ⅲ", @"ⅳ", @"ⅴ", @"ⅵ", @"ⅶ", @"ⅷ", @"ⅸ", @"ⅹ", @"⒈", @"⒉", @"⒊", @"⒋", @"⒌", @"⒍", @"⒎", @"⒏", @"⒐", @"⒑", @"⒒", @"⒓", @"⒔", @"⒕", @"⒖", @"⒗", @"⒘", @"⒙", @"⒚", @"⒛"]},
        @{@"name": @"货币", @"items": @[@"￥", @"＄", @"€", @"£", @"¥", @"₩", @"₽", @"₹", @"₺", @"₴", @"₦", @"₱", @"₡", @"₪", @"₫", @"₭", @"₮", @"₲", @"₵", @"₸", @"¢", @"₿", @"﷼", @"元", @"角", @"分", @"圆", @"₣", @"₤", @"₧", @"₯", @"₰", @"₶"]},
        @{@"name": @"单位", @"items": @[@"℃", @"℉", @"°", @"′", @"″", @"‰", @"‱", @"№", @"℡", @"Ω", @"Å", @"µ", @"㎎", @"㎏", @"㎜", @"㎝", @"㎞", @"㎡", @"㎥", @"㏄", @"㏎", @"㏒", @"㏑", @"㎀", @"㎁", @"㎂", @"㎃", @"㎄", @"㎈", @"㎉", @"㎐", @"㎑", @"㎒", @"㎓", @"㎔"]},
        @{@"name": @"图形", @"items": @[@"★", @"☆", @"♠", @"♣", @"♥", @"♦", @"♤", @"♡", @"♢", @"♧", @"♪", @"♫", @"♩", @"♬", @"☀", @"☁", @"☂", @"☃", @"☎", @"☏", @"✉", @"✏", @"✒", @"✔", @"✘", @"✓", @"✗", @"✚", @"✖", @"✞", @"✟", @"☑", @"☒", @"※", @"§", @"¶", @"†", @"‡", @"•", @"‥"]},
        @{@"name": @"分数", @"items": @[@"½", @"⅓", @"⅔", @"¼", @"¾", @"⅕", @"⅖", @"⅗", @"⅘", @"⅙", @"⅚", @"⅛", @"⅜", @"⅝", @"⅞", @"⅐", @"⅑", @"⅒", @"⁰", @"¹", @"²", @"³", @"⁴", @"⁵", @"⁶", @"⁷", @"⁸", @"⁹", @"⁺", @"⁻", @"⁼", @"⁽", @"⁾", @"ⁿ", @"₀", @"₁", @"₂", @"₃", @"₄", @"₅", @"₆", @"₇", @"₈", @"₉"]},
        @{@"name": @"拼音", @"items": @[@"ā", @"á", @"ǎ", @"à", @"ē", @"é", @"ě", @"è", @"ī", @"í", @"ǐ", @"ì", @"ō", @"ó", @"ǒ", @"ò", @"ū", @"ú", @"ǔ", @"ù", @"ǖ", @"ǘ", @"ǚ", @"ǜ", @"ü", @"ê", @"ñ", @"ç", @"ß", @"æ", @"œ"]},
        @{@"name": @"字母", @"items": @[@"A", @"B", @"C", @"D", @"E", @"F", @"G", @"H", @"I", @"J", @"K", @"L", @"M", @"N", @"O", @"P", @"Q", @"R", @"S", @"T", @"U", @"V", @"W", @"X", @"Y", @"Z", @"a", @"b", @"c", @"d", @"e", @"f", @"g", @"h", @"i", @"j", @"k", @"l", @"m", @"n", @"o", @"p", @"q", @"r", @"s", @"t", @"u", @"v", @"w", @"x", @"y", @"z", @"0", @"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8", @"9"]},
        @{@"name": @"希腊", @"items": @[@"α", @"β", @"γ", @"δ", @"ε", @"ζ", @"η", @"θ", @"ι", @"κ", @"λ", @"μ", @"ν", @"ξ", @"ο", @"π", @"ρ", @"σ", @"τ", @"υ", @"φ", @"χ", @"ψ", @"ω", @"Γ", @"Δ", @"Θ", @"Λ", @"Ξ", @"Π", @"Σ", @"Φ", @"Ψ", @"Ω"]},
        ];
    });
    return cats;
}

@interface KeyboardViewController () <UIGestureRecognizerDelegate, UITextFieldDelegate>
@property (nonatomic, assign) IMEKeyboardMode mode;
@property (nonatomic, assign) IMECandidateSource candidateSource;
@property (nonatomic, copy) NSString *composing;
@property (nonatomic, assign) BOOL shiftOn;
@property (nonatomic, strong) NSArray<NSString *> *candidates;
@property (nonatomic, strong) NSArray<NSString *> *predictions;
@property (nonatomic, strong) UIScrollView *topScroll;
@property (nonatomic, strong) UIScrollView *sentenceScroll;
@property (nonatomic, strong) UIScrollView *candidateScroll;
@property (nonatomic, strong) NSArray<NSString *> *sentenceCandidates;
@property (nonatomic, assign) CGFloat sentenceBarHeight;
@property (nonatomic, strong) UIView *modeBar;
@property (nonatomic, strong) UIView *skinStrip;
@property (nonatomic, strong) UIView *keysContainer;
@property (nonatomic, strong) UIView *contentBg;
@property (nonatomic, strong) UIView *panelBg;
@property (nonatomic, strong) NSLayoutConstraint *heightConstraint;
@property (nonatomic, strong) UIButton *nextKeyboardButton;
@property (nonatomic, strong) IMEHandwritingView *handwritingView;
@property (nonatomic, strong) UILabel *voiceStatusLabel;
@property (nonatomic, strong) UILabel *voiceTextLabel;
@property (nonatomic, strong) UIButton *voiceToggleButton;
@property (nonatomic, strong) UIButton *voiceCommitButton;
@property (nonatomic, copy) NSString *voiceText;
@property (nonatomic, assign) BOOL voiceRecording;
@property (nonatomic, assign) CGFloat keyGap;
@property (nonatomic, assign) CGFloat keySide;
@property (nonatomic, assign) CGFloat topBarHeight;
@property (nonatomic, assign) CGFloat candidateHeight;
@property (nonatomic, assign) CGFloat modeBarHeight;
@property (nonatomic, assign) CGFloat sidePad;
@property (nonatomic, assign) BOOL skinPickerOpen;
@property (nonatomic, assign) NSInteger selectedCandidateIndex;
@property (nonatomic, assign) BOOL abcSelectMode;
@property (nonatomic, assign) IMEKeyboardMode lastChineseMode;
@property (nonatomic, assign) BOOL layingOut;
@property (nonatomic, assign) BOOL viewWillAppearCalled;
@property (nonatomic, assign) CGSize lastLayoutSize;
@property (nonatomic, assign) CGFloat lastInnerWidth;
@property (nonatomic, assign) NSInteger lastHandMode;
@property (nonatomic, assign) BOOL candidatesExpanded;
@property (nonatomic, strong) UIView *expandPanel;
@property (nonatomic, strong) NSMutableArray<NSString *> *editingPhrases;
@property (nonatomic, strong) UIView *phraseEditorBar;
@property (nonatomic, assign) BOOL phraseEditMode;
@property (nonatomic, assign) NSInteger editingPhraseIndex;
@property (nonatomic, assign) CGFloat panStartHeight;
@property (nonatomic, assign) BOOL panActive;
@property (nonatomic, strong) NSTimer *deleteRepeatTimer;
@property (nonatomic, assign) BOOL deleteDidRepeat;
@property (nonatomic, assign) NSInteger deleteHoldingTag;
@property (nonatomic, strong) NSMutableString *recentChinese;
@property (nonatomic, strong) NSMutableString *recentPinyin;
@property (nonatomic, strong) NSDate *recentCommitTime;
@property (nonatomic, assign) NSInteger modeHoldToken;
@property (nonatomic, assign) BOOL modeHoldConfirmed;
@property (nonatomic, copy) NSString *pinyinChoice;
@property (nonatomic, strong) NSArray<NSString *> *pinyinOptions;
@property (nonatomic, assign) NSInteger syllablePickIndex;
@property (nonatomic, strong) NSArray<NSString *> *syllablePickKeys;
@property (nonatomic, strong) NSArray<NSString *> *syllablePickPinyin;
@property (nonatomic, assign) NSInteger modePendingIndex;
// 九键右侧「数字」键二次确认（防误触）：第一次点亮提示，2.2 秒内再点一次才进数字面板
@property (nonatomic, assign) NSInteger numberPendingToken;
@property (nonatomic, weak) UIButton *numberPendingButton;
@property (nonatomic, assign) BOOL numberConfirmed;
@property (nonatomic, strong) UIView *modeToast;
@property (nonatomic, assign) NSInteger symbolCategoryIndex;
@property (nonatomic, strong) UIView *symbolPanel;
@property (nonatomic, strong) UIView *t9LetterPanel;
@property (nonatomic, strong) NSTimer *voicePollTimer;
@property (nonatomic, assign) BOOL syllableChipsOpen;
@end

@implementation KeyboardViewController

- (void)viewDidLoad {
    @try {
        [super viewDidLoad];
        [[IMEDiag shared] logEvent:@"kb_viewDidLoad" info:nil];
        [self buildKeyboardUI];
        // 手写模板在后台建，建好后自动重跑一次识别（用户已经写的笔画不会丢）
        __weak typeof(self) weakHW = self;
        [[NSNotificationCenter defaultCenter] addObserverForName:[IMEHandwritingRecognizer readyNotificationName]
                                                          object:nil
                                                           queue:[NSOperationQueue mainQueue]
                                                      usingBlock:^(NSNotification *note) {
            KeyboardViewController *ss = weakHW;
            if (!ss) return;
            if (ss.mode == IMEKeyboardModeHandwriting && ss.handwritingView.characterStrokes.count > 0) {
                [ss handwritingChanged];
            }
        }];
        [[IMEDiag shared] logEvent:@"kb_UIReady" info:@{@"full_access": self.hasFullAccess ? @YES : @NO}];
        [[IMEDiag shared] report:@"kb_boot" role:@"keyboard"
                           extra:@{@"has_full_access": self.hasFullAccess ? @YES : @NO,
                                   @"needs_switch_key": self.needsInputModeSwitchKey ? @YES : @NO}
                      synchronous:NO];
    } @catch (NSException *e) {
        [[IMEDiag shared] logEvent:@"kb_exception" info:@{@"reason": e.reason ?: @""}];
        [[IMEDiag shared] report:@"kb_exception" role:@"keyboard"
                           extra:@{@"exception": e.reason ?: @"", @"name": e.name ?: @""}
                      synchronous:YES];
        NSLog(@"[JiyueIME] 键盘初始化异常：%@", e.reason);
        [self installFallbackUI];
    }
}

- (void)buildKeyboardUI {
    self.mode = IMEKeyboardModeChinese9;
    self.candidateSource = IMECandidateSourceNone;
    self.composing = @"";
    self.shiftOn = NO;
    self.candidates = @[];
    self.predictions = @[];
    self.voiceText = @"";
    self.voiceRecording = NO;
    self.skinPickerOpen = NO;
    self.topBarHeight = kTopBarHeight;
    self.candidateHeight = kCandidateHeight;
    self.modeBarHeight = kModeBarHeight;
    self.sentenceBarHeight = 34.0;
    self.sidePad = 0;
    self.selectedCandidateIndex = 0;
    self.abcSelectMode = NO;
    self.modeHoldToken = 0;
    self.modeHoldConfirmed = NO;
    self.modePendingIndex = -1;
    self.numberPendingToken = 0;
    self.numberConfirmed = NO;
    self.syllablePickIndex = -1;
    self.syllablePickKeys = @[];
    self.syllablePickPinyin = @[];
    self.symbolCategoryIndex = 0;
    self.syllableChipsOpen = NO;

    self.view.backgroundColor = [UIColor clearColor];
    self.view.clipsToBounds = NO;
    self.view.layer.cornerRadius = 0.0;
    // iOS 26 可用键盘架构：根视图 self.view 不挂高度约束、不碰 self.view.superview；
    // 999 高度约束挂在铺满根视图的子容器 contentBg 上，让系统 1000 容器约束优先决策，
    // 系统收回虚高后根容器自动落到目标高度，毛玻璃背板同步缩回，不再出现满屏灰片
    self.lastInnerWidth = -1;
    self.lastHandMode = -1;
    self.candidatesExpanded = NO;

    self.contentBg = [[UIView alloc] initWithFrame:CGRectZero];
    self.contentBg.translatesAutoresizingMaskIntoConstraints = NO;
    self.contentBg.backgroundColor = [UIColor clearColor];
    [self.view addSubview:self.contentBg];
    [NSLayoutConstraint activateConstraints:@[
        [self.contentBg.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.contentBg.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [self.contentBg.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [self.contentBg.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor]
    ]];
    self.heightConstraint = [self.contentBg.heightAnchor constraintEqualToConstant:[self desiredKeyboardHeight]];
    self.heightConstraint.priority = (UILayoutPriority)999;
    self.heightConstraint.active = YES;

    self.panelBg = [[UIView alloc] initWithFrame:CGRectZero];
    self.panelBg.layer.cornerRadius = 18.0;
    self.panelBg.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    self.panelBg.clipsToBounds = YES;
    [self.view addSubview:self.panelBg];

    self.topScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.topScroll.showsHorizontalScrollIndicator = NO;
    self.topScroll.clipsToBounds = YES;
    [self.view addSubview:self.topScroll];
    self.recentChinese = [NSMutableString string];
    self.recentPinyin = [NSMutableString string];
    self.recentCommitTime = [NSDate date];

    self.sentenceScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.sentenceScroll.showsHorizontalScrollIndicator = NO;
    self.sentenceScroll.clipsToBounds = YES;
    [self.view addSubview:self.sentenceScroll];

    self.candidateScroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.candidateScroll.showsHorizontalScrollIndicator = NO;
    self.candidateScroll.clipsToBounds = YES;
    [self.view addSubview:self.candidateScroll];

    UISwipeGestureRecognizer *swipeL = [[UISwipeGestureRecognizer alloc] initWithTarget:self
                                                                                action:@selector(handleCandidateSwipe:)];
    swipeL.direction = UISwipeGestureRecognizerDirectionLeft;
    [self.candidateScroll addGestureRecognizer:swipeL];
    UISwipeGestureRecognizer *swipeR = [[UISwipeGestureRecognizer alloc] initWithTarget:self
                                                                                action:@selector(handleCandidateSwipe:)];
    swipeR.direction = UISwipeGestureRecognizerDirectionRight;
    [self.candidateScroll addGestureRecognizer:swipeR];

    UIView *sep = [[UIView alloc] initWithFrame:CGRectZero];
    sep.tag = 991;
    [self.view addSubview:sep];

    self.modeBar = [[UIView alloc] initWithFrame:CGRectZero];
    self.modeBar.clipsToBounds = YES;
    [self.view addSubview:self.modeBar];

    self.skinStrip = [[UIView alloc] initWithFrame:CGRectZero];
    self.skinStrip.hidden = YES;
    self.skinStrip.clipsToBounds = YES;
    [self.view addSubview:self.skinStrip];

    self.keysContainer = [[UIView alloc] initWithFrame:CGRectZero];
    self.keysContainer.clipsToBounds = YES;
    [self.view addSubview:self.keysContainer];

    __weak typeof(self) weak = self;
    self.handwritingView = [[IMEHandwritingView alloc] initWithFrame:CGRectZero];
    self.handwritingView.onStrokesChanged = ^{ [weak handwritingChanged]; };
    // 键盘一加载就在后台把 4200 个手写字形模板建好，切到手写写第一笔不用等
    [[IMEHandwritingRecognizer shared] warmUp];

    // 顶栏 / 整句栏 / 候选栏三行都能上下滑调高度，双击顶栏复位
    for (UIView *bar in @[self.topScroll, self.sentenceScroll, self.candidateScroll]) {
        UIPanGestureRecognizer *heightPan = [[UIPanGestureRecognizer alloc] initWithTarget:self
                                                                                    action:@selector(handleHeightPan:)];
        heightPan.delegate = self;
        heightPan.cancelsTouchesInView = NO;
        [bar addGestureRecognizer:heightPan];
        if (bar != self.candidateScroll) {
            UITapGestureRecognizer *heightReset = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                                          action:@selector(resetKeyboardHeight)];
            heightReset.numberOfTapsRequired = 2;
            [bar addGestureRecognizer:heightReset];
        }
    }

    [self applySkin];
    [self reloadCandidates];
}

- (void)installFallbackUI {
    for (UIView *v in self.view.subviews) [v removeFromSuperview];
    self.view.backgroundColor = [UIColor clearColor];
    CGFloat W = self.view.bounds.size.width > 0 ? self.view.bounds.size.width : 320.0;
    CGFloat H = 260.0;
    if (self.heightConstraint) self.heightConstraint.constant = H;
    self.panelBg.backgroundColor = [UIColor systemGroupedBackgroundColor];
    self.panelBg.frame = CGRectMake(0, 0, W, H);
    [self.view addSubview:self.panelBg];

    UILabel *lab = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, W - 24, 28)];
    lab.text = @"极跃输入法 · 安全模式";
    lab.font = [UIFont boldSystemFontOfSize:14];
    lab.textColor = [UIColor labelColor];
    [self.view addSubview:lab];

    NSArray *titles = @[@"切换", @"空格", @"删除", @"回车"];
    CGFloat gap = 6, side = 8;
    CGFloat bw = (W - 2 * side - 3 * gap) / 4.0;
    CGFloat by = 60.0;
    for (NSInteger i = 0; i < titles.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(side + i * (bw + gap), by, bw, 44);
        b.backgroundColor = [UIColor whiteColor];
        b.layer.cornerRadius = 6;
        b.tag = 9000 + i;
        [b setTitle:titles[i] forState:UIControlStateNormal];
        if (i == 0) {
            [b addTarget:self action:@selector(handleInputModeListFromView:withEvent:) forControlEvents:UIControlEventAllTouchEvents];
        } else {
            [b addTarget:self action:@selector(fallbackKey:) forControlEvents:UIControlEventTouchUpInside];
        }
        [self.view addSubview:b];
    }
    self.layingOut = YES;
}

- (void)fallbackKey:(UIButton *)sender {
    switch (sender.tag) {
        case 9001:
            if (self.phraseEditMode) [self appendPhraseEditText:@" "];
            else [self.textDocumentProxy insertText:@" "];
            break;
        case 9002:
            if (self.phraseEditMode) [self doBackspace];
            else [self.textDocumentProxy deleteBackward];
            break;
        case 9003:
            if (self.phraseEditMode) [self finishPhraseEdit];
            else [self.textDocumentProxy insertText:@"\n"];
            break;
        default: break;
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [self layoutAll];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self.heightConstraint && self.heightConstraint.active) {
            self.heightConstraint.constant = [self desiredKeyboardHeight];
        }
        [self layoutAll];
    });
}

- (void)applySkin {
    IMESkin *sk = [IMESkin shared];
    self.view.backgroundColor = [UIColor clearColor];
    self.contentBg.backgroundColor = [UIColor clearColor];
    self.panelBg.backgroundColor = sk.keyboardBg;
    self.topScroll.backgroundColor = sk.barBg;
    self.sentenceScroll.backgroundColor = sk.keyboardBg;
    self.candidateScroll.backgroundColor = sk.barBg;
    self.modeBar.backgroundColor = sk.specialKeyBg;
    self.skinStrip.backgroundColor = sk.barBg;
    [self.view viewWithTag:991].backgroundColor = sk.separator;
    self.handwritingView.backgroundColor = sk.barBg;
    [self rebuildAllForCurrentState];
}

/* 仅重建依赖尺寸/模式的内容，不碰颜色，避免 layoutSubviews 里递归触发布局 */
- (void)rebuildAllForCurrentState {
    [self layoutTopBar];
    [self layoutSentenceBar];
    [self layoutCandidateBar];
    [self rebuildModeBar];
    [self rebuildSkinStrip];
    [self rebuildKeys];
}

#pragma mark - 键盘高度：999 约束挂子容器，根视图与系统宿主容器零干涉

- (BOOL)isLandscapeKeyboard {
    if (@available(iOS 13.0, *)) {
        UIWindowScene *ws = self.view.window.windowScene;
        if (ws && ws.interfaceOrientation != UIInterfaceOrientationUnknown) {
            return UIInterfaceOrientationIsLandscape(ws.interfaceOrientation);
        }
    }
    return NO;
}

- (CGFloat)desiredKeyboardHeight {
    CGSize scr = [UIScreen mainScreen].bounds.size;
    CGFloat devShort = MIN(scr.width, scr.height);
    if (devShort <= 0) devShort = 390.0;
    BOOL landscape = [self isLandscapeKeyboard];
    BOOL compact = devShort < 370.0;
    BOOL wide = devShort > 430.0;
    BOOL tablet = devShort >= 600.0;
    CGFloat base;
    if (tablet) base = landscape ? 240.0 : 310.0;
    else if (compact) base = landscape ? 190.0 : 256.0;
    else if (wide) base = landscape ? 210.0 : 300.0;
    else base = landscape ? 200.0 : 286.0;
    // 手写模式额外加高，画布不再又小又矮；整句预选栏单独占一行，不挤压键面
    if (self.mode == IMEKeyboardModeHandwriting) base += landscape ? 44.0 : 68.0;
    base += self.sentenceBarHeight;
    return MAX(180.0, MIN(520.0, base + [IMEStore shared].keyboardHeightOffset));
}

#pragma mark - 自定义高度（顶栏上下滑）

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if (![gestureRecognizer isKindOfClass:[UIPanGestureRecognizer class]]) return YES;
    UIPanGestureRecognizer *pan = (UIPanGestureRecognizer *)gestureRecognizer;
    CGPoint v = [pan velocityInView:self.view];
    return fabs(v.y) > fabs(v.x) * 1.2 && fabs(v.y) > 20.0;
}

- (void)handleHeightPan:(UIPanGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan) {
        self.panStartHeight = self.heightConstraint.constant;
        self.panActive = YES;
        return;
    }
    if (g.state == UIGestureRecognizerStateChanged) {
        CGFloat dy = [g translationInView:self.view].y;
        CGFloat base = [self desiredKeyboardHeight] - [IMEStore shared].keyboardHeightOffset;
        CGFloat newH = MIN(base + 160.0, MAX(MAX(180.0, base - 70.0), self.panStartHeight - dy));
        [IMEStore shared].keyboardHeightOffset = newH - base;
        if (self.heightConstraint) self.heightConstraint.constant = newH;
        [self showHeightHUD:newH];
        // 强制 layoutAll 重算键面高度：仅 setNeedsLayout 时 lastLayoutSize 不变，
        // rebuildKeys 不执行，约束改了按键却维持旧高度，看起来像「调高度失效」
        self.lastLayoutSize = CGSizeZero;
        [self.view setNeedsLayout];
        [self.view layoutIfNeeded];
        return;
    }
    if (g.state == UIGestureRecognizerStateEnded || g.state == UIGestureRecognizerStateCancelled) {
        [[IMEStore shared] flush];
        [self hideHeightHUD];
        self.panActive = NO;
    }
}

- (void)resetKeyboardHeight {
    [IMEStore shared].keyboardHeightOffset = 0;
    if (self.heightConstraint) self.heightConstraint.constant = [self desiredKeyboardHeight];
    [self showHeightHUD:self.heightConstraint.constant];
    self.lastLayoutSize = CGSizeZero;
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
    [[IMEStore shared] flush];
}

- (void)showHeightHUD:(CGFloat)h {
    UILabel *hud = (UILabel *)[self.view viewWithTag:1999];
    if (!hud) {
        hud = [[UILabel alloc] initWithFrame:CGRectZero];
        hud.tag = 1999;
        hud.font = [UIFont boldSystemFontOfSize:15];
        hud.textColor = [UIColor whiteColor];
        hud.backgroundColor = [[UIColor blackColor] colorWithAlphaComponent:0.72];
        hud.layer.cornerRadius = 10;
        hud.textAlignment = NSTextAlignmentCenter;
        [self.view addSubview:hud];
    }
    hud.text = [NSString stringWithFormat:@"键盘高度 %.0f pt", h];
    hud.frame = CGRectMake((self.view.bounds.size.width - 160) / 2, 6, 160, 30);
    hud.hidden = NO;
}

- (void)hideHeightHUD {
    UILabel *hud = (UILabel *)[self.view viewWithTag:1999];
    hud.hidden = YES;
}

#pragma mark - 单手模式（顶栏「单手」按钮循环切换）

- (void)cycleHandMode {
    IMEStore *st = [IMEStore shared];
    st.handMode = (st.handMode + 1) % 3;
    [st flush];
    [self hideExpandedCandidates];
    // 立即重排并重建键面，避免要切走再回来才刷新
    [self layoutAll];
    [self rebuildAllForCurrentState];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.view setNeedsLayout];
    [self pollVoiceHandoffResult];
    [self startVoicePollIfNeeded];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    CGFloat viewH = self.view.bounds.size.height;
    CGFloat targetH = [self desiredKeyboardHeight];
    [[IMEDiag shared] report:@"kb_height_final" role:@"keyboard"
                       extra:@{@"view_h": @(viewH), @"target_h": @(targetH),
                               @"oy": @(MAX(0.0, viewH - targetH)),
                               @"width": @(self.view.bounds.size.width)}
                  synchronous:NO];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    [self layoutAll];
}

- (void)layoutAll {
    if (self.layingOut || !self.topScroll) return;
    self.layingOut = YES;
    @try {
        CGSize cs = self.view.bounds.size;
        CGFloat W = cs.width > 1.0 ? cs.width : [UIScreen mainScreen].bounds.size.width;
        if (W <= 0) W = 320.0;
        BOOL landscape = [self isLandscapeKeyboard];
        BOOL compact = W < 370.0;
        BOOL wide = W > 430.0;
        BOOL tablet = W >= 600.0;

        if (landscape) {
            self.topBarHeight = 32.0;
            self.candidateHeight = 38.0;
            self.modeBarHeight = 26.0;
            self.keyGap = compact ? 2.0 : 4.0;
            self.keySide = compact ? 2.0 : 4.0;
        } else {
            self.topBarHeight = compact ? 34.0 : kTopBarHeight;
            self.candidateHeight = compact ? 42.0 : kCandidateHeight;
            self.modeBarHeight = compact ? 28.0 : kModeBarHeight;
            self.keyGap = compact ? 2.5 : (wide ? 6.0 : 4.5);
            self.keySide = 2.0;
        }
        self.sentenceBarHeight = landscape ? 30.0 : (compact ? 30.0 : 34.0);
        NSInteger hand = [IMEStore shared].handMode;
        CGFloat handInset = (hand == 1 || hand == 2) ? MIN(76.0, W * 0.22) : 0.0;
        CGFloat panelX = (hand == 2) ? handInset : 0.0;
        CGFloat panelW = MAX(160.0, W - handInset);
        // 左右预留约 4.6mm（sidePad 11pt + keySide 2pt = 13pt），九键最左列不再贴屏幕边缘
        CGFloat edgePad = MIN(11.0, panelW * 0.035);
        self.sidePad = tablet ? MAX(24.0, (panelW - 560.0) / 2.0) : edgePad;
        CGFloat innerW = MAX(120.0, panelW - 2.0 * self.sidePad);
        CGFloat topW = MAX(80.0, innerW - 96.0); // 给右侧高度拖拽提示留位，不遮挡联想词

        // 键面高度锁死在目标值，不要任何灰色过渡条，
        // 系统容器给虚高时整体贴底，键面绝不跟着膨胀
        CGFloat targetH = [self desiredKeyboardHeight];
        CGFloat H = self.view.bounds.size.height;
        CGFloat oy = MAX(0.0, H - targetH);
        CGFloat topGray = 0.0;
        CGFloat bodyH = MAX(120.0, targetH - topGray);
        CGFloat bodyY = oy + topGray;
        CGFloat y1 = self.topBarHeight;
        CGFloat y2 = y1 + self.sentenceBarHeight;
        CGFloat y3 = y2 + self.candidateHeight;
        CGFloat y4 = y3 + 1.0;
        CGFloat y5 = y4 + self.modeBarHeight;
        CGFloat ky = y5 + (self.skinPickerOpen ? kSkinStripHeight : 0);

        self.panelBg.frame = CGRectMake(panelX, bodyY, panelW, bodyH);
        self.topScroll.frame = CGRectMake(panelX + self.sidePad, bodyY, topW, self.topBarHeight);
        self.sentenceScroll.frame = CGRectMake(panelX + self.sidePad, bodyY + y1, innerW, self.sentenceBarHeight);
        self.candidateScroll.frame = CGRectMake(panelX + self.sidePad, bodyY + y2, innerW, self.candidateHeight);
        [self.view viewWithTag:991].frame = CGRectMake(panelX + self.sidePad, bodyY + y3, innerW, 1.0);
        self.modeBar.frame = CGRectMake(panelX + self.sidePad, bodyY + y4, innerW, self.modeBarHeight);
        self.keysContainer.frame = CGRectMake(panelX + self.sidePad, bodyY + ky, innerW, MAX(40.0, bodyH - ky));
        self.skinStrip.frame = CGRectMake(panelX + self.sidePad, bodyY + y5, innerW, kSkinStripHeight);
        self.skinStrip.hidden = !self.skinPickerOpen;

        UILabel *dragHint = (UILabel *)[self.view viewWithTag:1998];
        if (!dragHint) {
            dragHint = [[UILabel alloc] initWithFrame:CGRectZero];
            dragHint.tag = 1998;
            dragHint.text = @"↕ 上下滑调高度";
            dragHint.font = [UIFont systemFontOfSize:10];
            dragHint.textColor = [UIColor colorWithRed:0.55 green:0.58 blue:0.63 alpha:1.0];
            dragHint.userInteractionEnabled = NO;
            [self.view addSubview:dragHint];
        }
        dragHint.frame = CGRectMake(panelX + self.sidePad + innerW - 92, bodyY, 88, self.topBarHeight);

        CGSize nowSize = self.view.bounds.size;
        if (!CGSizeEqualToSize(self.lastLayoutSize, nowSize)
            || fabs(self.lastInnerWidth - innerW) > 0.5
            || self.lastHandMode != hand) {
            self.lastLayoutSize = nowSize;
            self.lastInnerWidth = innerW;
            self.lastHandMode = hand;
            [self rebuildAllForCurrentState];
        }
    } @catch (NSException *e) {
        [[IMEDiag shared] logEvent:@"kb_layout_exception" info:@{@"reason": e.reason ?: @""}];
        [[IMEDiag shared] report:@"kb_layout_exception" role:@"keyboard"
                           extra:@{@"exception": e.reason ?: @""} synchronous:NO];
        NSLog(@"[JiyueIME] 布局异常：%@", e.reason);
    } @finally {
        self.layingOut = NO;
    }
}

#pragma mark - 皮肤

- (void)rebuildSkinStrip {
    for (UIView *v in self.skinStrip.subviews) [v removeFromSuperview];
    NSArray *skins = [IMESkin allSkins];
    CGFloat W = self.skinStrip.bounds.size.width;
    if (W <= 0) return;
    CGFloat gap = 5, side = 8;
    CGFloat bw = (W - 2 * side - (skins.count - 1) * gap) / skins.count;
    for (NSInteger i = 0; i < skins.count; i++) {
        NSDictionary *s = skins[i];
        BOOL active = (i == [IMESkin shared].index);
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(side + i * (bw + gap), 4, bw, 34);
        [b setTitle:s[@"name"] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:(W < 370 ? 10.5 : 12) weight:active ? UIFontWeightSemibold : UIFontWeightRegular];
        [b setTitleColor:active ? [UIColor whiteColor] : s[@"text"] forState:UIControlStateNormal];
        b.backgroundColor = active ? s[@"accent"] : [UIColor whiteColor];
        b.layer.cornerRadius = 6;
        b.layer.borderWidth = active ? 0 : 1;
        b.layer.borderColor = [s[@"sep"] CGColor];
        b.tag = 4000 + i;
        [b addTarget:self action:@selector(tapSkin:) forControlEvents:UIControlEventTouchUpInside];
        [self.skinStrip addSubview:b];
    }
}

- (void)tapSkin:(UIButton *)sender {
    [[IMESkin shared] setIndex:sender.tag - 4000];
    [[IMEStore shared] flush];
    self.skinPickerOpen = NO;
    [self layoutAll];
    [self applySkin];
}

#pragma mark - 模式切换

- (void)setMode:(IMEKeyboardMode)mode {
    [self cancelNumberConfirm];
    [self hideModeToast];
    [self hideExpandedCandidates];
    [self hideAllSymbolsPanel];
    [self hideT9LetterPanel];
    self.syllableChipsOpen = NO;
    if (mode == IMEKeyboardModeHandwriting || mode == IMEKeyboardModeVoice) {
        [self cancelVoice];
    }
    if (mode == IMEKeyboardModeChinese9 || mode == IMEKeyboardModeChinese26) {
        self.lastChineseMode = mode;
    }
    _mode = mode;
    // 手写 / 语音画布更高：必须同步把高度约束改到 desiredKeyboardHeight，
    // 否则键面仍按旧高度布局，手写底行的 识别/撤销/清除/删除 整排落在可视区外（看不见、点不到）
    CGFloat wantH = [self desiredKeyboardHeight];
    if (self.heightConstraint && fabs(self.heightConstraint.constant - wantH) > 0.5) {
        self.heightConstraint.constant = wantH;
        self.lastLayoutSize = CGSizeZero;
    }
    self.shiftOn = NO;
    self.composing = @"";
    self.candidateSource = IMECandidateSourceNone;
    self.candidates = @[];
    self.skinPickerOpen = NO;
    self.abcSelectMode = NO;
    self.selectedCandidateIndex = 0;
    [self reloadCandidates];
    [self reloadPredictions];
    [self layoutAll];
    [self rebuildModeBar];
    [self rebuildKeys];
    [self.view setNeedsLayout];
    [self.view layoutIfNeeded];
}

- (void)rebuildModeBar {
    for (UIView *v in self.modeBar.subviews) [v removeFromSuperview];
    NSInteger hand = [IMEStore shared].handMode;
    NSString *handTitle = hand == 1 ? @"左手" : (hand == 2 ? @"右手" : @"单手");
    NSArray *titles = @[@"九键", @"26键", @"英文", @"手写", @"语音", @"符号", @"皮肤", handTitle];
    NSArray<NSNumber *> *modes = @[
        @(IMEKeyboardModeChinese9), @(IMEKeyboardModeChinese26), @(IMEKeyboardModeEnglish26),
        @(IMEKeyboardModeHandwriting), @(IMEKeyboardModeVoice), @(IMEKeyboardModeSymbols), @(-1), @(-2)
    ];
    CGFloat W = self.modeBar.bounds.size.width;
    if (W <= 0) return;
    IMESkin *sk = [IMESkin shared];
    CGFloat gap = W < 370 ? 2 : 4;
    CGFloat side = W < 370 ? 3 : 6;
    CGFloat bw = (W - 2 * side - 7 * gap) / 8.0;
    for (NSInteger i = 0; i < titles.count; i++) {
        NSInteger m = modes[i].integerValue;
        BOOL active = (m == -2) ? (hand != 0)
            : ((m == -1) ? self.skinPickerOpen
               : (self.mode == m) || (m == IMEKeyboardModeSymbols && self.mode == IMEKeyboardModeNumbers));
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(side + i * (bw + gap), 2, bw, self.modeBarHeight - 4);
        [b setTitle:titles[i] forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:(W < 370 ? 10.5 : 12.5) weight:active ? UIFontWeightSemibold : UIFontWeightRegular];
        [b setTitleColor:active ? [UIColor whiteColor] : sk.textColor forState:UIControlStateNormal];
        b.backgroundColor = active ? sk.accent : [UIColor whiteColor];
        b.layer.cornerRadius = 5;
        if (i == self.modePendingIndex) {
            b.layer.borderWidth = 2;
            b.layer.borderColor = [sk.accent CGColor];
        }
        b.tag = 3000 + i;
        [b addTarget:self action:@selector(modeTouchDown:) forControlEvents:UIControlEventTouchDown];
        [b addTarget:self action:@selector(modeTouchCancel:) forControlEvents:UIControlEventTouchDragExit | UIControlEventTouchCancel];
        [b addTarget:self action:@selector(tapMode:) forControlEvents:UIControlEventTouchUpInside];
        [self.modeBar addSubview:b];
    }
}

#pragma mark - 模式栏：单击直接切换（不再需要二次确认）

- (void)cancelNumberConfirm {
    self.numberPendingToken += 1;
    self.numberConfirmed = NO;
    UIButton *b = self.numberPendingButton;
    self.numberPendingButton = nil;
    if (b) {
        IMESkin *sk = [IMESkin shared];
        b.backgroundColor = sk.specialKeyBg;
        [b setTitleColor:sk.textColor forState:UIControlStateNormal];
        b.layer.borderWidth = 0;
        b.layer.borderColor = [UIColor clearColor].CGColor;
    }
}

- (void)cancelModeHold {
    self.modeHoldToken++;
}

- (void)modeTouchDown:(UIButton *)sender {
    [self cancelModeHold];
    sender.backgroundColor = [[IMESkin shared].accent colorWithAlphaComponent:0.28];
}

- (void)modeTouchCancel:(UIButton *)sender {
    [self cancelModeHold];
    [self rebuildModeBar];
}

- (void)tapMode:(UIButton *)sender {
    [self cancelModeHold];
    self.modeHoldConfirmed = NO;
    [self clearModePending];
    [self hideModeToast];
    NSInteger idx = sender.tag - 3000;
    [self performModeAction:idx];
    [self rebuildModeBar];
}

- (void)clearModePending {
    self.modePendingIndex = -1;
}

- (void)hideModeToast {
    if (self.modeToast) {
        [self.modeToast removeFromSuperview];
        self.modeToast = nil;
    }
}

- (void)showModeToast:(NSString *)text {
    [self hideModeToast];
    IMESkin *sk = [IMESkin shared];
    CGFloat bw = 152.0, bh = 22.0;
    CGFloat y = self.modeBar.frame.origin.y - bh - 2.0;
    UIView *toast = [[UIView alloc] initWithFrame:CGRectMake(
        self.modeBar.frame.origin.x + (self.modeBar.bounds.size.width - bw) / 2.0, y, bw, bh)];
    toast.backgroundColor = [sk.accent colorWithAlphaComponent:0.92];
    toast.layer.cornerRadius = 6;
    UILabel *lbl = [[UILabel alloc] initWithFrame:toast.bounds];
    lbl.text = text;
    lbl.textColor = [UIColor whiteColor];
    lbl.font = [UIFont boldSystemFontOfSize:11];
    lbl.textAlignment = NSTextAlignmentCenter;
    [toast addSubview:lbl];
    [self.view addSubview:toast];
    self.modeToast = toast;
}

- (void)performModeAction:(NSInteger)idx {
    if (idx == 7) {
        [self cycleHandMode];
        return;
    }
    if (idx == 6) {
        self.skinPickerOpen = !self.skinPickerOpen;
        [self layoutAll];
        [self rebuildKeys];
        return;
    }
    if (idx == 5) {
        [self setMode:(self.mode == IMEKeyboardModeSymbols || self.mode == IMEKeyboardModeNumbers)
                      ? IMEKeyboardModeChinese9 : IMEKeyboardModeSymbols];
        return;
    }
    [self setMode:(IMEKeyboardMode)idx];
}

#pragma mark - 顶部联想 / 拼音回显

- (NSString *)currentContext {
    NSString *before = self.textDocumentProxy.documentContextBeforeInput ?: @"";
    return [[IMEEngine shared] chineseContextFrom:before maxLength:6];
}

- (void)reloadPredictions {
    if (self.mode == IMEKeyboardModeNumeric9) {
        self.predictions = @[];
        [self layoutTopBar];
        return;
    }
    if (self.composing.length > 0) {
        self.predictions = @[];
    } else {
        self.predictions = [[IMEEngine shared] predictionsForContext:[self currentContext]];
    }
    [self layoutTopBar];
}

/* 拼写区回显：按标准音节自动组词，严格保持输入顺序。
   九键 64426 → ni hao，26 键 nihao → ni hao；优先跟随当前选中候选词的真实拼音，
   不再把高频短音节拆成单字母，也不再输出 abc / ghi / mno 键帽字母组。 */
- (NSString *)composingDisplayText {
    if (self.composing.length == 0) return @"";
    if (self.candidateSource != IMECandidateSourcePinyin) return self.composing;
    BOOL t9 = (self.mode == IMEKeyboardModeChinese9);
    // 26 键全拼：原样连续显示完整字母串（woxiangnile），不按音节/词拆开、不截断；
    // 需要逐音节挑字时点右侧「音节」按钮再展开，绝不把全拼切得七零八落。
    if (!t9 && self.pinyinChoice.length == 0) {
        return self.composing;
    }
    NSString *preferred = @"";
    if (self.candidates.count > 0) {
        NSInteger idx = MIN(self.selectedCandidateIndex, (NSInteger)self.candidates.count - 1);
        if (idx >= 0) preferred = [[IMEEngine shared] pinyinForWord:self.candidates[idx]] ?: @"";
    }
    if (t9) {
        // 九键顶栏只显示拼音，永不显示按键数字：
        // ① 双拼连写（整串音节能完整覆盖 → nihaowo 这种连续字母串）；
        // ② 连写拿不到就退回逐音节单拼（ni hao）；
        // ③ 再拿不到就用当前候选的拼音；④ 都没有才退回当前字母候选（QQ / qq）。
        NSString *joined = [[IMEEngine shared] pinyinJoinedForInput:self.composing
                                                                t9:YES
                                                    preferredPinyin:preferred];
        if (joined.length) return joined;
        NSString *disp = [[IMEEngine shared] pinyinDisplayForInput:self.composing
                                                               t9:YES
                                                   preferredPinyin:preferred];
        NSMutableArray<NSString *> *parts = [NSMutableArray array];
        for (NSString *seg in [disp componentsSeparatedByString:@" "]) {
            if (seg.length == 0) continue;
            BOOL lettersOnly = YES;
            for (NSUInteger i = 0; i < seg.length; i++) {
                unichar c = [seg characterAtIndex:i];
                if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'))) { lettersOnly = NO; break; }
            }
            if (lettersOnly) [parts addObject:seg];
        }
        if (parts.count) return [parts componentsJoinedByString:@" "];
        NSString *top = self.candidates.count ? self.candidates[0] : @"";
        if (top.length) {
            NSString *py = [[IMEEngine shared] pinyinForWord:top];
            if (py.length) return [py stringByReplacingOccurrencesOfString:@"'" withString:@" "];
        }
        return @"";
    }
    return self.composing;
}

- (void)layoutTopBar {
    UIScrollView *sv = self.topScroll;
    for (UIView *v in sv.subviews) [v removeFromSuperview];
    CGFloat h = sv.bounds.size.height;
    CGFloat x = 10;
    IMESkin *sk = [IMESkin shared];

    if (self.composing.length > 0) {
        NSString *display = [self composingDisplayText];
        NSString *shown = (self.syllablePickIndex >= 0 && self.syllablePickIndex < (NSInteger)self.syllablePickPinyin.count)
            ? self.syllablePickPinyin[self.syllablePickIndex]
            : (self.pinyinChoice.length ? self.pinyinChoice : display);
        UIFont *df = [UIFont systemFontOfSize:20 weight:UIFontWeightMedium];
        CGFloat dw = MAX(20.0, ceil([shown sizeWithAttributes:@{NSFontAttributeName: df}].width) + 6.0);
        UILabel *lab = [[UILabel alloc] initWithFrame:CGRectMake(x, 0, dw, h)];
        lab.text = shown;
        lab.font = df;
        lab.textColor = sk.accent;
        lab.numberOfLines = 1;
        lab.lineBreakMode = NSLineBreakByClipping;
        [lab sizeToFit];
        CGRect lf = lab.frame;
        lf.origin.x = x;
        lf.origin.y = 0;
        lf.size.width = dw;
        lf.size.height = h;
        lab.frame = lf;
        [sv addSubview:lab];
        // 拼写区可横向滚动，宽度按真实字母宽度给足，长全拼一个字母都不会被省略号吃掉
        x += dw + 10;

        UIButton *clear = [UIButton buttonWithType:UIButtonTypeSystem];
        clear.frame = CGRectMake(x, 4, 44, h - 8);
        [clear setTitle:@"清除" forState:UIControlStateNormal];
        clear.titleLabel.font = [UIFont systemFontOfSize:13];
        [clear setTitleColor:sk.accent forState:UIControlStateNormal];
        [clear addTarget:self action:@selector(clearComposing) forControlEvents:UIControlEventTouchUpInside];
        [sv addSubview:clear];
        x += 52;

        // 整串多音读法全摊开：九键 9264 → yang / wang / zang / ya ni / wa ni …，整体优先、拆拼垫后；
        // 26 键全拼不再额外塞一份「按词拆开」的读法条，顶栏只保留用户打的原字母串
        if (self.pinyinOptions.count > 1 && (self.mode == IMEKeyboardModeChinese9 || self.pinyinChoice.length > 0)) {
            for (NSString *opt in self.pinyinOptions) {
                BOOL chosen = [opt isEqualToString:self.pinyinChoice];
                CGFloat cw = MAX(42, opt.length * 8.0 + 16.0);
                UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
                chip.frame = CGRectMake(x, 5, cw, h - 10);
                [chip setTitle:opt forState:UIControlStateNormal];
                chip.titleLabel.font = [UIFont boldSystemFontOfSize:12];
                [chip setTitleColor:chosen ? [UIColor whiteColor] : sk.accent forState:UIControlStateNormal];
                chip.backgroundColor = chosen ? sk.accent : [UIColor whiteColor];
                chip.layer.cornerRadius = 5;
                chip.layer.borderWidth = 1;
                chip.layer.borderColor = [sk.accent CGColor];
                objc_setAssociatedObject(chip, "ime_pinyin", opt, OBJC_ASSOCIATION_COPY_NONATOMIC);
                [chip addTarget:self action:@selector(tapPinyinChoice:) forControlEvents:UIControlEventTouchUpInside];
                [sv addSubview:chip];
                x += cw + 4;
            }
        }
        // 逐音节自选默认收起：全拼连续显示，点「音节」才展开 hui / lai 这类分节按钮
        if (self.syllablePickPinyin.count >= 2) {
            UIButton *sylTog = [UIButton buttonWithType:UIButtonTypeCustom];
            sylTog.frame = CGRectMake(x, 5, 62, h - 10);
            [sylTog setTitle:(self.syllableChipsOpen ? @"音节 ▴" : @"音节 ▾") forState:UIControlStateNormal];
            sylTog.titleLabel.font = [UIFont boldSystemFontOfSize:12];
            [sylTog setTitleColor:self.syllableChipsOpen ? [UIColor whiteColor] : sk.accent forState:UIControlStateNormal];
            sylTog.backgroundColor = self.syllableChipsOpen ? sk.accent : [UIColor whiteColor];
            sylTog.layer.cornerRadius = 5;
            sylTog.layer.borderWidth = 1;
            sylTog.layer.borderColor = [sk.accent CGColor];
            [sylTog addTarget:self action:@selector(tapSyllableChipsToggle) forControlEvents:UIControlEventTouchUpInside];
            [sv addSubview:sylTog];
            x += 66;
            if (self.syllableChipsOpen) {
                for (NSInteger si = 0; si < (NSInteger)self.syllablePickPinyin.count; si++) {
                    NSString *opt = self.syllablePickPinyin[si];
                    BOOL chosen = (si == self.syllablePickIndex);
                    CGFloat cw = MAX(42, opt.length * 9.0 + 16.0);
                    UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
                    chip.frame = CGRectMake(x, 5, cw, h - 10);
                    [chip setTitle:opt forState:UIControlStateNormal];
                    chip.titleLabel.font = [UIFont boldSystemFontOfSize:12];
                    [chip setTitleColor:chosen ? [UIColor whiteColor] : sk.accent forState:UIControlStateNormal];
                    chip.backgroundColor = chosen ? sk.accent : [UIColor whiteColor];
                    chip.layer.cornerRadius = 5;
                    chip.layer.borderWidth = 1;
                    chip.layer.borderColor = [sk.accent CGColor];
                    objc_setAssociatedObject(chip, "ime_syl_idx", @(si), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    [chip addTarget:self action:@selector(tapSyllablePick:) forControlEvents:UIControlEventTouchUpInside];
                    [sv addSubview:chip];
                    x += cw + 4;
                }
            }
        }

        if (self.abcSelectMode) {
            UILabel *abcHint = [[UILabel alloc] initWithFrame:CGRectMake(x, 0, 300, h)];
            abcHint.text = @"ABC 选词：按 A/B/C 选候选，空格上屏";
            abcHint.font = [UIFont boldSystemFontOfSize:12];
            abcHint.textColor = sk.accent;
            [sv addSubview:abcHint];
            x += 310;
        } else if (self.candidates.count > 0) {
            UILabel *selHint = [[UILabel alloc] initWithFrame:CGRectMake(x, 0, 320, h)];
            NSString *cur = self.candidates[MIN(self.selectedCandidateIndex, self.candidates.count - 1)];
            selHint.text = [NSString stringWithFormat:@"左右滑选词 · 数字 / 长按 A B C 直选 · 当前：%@", cur];
            selHint.font = [UIFont systemFontOfSize:11.5];
            selHint.textColor = [UIColor colorWithRed:0.42 green:0.46 blue:0.52 alpha:1.0];
            [sv addSubview:selHint];
            x += 330;
        }
    } else {
        UILabel *brand = [[UILabel alloc] initWithFrame:CGRectMake(x, 0, 54, h)];
        brand.text = self.abcSelectMode ? @"ABC" : @"极跃";
        brand.font = [UIFont boldSystemFontOfSize:14];
        brand.textColor = sk.accent;
        [sv addSubview:brand];
        x += 60;

        if (self.predictions.count == 0) {
            UILabel *hint = [[UILabel alloc] initWithFrame:CGRectMake(x, 0, 320, h)];
            hint.text = (self.mode == IMEKeyboardModeNumeric9)
                ? @"数字九键 · 纯数字输入"
                : ((self.mode == IMEKeyboardModeEnglish26)
                    ? @"English · 命令联想，回车补全上屏"
                    : [NSString stringWithFormat:@"极跃输入法 · %@", sk.name]);
            hint.font = [UIFont systemFontOfSize:12];
            hint.textColor = [UIColor colorWithRed:0.45 green:0.48 blue:0.53 alpha:1.0];
            [sv addSubview:hint];
            x += 340;
        } else {
            for (NSString *w in self.predictions) {
                CGFloat bw = MAX(44, [w sizeWithAttributes:@{NSFontAttributeName:[UIFont systemFontOfSize:16]}].width + 22);
                UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
                b.frame = CGRectMake(x, 3, bw, h - 6);
                [b setTitle:w forState:UIControlStateNormal];
                [b setTitleColor:sk.textColor forState:UIControlStateNormal];
                b.titleLabel.font = [UIFont systemFontOfSize:16];
                b.backgroundColor = sk.specialKeyBg;
                b.layer.cornerRadius = 6;
                objc_setAssociatedObject(b, "ime_word", w, OBJC_ASSOCIATION_COPY_NONATOMIC);
                [b addTarget:self action:@selector(tapPrediction:) forControlEvents:UIControlEventTouchUpInside];
                [sv addSubview:b];
                x += bw + 6;
            }
        }
    }
    sv.contentSize = CGSizeMake(x + 10, h);
    sv.contentOffset = CGPointZero;
}

- (void)tapSyllableChipsToggle {
    self.syllableChipsOpen = !self.syllableChipsOpen;
    if (!self.syllableChipsOpen && self.syllablePickIndex >= 0) {
        self.syllablePickIndex = -1;
        [self reloadCandidates];
        return;
    }
    [self layoutTopBar];
}

- (void)tapSyllablePick:(UIButton *)sender {
    NSNumber *num = objc_getAssociatedObject(sender, "ime_syl_idx");
    if (!num) return;
    NSInteger idx = num.integerValue;
    self.syllablePickIndex = (idx == self.syllablePickIndex) ? -1 : idx;
    [self reloadCandidates];
}

- (void)tapPinyinChoice:(UIButton *)sender {
    NSString *py = objc_getAssociatedObject(sender, "ime_pinyin");
    if (py.length == 0) return;
    self.pinyinChoice = [py isEqualToString:self.pinyinChoice] ? nil : py;
    self.syllablePickIndex = -1;
    [self reloadCandidates];
}

- (void)tapPrediction:(UIButton *)sender {
    NSString *w = objc_getAssociatedObject(sender, "ime_word");
    if (w.length == 0) return;
    if (self.phraseEditMode) {
        [self appendPhraseEditText:w];
        return;
    }
    NSString *ctx = [self currentContext];
    [self.textDocumentProxy insertText:w];
    if (ctx.length) [[IMEEngine shared] learnPrediction:w after:ctx];
    [self reloadPredictions];
}

#pragma mark - 候选栏

- (void)toggleSyllableSelect {
    IMEStore *st = [IMEStore shared];
    st.syllableSelect = !st.syllableSelect;
    [st flush];
    [self reloadCandidates];
}

- (NSString *)currentEnglishPrefix {
    NSString *before = self.textDocumentProxy.documentContextBeforeInput ?: @"";
    NSUInteger end = 0;
    for (NSInteger i = (NSInteger)before.length - 1; i >= 0; i--) {
        unichar c = [before characterAtIndex:(NSUInteger)i];
        if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) end++;
        else break;
        if (end >= 24) break;
    }
    if (end == 0) return @"";
    return [before substringFromIndex:before.length - end];
}

- (void)commitCommand:(NSString *)cmd {
    if (cmd.length == 0) return;
    NSString *prefix = [self currentEnglishPrefix];
    for (NSUInteger i = 0; i < prefix.length; i++) [self.textDocumentProxy deleteBackward];
    [self.textDocumentProxy insertText:cmd];
    [self reloadCandidates];
}

- (void)reloadCandidates {
    self.selectedCandidateIndex = 0;
    if (self.composing.length == 0) self.syllableChipsOpen = NO;
    if (self.mode == IMEKeyboardModeEnglish26) {
        self.pinyinChoice = nil;
        self.pinyinOptions = @[];
        self.sentenceCandidates = @[];
        self.candidates = [[IMEEngine shared] commandSuggestionsForInput:[self currentEnglishPrefix] limit:16];
        [self layoutSentenceBar];
        [self layoutCandidateBar];
        [self layoutTopBar];
        return;
    }
    BOOL pinyinActive = (self.candidateSource == IMECandidateSourcePinyin && self.composing.length > 0 &&
                         (self.mode == IMEKeyboardModeChinese9 || self.mode == IMEKeyboardModeChinese26));
    BOOL t9 = (self.mode == IMEKeyboardModeChinese9);
    // 整串多音读法：完整覆盖当前按键的所有标准拼音（9264 → yang / wang / zang / ya ni …）
    if (pinyinActive) {
        self.pinyinOptions = [[IMEEngine shared] pinyinReadingsForInput:self.composing limit:10];
        if (self.pinyinChoice.length && ![self.pinyinOptions containsObject:self.pinyinChoice]) {
            self.pinyinChoice = nil;
        }
    } else {
        self.pinyinChoice = nil;
        self.pinyinOptions = @[];
    }
    // 逐音节自选：已选整串读法就按该读法切；否则按「整音节优先」默认切分（hui lai / zou kai）
    if (pinyinActive) {
        NSMutableArray<NSString *> *keys = [NSMutableArray array];
        NSMutableArray<NSString *> *pys = [NSMutableArray array];
        if (self.pinyinChoice.length) {
            for (NSString *p in [self.pinyinChoice componentsSeparatedByString:@" "]) {
                if (p.length == 0) continue;
                NSString *k = [[IMEEngine shared] keyForPinyin:p t9Mode:t9];
                if (k.length == 0) continue;
                [keys addObject:k];
                [pys addObject:p];
            }
        } else {
            NSArray<NSString *> *segs = [[IMEEngine shared] syllablesForInput:self.composing];
            NSUInteger pos = 0;
            for (NSString *seg in segs) {
                if (seg.length == 0 || pos + seg.length > self.composing.length) continue;
                if (![[self.composing substringWithRange:NSMakeRange(pos, seg.length)] isEqualToString:seg]) continue;
                NSString *py = t9 ? [[IMEEngine shared] pinyinForSyllableKey:seg t9Mode:YES] : seg;
                if (py.length == 0) py = seg;
                [keys addObject:seg];
                [pys addObject:py];
                pos += seg.length;
            }
        }
        NSUInteger total = 0;
        for (NSString *k in keys) total += k.length;
        if (keys.count == 0 || total != self.composing.length) {
            keys = [NSMutableArray array];
            pys = [NSMutableArray array];
        }
        self.syllablePickKeys = keys;
        self.syllablePickPinyin = pys;
        if (self.syllablePickIndex >= (NSInteger)keys.count) self.syllablePickIndex = -1;
        // 点选多音节读法（如 ya ni）后直接进入首音节同音字，选完自动跳下一音节
        if (self.syllablePickIndex < 0 && self.pinyinChoice.length && pys.count >= 2) {
            self.syllablePickIndex = 0;
        }
    } else {
        self.syllablePickKeys = @[];
        self.syllablePickPinyin = @[];
        self.syllablePickIndex = -1;
    }
    if (self.syllablePickIndex >= 0 && self.syllablePickIndex < (NSInteger)self.syllablePickPinyin.count) {
        self.sentenceCandidates = @[];
        self.candidates = [[IMEEngine shared] charactersForPinyin:self.syllablePickPinyin[self.syllablePickIndex]
                                                            limit:60];
        [self layoutSentenceBar];
        [self layoutCandidateBar];
        [self layoutTopBar];
        if (self.phraseEditorBar) [self showPhraseEditor];
        return;
    }
    if (self.pinyinChoice.length) {
        // 拼音自选：点顶栏 yang / wang / zang 后只出这一读音的同音单字（yang → 阳 / 杨 / 洋…）
        self.sentenceCandidates = @[];
        self.candidates = [[IMEEngine shared] charactersForPinyin:self.pinyinChoice limit:60];
        [self layoutSentenceBar];
        [self layoutCandidateBar];
        [self layoutTopBar];
        if (self.phraseEditorBar) [self showPhraseEditor];
        return;
    }
    if (self.candidateSource == IMECandidateSourcePinyin && self.composing.length > 0) {
        NSString *ctx = [self currentContext];
        self.sentenceCandidates = [[IMEEngine shared] sentenceCandidatesForInput:self.composing
                                                                        context:ctx
                                                                          limit:12];
        if ([IMEStore shared].syllableSelect && self.composing.length >= 2) {
            // 词组优先：先按整个输入给出词组/整句；没有合适词组时再退回首音节单字逐个选
            NSArray<NSString *> *whole = [[IMEEngine shared] candidatesForInput:self.composing context:[self currentContext]];
            NSArray<NSString *> *syl = [[IMEEngine shared] syllableCandidatesForInput:self.composing limit:40];
            NSMutableArray<NSString *> *merged = [NSMutableArray arrayWithCapacity:32];
            NSMutableSet<NSString *> *seen = [NSMutableSet set];
            for (NSString *w in whole) {
                if (w.length && ![seen containsObject:w]) { [seen addObject:w]; [merged addObject:w]; }
                if (merged.count >= 28) break;
            }
            for (NSString *w in syl) {
                if (w.length && ![seen containsObject:w]) { [seen addObject:w]; [merged addObject:w]; }
                if (merged.count >= 60) break;
            }
            self.candidates = merged;
        } else {
            self.candidates = [[IMEEngine shared] candidatesForInput:self.composing context:[self currentContext]];
        }
    } else if (self.candidateSource == IMECandidateSourceHandwriting) {
        // 由 handwritingChanged 填入
        self.sentenceCandidates = @[];
    } else {
        self.candidates = @[];
        self.sentenceCandidates = @[];
    }
    [self layoutSentenceBar];
    [self layoutCandidateBar];
    [self layoutTopBar];
    if (self.phraseEditorBar) [self showPhraseEditor];
}

#pragma mark - 上方整句预选栏（整句/连续语句横排，下面候选栏专放词组与单字）

- (void)layoutSentenceBar {
    UIScrollView *sv = self.sentenceScroll;
    if (!sv) return;
    for (UIView *v in sv.subviews) [v removeFromSuperview];
    CGFloat h = sv.bounds.size.height;
    if (h <= 0) return;
    IMESkin *sk = [IMESkin shared];
    sv.contentOffset = CGPointZero;

    if (self.sentenceCandidates.count == 0) {
        UILabel *lab = [[UILabel alloc] initWithFrame:CGRectMake(10, 0, sv.bounds.size.width - 20, h)];
        lab.text = @"整句预选 · 输入拼音后可左右滑动选择整句";
        lab.font = [UIFont systemFontOfSize:11];
        lab.textColor = [UIColor colorWithRed:0.62 green:0.66 blue:0.72 alpha:1.0];
        [sv addSubview:lab];
        sv.contentSize = CGSizeMake(sv.bounds.size.width, h);
        return;
    }

    UIFont *f = [UIFont systemFontOfSize:13.5 weight:UIFontWeightMedium];
    CGFloat x = 8;
    for (NSInteger i = 0; i < (NSInteger)self.sentenceCandidates.count; i++) {
        NSString *w = self.sentenceCandidates[i];
        NSString *label = w.length > 22 ? [[w substringToIndex:22] stringByAppendingString:@"…"] : w;
        CGFloat tw = [label sizeWithAttributes:@{NSFontAttributeName: f}].width;
        CGFloat bw = MAX(72, MIN(320, tw + (i == 0 ? 44 : 24)));
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(x, 3, bw, h - 6);
        if (i == 0) {
            [b setTitle:[NSString stringWithFormat:@"整句  %@", label] forState:UIControlStateNormal];
            b.backgroundColor = [sk.accent colorWithAlphaComponent:0.14];
            [b setTitleColor:sk.accent forState:UIControlStateNormal];
            b.layer.borderColor = [sk.accent CGColor];
        } else {
            [b setTitle:label forState:UIControlStateNormal];
            b.backgroundColor = [UIColor whiteColor];
            [b setTitleColor:sk.textColor forState:UIControlStateNormal];
            b.layer.borderColor = [sk.separator CGColor];
        }
        b.titleLabel.font = f;
        b.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        b.layer.cornerRadius = 6;
        b.layer.borderWidth = 1;
        b.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        b.contentEdgeInsets = UIEdgeInsetsMake(0, 8, 0, 6);
        objc_setAssociatedObject(b, "ime_word", w, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [b addTarget:self action:@selector(tapSentence:) forControlEvents:UIControlEventTouchUpInside];
        [sv addSubview:b];
        x += bw + 4;
    }
    sv.contentSize = CGSizeMake(x + 8, h);
}

- (void)tapSentence:(UIButton *)sender {
    NSString *w = objc_getAssociatedObject(sender, "ime_word");
    if (w.length) [self commitCandidate:w];
}

- (void)layoutCandidateBar {
    UIScrollView *sv = self.candidateScroll;
    for (UIView *v in sv.subviews) [v removeFromSuperview];
    CGFloat h = sv.bounds.size.height;
    CGFloat x = 8;
    IMESkin *sk = [IMESkin shared];

    if (self.mode == IMEKeyboardModeSymbols) {
        [self layoutSymbolCategoryBar:sv height:h];
        return;
    }

    if (self.candidateSource == IMECandidateSourcePinyin && self.composing.length > 0) {
        BOOL on = [IMEStore shared].syllableSelect;
        UIButton *tog = [UIButton buttonWithType:UIButtonTypeCustom];
        tog.frame = CGRectMake(x, 3, 46, h - 6);
        [tog setTitle:@"逐音" forState:UIControlStateNormal];
        [tog setTitleColor:on ? [UIColor whiteColor] : sk.accent forState:UIControlStateNormal];
        tog.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        tog.backgroundColor = on ? sk.accent : [UIColor whiteColor];
        tog.layer.cornerRadius = 6;
        tog.layer.borderWidth = on ? 0 : 1;
        tog.layer.borderColor = [sk.separator CGColor];
        [tog addTarget:self action:@selector(toggleSyllableSelect) forControlEvents:UIControlEventTouchUpInside];
        [sv addSubview:tog];
        x += 50;
    }

    if (self.candidates.count > 0) {
        CGFloat wordFont = h < 42 ? 13.5 : 15.0;
        CGFloat pyFont = h < 42 ? 9.0 : 9.5;
        UIFont *wf = [UIFont boldSystemFontOfSize:wordFont];
        UIFont *pf = [UIFont systemFontOfSize:pyFont];
        UIFont *bf = [UIFont boldSystemFontOfSize:pyFont];
        NSInteger visibleCount = MIN((NSInteger)self.candidates.count, 16);
        for (NSInteger i = 0; i < visibleCount; i++) {
            NSString *w = self.candidates[i];
            NSString *num = @(i + 1).stringValue;
            NSString *abc = i < 26 ? [NSString stringWithFormat:@"%C", (unichar)('A' + i)] : @"";
            NSString *badge = abc.length ? [NSString stringWithFormat:@"%@·%@", num, abc] : num;
            NSString *py = self.candidateSource == IMECandidateSourcePinyin
                ? [[IMEEngine shared] pinyinForWord:w] : @"";
            if (py.length > 16) py = [py substringToIndex:16];
            NSString *line1 = [NSString stringWithFormat:@"%@  %@", badge, w];
            BOOL sel = (i == self.selectedCandidateIndex);
            UIColor *mainColor = sel ? [UIColor whiteColor] : sk.textColor;
            UIColor *subColor = sel ? [[UIColor whiteColor] colorWithAlphaComponent:0.88]
                                    : [UIColor colorWithRed:0.45 green:0.48 blue:0.53 alpha:1.0];
            UIColor *badgeColor = sel ? [[UIColor whiteColor] colorWithAlphaComponent:0.95] : sk.accent;

            NSMutableAttributedString *as = [[NSMutableAttributedString alloc] init];
            [as appendAttributedString:[[NSAttributedString alloc] initWithString:badge
                attributes:@{NSFontAttributeName: bf, NSForegroundColorAttributeName: badgeColor}]];
            [as appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"  %@", w]
                attributes:@{NSFontAttributeName: wf, NSForegroundColorAttributeName: mainColor}]];
            if (py.length) {
                [as appendAttributedString:[[NSAttributedString alloc] initWithString:@"\n"
                    attributes:@{NSFontAttributeName: pf, NSForegroundColorAttributeName: subColor}]];
                [as appendAttributedString:[[NSAttributedString alloc] initWithString:py
                    attributes:@{NSFontAttributeName: pf, NSForegroundColorAttributeName: subColor}]];
            }
            CGFloat l1w = [line1 sizeWithAttributes:@{NSFontAttributeName: wf}].width + 18;
            CGFloat l2w = py.length ? [py sizeWithAttributes:@{NSFontAttributeName: pf}].width + 12 : 0;
            CGFloat bw = MAX(54, MAX(l1w, l2w));
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = CGRectMake(x, 3, bw, h - 6);
            b.titleLabel.numberOfLines = 2;
            b.titleLabel.textAlignment = NSTextAlignmentCenter;
            b.titleLabel.minimumScaleFactor = 0.7;
            b.titleLabel.adjustsFontSizeToFitWidth = YES;
            [b setAttributedTitle:as forState:UIControlStateNormal];
            b.backgroundColor = sel ? sk.accent : [UIColor whiteColor];
            b.layer.cornerRadius = 6;
            b.layer.borderWidth = sel ? 0 : 1;
            b.layer.borderColor = [sk.separator CGColor];
            b.tag = 4500 + i;
            objc_setAssociatedObject(b, "ime_word", w, OBJC_ASSOCIATION_COPY_NONATOMIC);
            [b addTarget:self action:@selector(tapCandidate:) forControlEvents:UIControlEventTouchUpInside];
            [sv addSubview:b];
            if (sel) {
                [sv scrollRectToVisible:CGRectMake(MAX(0, x - 8), 0, MIN(bw + 16, sv.bounds.size.width), h) animated:NO];
            }
            x += bw + 3;
        }
        if (self.candidates.count > visibleCount) {
            UIButton *more = [UIButton buttonWithType:UIButtonTypeCustom];
            more.frame = CGRectMake(x, 3, 56, h - 6);
            [more setTitle:@"更多 ▾" forState:UIControlStateNormal];
            [more setTitleColor:sk.accent forState:UIControlStateNormal];
            more.titleLabel.font = [UIFont boldSystemFontOfSize:12];
            more.backgroundColor = [UIColor whiteColor];
            more.layer.cornerRadius = 6;
            more.layer.borderWidth = 1;
            more.layer.borderColor = [sk.separator CGColor];
            [more addTarget:self action:@selector(showExpandedCandidates) forControlEvents:UIControlEventTouchUpInside];
            [sv addSubview:more];
            x += 60;
            if (self.selectedCandidateIndex >= visibleCount) {
                [sv scrollRectToVisible:CGRectMake(MAX(0, x - 60), 0, MIN(180, sv.bounds.size.width), h) animated:NO];
            }
        }
    } else {
        BOOL englishMode = (self.mode == IMEKeyboardModeEnglish26);
        NSArray *quick = englishMode
            ? @[@",", @".", @"!", @"?", @";", @":", @"\"", @"'", @"(", @")", @"&", @"@", @"#", @"-", @"/", @"…"]
            : @[@"，", @"。", @"！", @"？", @"、", @"；", @"：", @"“", @"”", @"（", @"）", @"…"];
        for (NSString *p in quick) {
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = CGRectMake(x, 4, 40, h - 8);
            [b setTitle:p forState:UIControlStateNormal];
            [b setTitleColor:sk.textColor forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:18];
            b.backgroundColor = [UIColor clearColor];
            b.layer.cornerRadius = 6;
            objc_setAssociatedObject(b, "ime_word", p, OBJC_ASSOCIATION_COPY_NONATOMIC);
            [b addTarget:self action:@selector(tapPunctuation:) forControlEvents:UIControlEventTouchUpInside];
            [sv addSubview:b];
            x += 42;
        }
    }
    sv.contentSize = CGSizeMake(x + 10, h);
}

#pragma mark - 符号分类栏 / 全部符号面板

- (void)layoutSymbolCategoryBar:(UIScrollView *)sv height:(CGFloat)h {
    IMESkin *sk = [IMESkin shared];
    NSArray<NSDictionary *> *cats = imeSymbolCategories();
    if (self.symbolCategoryIndex < 0 || self.symbolCategoryIndex >= (NSInteger)cats.count) {
        self.symbolCategoryIndex = 0;
    }
    CGFloat x = 8;
    UIFont *cf = [UIFont boldSystemFontOfSize:12.5];
    for (NSInteger i = 0; i < (NSInteger)cats.count; i++) {
        NSString *name = cats[i][@"name"];
        CGFloat tw = [name sizeWithAttributes:@{NSFontAttributeName: cf}].width;
        CGFloat bw = MAX(54, tw + 22);
        BOOL sel = (i == self.symbolCategoryIndex);
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(x, 4, bw, h - 8);
        [b setTitle:name forState:UIControlStateNormal];
        b.titleLabel.font = cf;
        [b setTitleColor:sel ? [UIColor whiteColor] : sk.accent forState:UIControlStateNormal];
        b.backgroundColor = sel ? sk.accent : [UIColor whiteColor];
        b.layer.cornerRadius = 7;
        b.layer.borderWidth = sel ? 0 : 1;
        b.layer.borderColor = [sk.separator CGColor];
        b.tag = 4700 + i;
        [b addTarget:self action:@selector(tapSymbolCategory:) forControlEvents:UIControlEventTouchUpInside];
        [sv addSubview:b];
        if (sel) {
            [sv scrollRectToVisible:CGRectMake(MAX(0, x - 30), 0, MIN(bw + 60, sv.bounds.size.width), h) animated:NO];
        }
        x += bw + 4;
    }
    UIButton *more = [UIButton buttonWithType:UIButtonTypeCustom];
    more.frame = CGRectMake(x, 4, 86, h - 8);
    [more setTitle:@"更多符号 ▾" forState:UIControlStateNormal];
    [more setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    more.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    more.backgroundColor = [UIColor colorWithRed:0.06 green:0.61 blue:0.50 alpha:1.0];
    more.layer.cornerRadius = 7;
    [more addTarget:self action:@selector(showAllSymbolsPanel) forControlEvents:UIControlEventTouchUpInside];
    [sv addSubview:more];
    x += 90;
    sv.contentSize = CGSizeMake(x + 10, h);
}

- (void)tapSymbolCategory:(UIButton *)sender {
    NSInteger idx = sender.tag - 4700;
    NSArray<NSDictionary *> *cats = imeSymbolCategories();
    if (idx < 0 || idx >= (NSInteger)cats.count) return;
    self.symbolCategoryIndex = idx;
    [self rebuildKeys];
    [self layoutCandidateBar];
}

- (void)insertSymbolText:(NSString *)sym {
    if (sym.length == 0) return;
    if (self.phraseEditMode) [self appendPhraseEditText:sym];
    else [self.textDocumentProxy insertText:sym];
    [self resetRecentSentence];
    [self reloadPredictions];
}

- (void)showAllSymbolsPanel {
    if (self.symbolPanel) return;
    IMESkin *sk = [IMESkin shared];
    UIView *panel = [[UIView alloc] initWithFrame:self.view.bounds];
    panel.backgroundColor = sk.keyboardBg;
    panel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:panel];
    self.symbolPanel = panel;
    CGFloat W = panel.bounds.size.width, H = panel.bounds.size.height;

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12, 6, MAX(80, W - 160), 26)];
    title.text = @"全部符号 · 点一下直接上屏";
    title.font = [UIFont boldSystemFontOfSize:13];
    title.textColor = sk.textColor;
    [panel addSubview:title];

    UIButton *del = [UIButton buttonWithType:UIButtonTypeSystem];
    del.frame = CGRectMake(W - 146, 5, 64, 28);
    [del setTitle:@"删除" forState:UIControlStateNormal];
    [del setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    del.titleLabel.font = [UIFont boldSystemFontOfSize:12.5];
    del.backgroundColor = [UIColor colorWithRed:0.90 green:0.30 blue:0.30 alpha:1.0];
    del.layer.cornerRadius = 6;
    [del addTarget:self action:@selector(tapPanelDelete) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:del];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(W - 76, 5, 64, 28);
    [close setTitle:@"收起 ▾" forState:UIControlStateNormal];
    [close setTitleColor:sk.accent forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont boldSystemFontOfSize:12.5];
    close.backgroundColor = [UIColor whiteColor];
    close.layer.cornerRadius = 6;
    close.layer.borderWidth = 1;
    close.layer.borderColor = [sk.separator CGColor];
    [close addTarget:self action:@selector(hideAllSymbolsPanel) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:close];

    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 38, W, MAX(40, H - 42))];
    scroll.showsVerticalScrollIndicator = YES;
    scroll.backgroundColor = sk.keyboardBg;
    [panel addSubview:scroll];

    NSArray<NSDictionary *> *cats = imeSymbolCategories();
    NSInteger cols = W < 370 ? 6 : 8;
    CGFloat gap = 4, side = 6, bh = 30;
    CGFloat bw = (W - 2 * side - (cols - 1) * gap) / (CGFloat)cols;
    CGFloat y = 4;
    for (NSDictionary *cat in cats) {
        UILabel *hd = [[UILabel alloc] initWithFrame:CGRectMake(side + 2, y, W - 2 * side - 4, 20)];
        hd.text = cat[@"name"];
        hd.font = [UIFont boldSystemFontOfSize:11.5];
        hd.textColor = sk.accent;
        [scroll addSubview:hd];
        y += 22;
        NSArray<NSString *> *items = cat[@"items"];
        for (NSInteger i = 0; i < (NSInteger)items.count; i++) {
            NSInteger col = i % cols, row = i / cols;
            UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
            b.frame = CGRectMake(side + col * (bw + gap), y + row * (bh + gap), bw, bh);
            [b setTitle:items[i] forState:UIControlStateNormal];
            [b setTitleColor:sk.textColor forState:UIControlStateNormal];
            b.titleLabel.font = [UIFont systemFontOfSize:18];
            b.titleLabel.adjustsFontSizeToFitWidth = YES;
            b.titleLabel.minimumScaleFactor = 0.6;
            b.backgroundColor = [UIColor whiteColor];
            b.layer.cornerRadius = 6;
            b.layer.borderWidth = 1;
            b.layer.borderColor = [sk.separator CGColor];
            objc_setAssociatedObject(b, "ime_sym", items[i], OBJC_ASSOCIATION_COPY_NONATOMIC);
            [b addTarget:self action:@selector(tapPanelSymbol:) forControlEvents:UIControlEventTouchUpInside];
            [scroll addSubview:b];
        }
        NSInteger rows = ((NSInteger)items.count + cols - 1) / cols;
        y += (rows > 0 ? rows : 1) * (bh + gap) + 8;
    }
    scroll.contentSize = CGSizeMake(W, y + 8);
}

- (void)tapPanelSymbol:(UIButton *)sender {
    NSString *sym = objc_getAssociatedObject(sender, "ime_sym");
    [self insertSymbolText:sym];
}

- (void)tapPanelDelete {
    [self.textDocumentProxy deleteBackward];
}

- (void)hideAllSymbolsPanel {
    if (self.symbolPanel) {
        [self.symbolPanel removeFromSuperview];
        self.symbolPanel = nil;
    }
}

#pragma mark - 更多候选面板（词组 / 整句候选完整展示）

- (void)hideExpandedCandidates {
    if (self.expandPanel) {
        [self.expandPanel removeFromSuperview];
        self.expandPanel = nil;
    }
    self.candidatesExpanded = NO;
    // 编辑常用语句期间（phraseEditorBar 在）：这里只关展开面板/切模式，
    // 草稿与编辑行必须保留，候选栏里的单字/词组/标点照常点进草稿
    if (self.phraseEditorBar) return;
    // 不在编辑态时清干净，避免 phraseEditMode 残留成「幽灵编辑态」
    self.phraseEditMode = NO;
    self.editingPhrases = nil;
    self.editingPhraseIndex = -1;
}

- (void)hidePhraseEditor {
    if (self.phraseEditorBar) {
        [self.phraseEditorBar removeFromSuperview];
        self.phraseEditorBar = nil;
    }
    self.phraseEditMode = NO;
    self.editingPhraseIndex = -1;
    self.editingPhrases = nil;
    [self clearComposing];
}

- (void)showExpandedCandidates {
    if (self.candidates.count == 0) return;
    [self hideExpandedCandidates];
    self.candidatesExpanded = YES;

    IMESkin *sk = [IMESkin shared];
    UIView *panel = [[UIView alloc] initWithFrame:self.view.bounds];
    panel.backgroundColor = sk.keyboardBg;
    panel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:panel];
    self.expandPanel = panel;

    CGFloat W = panel.bounds.size.width, H = panel.bounds.size.height;
    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(W - 86, 4, 78, 28);
    [close setTitle:@"收起 ▴" forState:UIControlStateNormal];
    [close setTitleColor:sk.accent forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    [close addTarget:self action:@selector(hideExpandedCandidates) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:close];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12, 4, W - 104, 28)];
    title.text = @"全部候选 · 词组 / 整句 / 数字 A-B-C 直选";
    title.font = [UIFont boldSystemFontOfSize:12];
    title.textColor = [UIColor colorWithRed:0.42 green:0.46 blue:0.52 alpha:1.0];
    [panel addSubview:title];

    UIScrollView *grid = [[UIScrollView alloc] initWithFrame:CGRectMake(6, 34, W - 12, H - 40)];
    grid.backgroundColor = [UIColor clearColor];
    [panel addSubview:grid];

    NSInteger cols = W < 370 ? 2 : 3;
    CGFloat gap = 6, side = 4;
    CGFloat bw = (grid.bounds.size.width - 2 * side - (cols - 1) * gap) / cols;
    CGFloat bh = 42;
    for (NSInteger i = 0; i < (NSInteger)self.candidates.count; i++) {
        NSString *w = self.candidates[i];
        NSString *num = @(i + 1).stringValue;
        NSString *abc = i < 26 ? [NSString stringWithFormat:@"%C", (unichar)('A' + i)] : @"";
        NSString *badge = abc.length ? [NSString stringWithFormat:@"%@·%@", num, abc] : num;
        NSString *py = self.candidateSource == IMECandidateSourcePinyin
            ? [[IMEEngine shared] pinyinForWord:w] : @"";
        if (py.length > 20) py = [py substringToIndex:20];
        NSString *label = py.length ? [NSString stringWithFormat:@"%@  %@\n%@", badge, w, py]
                                    : [NSString stringWithFormat:@"%@  %@", badge, w];
        NSInteger col = i % cols, row = i / cols;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(side + col * (bw + gap), 4 + row * (bh + gap), bw, bh);
        [b setTitle:label forState:UIControlStateNormal];
        [b setTitleColor:sk.textColor forState:UIControlStateNormal];
        b.titleLabel.numberOfLines = 2;
        b.titleLabel.font = [UIFont systemFontOfSize:14];
        b.titleLabel.adjustsFontSizeToFitWidth = YES;
        b.titleLabel.minimumScaleFactor = 0.6;
        b.backgroundColor = [UIColor whiteColor];
        b.layer.cornerRadius = 6;
        b.layer.borderWidth = 1;
        b.layer.borderColor = [sk.separator CGColor];
        [b addTarget:self action:@selector(tapExpandedCandidate:) forControlEvents:UIControlEventTouchUpInside];
        objc_setAssociatedObject(b, "ime_idx", @(i), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [grid addSubview:b];
    }
    NSInteger rows = (self.candidates.count + cols - 1) / cols;
    grid.contentSize = CGSizeMake(grid.bounds.size.width, 8 + rows * (bh + gap));
}

- (void)tapExpandedCandidate:(UIButton *)sender {
    NSInteger idx = [objc_getAssociatedObject(sender, "ime_idx") integerValue];
    [self hideExpandedCandidates];
    [self tapCandidateAtIndex:idx];
}

#pragma mark - 左下角「常用」：高频整句 / 短语面板，长按才切系统键盘

- (void)handleNextKeyboardLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    [self hideExpandedCandidates];
    [self handleInputModeListFromView:g.view withEvent:nil];
}

- (UIView *)phrasePanelShell {
    [self hidePhraseEditor];
    [self hideExpandedCandidates];
    self.candidatesExpanded = YES;
    IMESkin *sk = [IMESkin shared];
    UIView *panel = [[UIView alloc] initWithFrame:self.view.bounds];
    panel.backgroundColor = sk.keyboardBg;
    panel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:panel];
    self.expandPanel = panel;
    return panel;
}

- (void)showPhrasePanel {
    UIView *panel = [self phrasePanelShell];
    IMESkin *sk = [IMESkin shared];
    CGFloat W = panel.bounds.size.width, H = panel.bounds.size.height;

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(W - 72, 4, 64, 28);
    [close setTitle:@"收起 ▴" forState:UIControlStateNormal];
    [close setTitleColor:sk.accent forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont boldSystemFontOfSize:12.5];
    [close addTarget:self action:@selector(hideExpandedCandidates) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:close];

    UIButton *edit = [UIButton buttonWithType:UIButtonTypeSystem];
    edit.frame = CGRectMake(W - 142, 4, 64, 28);
    [edit setTitle:@"编辑" forState:UIControlStateNormal];
    [edit setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    edit.titleLabel.font = [UIFont boldSystemFontOfSize:12.5];
    edit.backgroundColor = sk.accent;
    edit.layer.cornerRadius = 6;
    [edit addTarget:self action:@selector(enterPhraseEditor) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:edit];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(12, 4, W - 160, 28)];
    title.text = @"常用整句 · 点一下上屏（长按「常用」切键盘）";
    title.font = [UIFont boldSystemFontOfSize:11];
    title.textColor = [UIColor colorWithRed:0.42 green:0.46 blue:0.52 alpha:1.0];
    [panel addSubview:title];

    UIScrollView *grid = [[UIScrollView alloc] initWithFrame:CGRectMake(6, 36, W - 12, H - 42)];
    grid.backgroundColor = [UIColor clearColor];
    [panel addSubview:grid];

    NSArray<NSString *> *custom = [[IMEStore shared] allCustomPhrases];
    NSArray<NSString *> *phrases = [[IMEEngine shared] frequentPhrasesWithLimit:60];
    NSInteger cols = W < 370 ? 2 : 3;
    CGFloat gap = 6, side = 4;
    CGFloat bw = (grid.bounds.size.width - 2 * side - (cols - 1) * gap) / cols;
    CGFloat bh = 38;
    CGFloat y = 4;

    if (custom.count) {
        UILabel *sec = [[UILabel alloc] initWithFrame:CGRectMake(side, y, grid.bounds.size.width - 8, 20)];
        sec.text = [NSString stringWithFormat:@"我的常用（%@）", @"自定义 · 可编辑"];
        sec.font = [UIFont boldSystemFontOfSize:11];
        sec.textColor = sk.accent;
        [grid addSubview:sec];
        y += 24;
        for (NSInteger i = 0; i < (NSInteger)custom.count; i++) {
            NSInteger col = i % cols, row = i / cols;
            UIButton *b = [self phraseButton:custom[i] frame:CGRectMake(side + col * (bw + gap), y + row * (bh + gap), bw, bh) skin:sk];
            [grid addSubview:b];
        }
        NSInteger crows = (custom.count + cols - 1) / cols;
        y += crows * (bh + gap) + 8;
    }

    NSMutableArray<NSString *> *recommended = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet setWithArray:custom];
    for (NSString *p in phrases) {
        if ([seen containsObject:p]) continue;
        [seen addObject:p];
        [recommended addObject:p];
    }
    if (recommended.count) {
        UILabel *sec = [[UILabel alloc] initWithFrame:CGRectMake(side, y, grid.bounds.size.width - 8, 20)];
        sec.text = @"推荐整句（高频 + 你的整句记忆）";
        sec.font = [UIFont boldSystemFontOfSize:11];
        sec.textColor = [UIColor colorWithRed:0.45 green:0.48 blue:0.53 alpha:1.0];
        [grid addSubview:sec];
        y += 24;
        for (NSInteger i = 0; i < (NSInteger)recommended.count; i++) {
            NSInteger col = i % cols, row = i / cols;
            UIButton *b = [self phraseButton:recommended[i] frame:CGRectMake(side + col * (bw + gap), y + row * (bh + gap), bw, bh) skin:sk];
            [grid addSubview:b];
        }
        NSInteger rrows = (recommended.count + cols - 1) / cols;
        y += rrows * (bh + gap) + 8;
    }
    grid.contentSize = CGSizeMake(grid.bounds.size.width, y + 8);
}

- (UIButton *)phraseButton:(NSString *)text frame:(CGRect)frame skin:(IMESkin *)sk {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = frame;
    [b setTitle:text forState:UIControlStateNormal];
    [b setTitleColor:sk.textColor forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:14];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.6;
    b.backgroundColor = [UIColor whiteColor];
    b.layer.cornerRadius = 6;
    b.layer.borderWidth = 1;
    b.layer.borderColor = [sk.separator CGColor];
    [b addTarget:self action:@selector(tapPhrasePanelItem:) forControlEvents:UIControlEventTouchUpInside];
    objc_setAssociatedObject(b, "ime_word", text, OBJC_ASSOCIATION_COPY_NONATOMIC);
    return b;
}

- (void)tapPhrasePanelItem:(UIButton *)sender {
    NSString *w = objc_getAssociatedObject(sender, "ime_word");
    [self hideExpandedCandidates];
    if (w.length) [self commitText:w];
}

#pragma mark - 自定义常用语句编辑（直接用本键盘打字录入，不依赖系统键盘）

- (void)enterPhraseEditor {
    self.editingPhrases = nil;
    self.phraseEditMode = NO;
    self.editingPhraseIndex = -1;
    [self clearComposing];
    [self showPhraseEditor];
}

- (void)showPhraseEditor {
    NSMutableArray *keep = self.editingPhrases;
    if (self.expandPanel) {
        [self.expandPanel removeFromSuperview];
        self.expandPanel = nil;
    }
    self.candidatesExpanded = NO;
    if (self.phraseEditorBar) {
        [self.phraseEditorBar removeFromSuperview];
        self.phraseEditorBar = nil;
    }
    if (!keep) {
        keep = [[[IMEStore shared] allCustomPhrases] mutableCopy] ?: [NSMutableArray array];
    }
    self.editingPhrases = keep;
    if (self.editingPhraseIndex >= (NSInteger)keep.count) {
        self.editingPhraseIndex = keep.count - 1;
    }
    if (!self.phraseEditMode) self.editingPhraseIndex = -1;

    IMESkin *sk = [IMESkin shared];
    CGFloat W = CGRectGetWidth(self.view.bounds);
    CGFloat topY = MAX(0.0, CGRectGetHeight(self.view.bounds) - [self desiredKeyboardHeight]);
    // 关键：编辑条只盖「顶栏 + 整句栏」这一条，绝不压住候选栏、标点栏和键面。
    // 编辑常用语句时，下面的候选栏（单字/词组）、符号/标点键、字母/九键、空格删除全都照常可用，
    // 点候选 → appendPhraseEditText 直接写进当前草稿，不会再出现「点了没反应」。
    CGFloat stripH = MAX(58.0, self.topBarHeight + self.sentenceBarHeight);
    UIView *bar = [[UIView alloc] initWithFrame:CGRectMake(0, topY, W, stripH)];
    bar.backgroundColor = sk.keyboardBg;
    bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.view addSubview:bar];
    self.phraseEditorBar = bar;

    CGFloat rowH = MAX(18.0, (stripH - 3.0) / 3.0);

    // 第一行：标题 + 保存 / ＋新增 / 完成 / 收起
    CGFloat bw = 44, bgap = 3;
    CGFloat bh = MAX(16.0, MIN(22.0, rowH - 2.0));
    NSArray *titles = @[@"保存", @"＋新增", @"完成", @"收起"];
    NSArray *sels = @[@"saveCustomPhrases", @"addCustomPhraseRow", @"finishPhraseEdit", @"hidePhraseEditor"];
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        CGFloat bx = W - ((CGFloat)titles.count - i) * (bw + bgap) - 2;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake(bx, 1, bw, bh);
        [b setTitle:titles[i] forState:UIControlStateNormal];
        BOOL accent = (i == 0 || i == 2);
        [b setTitleColor:accent ? [UIColor whiteColor] : sk.accent forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:10.5];
        b.backgroundColor = accent ? sk.accent : [UIColor whiteColor];
        b.layer.cornerRadius = 4;
        if (!accent) {
            b.layer.borderWidth = 1;
            b.layer.borderColor = [sk.accent CGColor];
        }
        b.tag = 8200 + i;
        [b addTarget:self action:NSSelectorFromString(sels[i]) forControlEvents:UIControlEventTouchUpInside];
        [bar addSubview:b];
    }
    CGFloat titleW = MAX(48.0, W - 4 * (bw + bgap) - 14);
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(8, 1, titleW, bh)];
    title.text = @"编辑常用 · 下面候选/标点/键盘照常点选";
    title.font = [UIFont boldSystemFontOfSize:10];
    title.textColor = [UIColor colorWithRed:0.42 green:0.46 blue:0.52 alpha:1.0];
    title.adjustsFontSizeToFitWidth = YES;
    title.minimumScaleFactor = 0.65;
    [bar addSubview:title];

    // 第二行：已存语句 chips（点选进入编辑，点 × 删除）
    UIScrollView *chips = [[UIScrollView alloc] initWithFrame:CGRectMake(6, 1 + rowH, W - 12, rowH)];
    chips.showsHorizontalScrollIndicator = NO;
    [bar addSubview:chips];
    CGFloat cx = 0;
    if (keep.count == 0) {
        UILabel *empty = [[UILabel alloc] initWithFrame:CGRectMake(4, 0, MAX(60, chips.bounds.size.width - 8), rowH)];
        empty.text = @"还没有自定义语句：点「＋新增」，直接在下面键盘打字，点候选写入";
        empty.font = [UIFont systemFontOfSize:10];
        empty.textColor = [UIColor colorWithRed:0.55 green:0.58 blue:0.63 alpha:1.0];
        empty.adjustsFontSizeToFitWidth = YES;
        empty.minimumScaleFactor = 0.6;
        [chips addSubview:empty];
    } else {
        for (NSInteger i = 0; i < (NSInteger)keep.count; i++) {
            NSString *str = keep[i];
            CGFloat cw = MIN(150.0, MAX(56.0, str.length * 13.0 + 34.0));
            UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
            chip.frame = CGRectMake(cx, 0, cw, MAX(16.0, rowH - 2.0));
            [chip setTitle:[NSString stringWithFormat:@"%ld.%@", (long)(i + 1), str]
                  forState:UIControlStateNormal];
            chip.titleLabel.font = [UIFont systemFontOfSize:11];
            chip.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
            chip.titleLabel.adjustsFontSizeToFitWidth = YES;
            chip.titleLabel.minimumScaleFactor = 0.7;
            BOOL active = (self.phraseEditMode && self.editingPhraseIndex == i);
            [chip setTitleColor:active ? [UIColor whiteColor] : sk.textColor forState:UIControlStateNormal];
            chip.backgroundColor = active ? sk.accent : [UIColor whiteColor];
            chip.layer.cornerRadius = 4;
            chip.layer.borderWidth = 1;
            chip.layer.borderColor = [(active ? sk.accent : sk.separator) CGColor];
            chip.tag = 8000 + i;
            [chip addTarget:self action:@selector(selectCustomPhraseRow:) forControlEvents:UIControlEventTouchUpInside];
            [chips addSubview:chip];

            UIButton *del = [UIButton buttonWithType:UIButtonTypeSystem];
            del.frame = CGRectMake(cx + cw - 18, 0, 18, MAX(16.0, rowH - 2.0));
            [del setTitle:@"×" forState:UIControlStateNormal];
            [del setTitleColor:[UIColor colorWithRed:0.85 green:0.25 blue:0.25 alpha:1.0] forState:UIControlStateNormal];
            del.titleLabel.font = [UIFont boldSystemFontOfSize:12];
            del.backgroundColor = [UIColor clearColor];
            del.tag = 8100 + i;
            [del addTarget:self action:@selector(deleteCustomPhrase:) forControlEvents:UIControlEventTouchUpInside];
            [chips addSubview:del];
            cx += cw + 4;
        }
        chips.contentSize = CGSizeMake(cx, rowH);
    }

    // 第三行：当前草稿预览 + 标点快捷键（点一下直接写进草稿）
    CGFloat y3 = 1 + rowH * 2.0;
    NSArray<NSString *> *puncs = @[@"，", @"。", @"？", @"！", @"、", @"…"];
    CGFloat pw = 24, pgap = 2;
    NSInteger pn = (NSInteger)puncs.count;
    for (NSInteger i = 0; i < pn; i++) {
        UIButton *pb = [UIButton buttonWithType:UIButtonTypeSystem];
        pb.frame = CGRectMake(W - ((CGFloat)pn - i) * (pw + pgap) - 3, y3, pw, MAX(16.0, rowH - 2.0));
        [pb setTitle:puncs[i] forState:UIControlStateNormal];
        [pb setTitleColor:sk.accent forState:UIControlStateNormal];
        pb.titleLabel.font = [UIFont systemFontOfSize:12.5];
        pb.backgroundColor = [UIColor whiteColor];
        pb.layer.cornerRadius = 4;
        pb.layer.borderWidth = 1;
        pb.layer.borderColor = [sk.separator CGColor];
        objc_setAssociatedObject(pb, "ime_punc", puncs[i], OBJC_ASSOCIATION_COPY_NONATOMIC);
        [pb addTarget:self action:@selector(tapPhrasePunctuation:) forControlEvents:UIControlEventTouchUpInside];
        [bar addSubview:pb];
    }
    UILabel *preview = [[UILabel alloc] initWithFrame:CGRectMake(8, y3,
                          MAX(60.0, W - pn * (pw + pgap) - 12), MAX(16.0, rowH - 2.0))];
    preview.font = [UIFont systemFontOfSize:11.5];
    preview.textColor = sk.textColor;
    preview.adjustsFontSizeToFitWidth = YES;
    preview.minimumScaleFactor = 0.65;
    if (self.phraseEditMode && self.editingPhraseIndex >= 0 &&
        self.editingPhraseIndex < (NSInteger)keep.count) {
        NSString *cur = keep[self.editingPhraseIndex];
        preview.text = [NSString stringWithFormat:@"第 %ld 条：%@", (long)(self.editingPhraseIndex + 1),
                        cur.length ? cur : @"（在下方打字，点候选/标点写入）"];
    } else {
        preview.text = @"点「＋新增」或点上面某条，再在下方键盘打字，点候选写入";
    }
    [bar addSubview:preview];
}

- (void)tapPhrasePunctuation:(UIButton *)sender {
    NSString *p = objc_getAssociatedObject(sender, "ime_punc");
    if (p.length == 0) return;
    if (self.candidates.count > 0) {
        // 草稿正在拼写时，先把当前选中候选落进草稿（与主键盘标点键一致）
        // 这里不自动提交，让用户自己决定；直接写标点
    }
    [self appendPhraseEditText:p];
}

- (void)selectCustomPhraseRow:(UIButton *)sender {
    NSInteger idx = sender.tag - 8000;
    if (idx < 0 || idx >= (NSInteger)self.editingPhrases.count) return;
    self.editingPhraseIndex = idx;
    self.phraseEditMode = YES;
    [self clearComposing];
    [self showPhraseEditor];
}

- (void)tapEditorCandidate:(UIButton *)sender {
    NSInteger idx = [objc_getAssociatedObject(sender, "ime_idx") integerValue];
    [self tapCandidateAtIndex:idx];
}

- (void)finishPhraseEdit {
    self.phraseEditMode = NO;
    self.editingPhraseIndex = -1;
    [self clearComposing];
    [self showPhraseEditor];
}

- (void)appendPhraseEditText:(NSString *)text {
    if (text.length == 0 || !self.editingPhrases) return;
    NSInteger idx = self.phraseEditMode ? self.editingPhraseIndex : -1;
    if (idx < 0 || idx >= (NSInteger)self.editingPhrases.count) {
        [self.editingPhrases addObject:text];
        self.editingPhraseIndex = self.editingPhrases.count - 1;
        self.phraseEditMode = YES;
    } else {
        self.editingPhrases[idx] = [self.editingPhrases[idx] stringByAppendingString:text];
    }
    [self showPhraseEditor];
}

- (void)addCustomPhraseRow {
    if (!self.editingPhrases) self.editingPhrases = [NSMutableArray array];
    [self.editingPhrases addObject:@""];
    self.editingPhraseIndex = self.editingPhrases.count - 1;
    self.phraseEditMode = YES;
    [self clearComposing];
    [self showPhraseEditor];
}

- (void)deleteCustomPhrase:(UIButton *)sender {
    NSInteger idx = sender.tag - 8100;
    if (idx < 0 || idx >= (NSInteger)self.editingPhrases.count) return;
    [self.editingPhrases removeObjectAtIndex:idx];
    if (self.phraseEditMode) {
        if (self.editingPhrases.count == 0) {
            self.phraseEditMode = NO;
            self.editingPhraseIndex = -1;
        } else {
            self.editingPhraseIndex = MIN(self.editingPhraseIndex, (NSInteger)self.editingPhrases.count - 1);
        }
    }
    [self clearComposing];
    [self showPhraseEditor];
}

- (void)saveCustomPhrases {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSString *raw in self.editingPhrases) {
        NSString *s = [raw stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (s.length == 0 || [seen containsObject:s]) continue;
        [seen addObject:s];
        [out addObject:s];
    }
    [[IMEStore shared] setCustomPhrases:out];
    self.editingPhrases = nil;
    self.phraseEditMode = NO;
    self.editingPhraseIndex = -1;
    [self clearComposing];
    [self showPhrasePanel];
}

- (void)tapCandidate:(UIButton *)sender {
    NSString *w = objc_getAssociatedObject(sender, "ime_word");
    if (w.length == 0) return;
    if (self.mode == IMEKeyboardModeEnglish26) {
        [self commitCommand:w];
        return;
    }
    if (self.candidateSource == IMECandidateSourceHandwriting) {
        [self commitText:w];
        [self.handwritingView clearAll];
        self.candidateSource = IMECandidateSourceNone;
        self.candidates = @[];
        [self layoutCandidateBar];
    } else {
        [self commitCandidate:w];
    }
}

- (void)tapPunctuation:(UIButton *)sender {
    NSString *p = objc_getAssociatedObject(sender, "ime_word");
    if (!p.length) return;
    if (self.phraseEditMode) [self appendPhraseEditText:p];
    else [self.textDocumentProxy insertText:p];
}

- (void)handleCandidateSwipe:(UISwipeGestureRecognizer *)g {
    if (self.candidates.count == 0) return;
    NSInteger delta = (g.direction == UISwipeGestureRecognizerDirectionLeft) ? 1 : -1;
    NSInteger n = (NSInteger)self.candidates.count;
    self.selectedCandidateIndex = (self.selectedCandidateIndex + delta + n) % n;
    [self layoutCandidateBar];
    [self layoutTopBar];
}

- (void)tapCandidateAtIndex:(NSInteger)idx {
    if (idx < 0 || idx >= (NSInteger)self.candidates.count) return;
    self.selectedCandidateIndex = idx;
    NSString *w = self.candidates[idx];
    if (self.candidateSource == IMECandidateSourceHandwriting) {
        [self commitText:w];
        [self.handwritingView clearAll];
        self.candidateSource = IMECandidateSourceNone;
        self.candidates = @[];
        [self layoutCandidateBar];
    } else {
        [self commitCandidate:w];
    }
    self.abcSelectMode = NO;
    [self rebuildKeys];
}

- (void)handleLetterLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIButton *b = (UIButton *)g.view;
    NSString *t = [b.currentTitle lowercaseString];
    if (t.length != 1) return;
    unichar c = [t characterAtIndex:0];
    if (c < 'a' || c > 'z') return;
    [self tapCandidateAtIndex:(NSInteger)(c - 'a')];
}

- (void)hideT9LetterPanel {
    if (self.t9LetterPanel) {
        [self.t9LetterPanel removeFromSuperview];
        self.t9LetterPanel = nil;
    }
}

- (void)handleT9LetterLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIButton *b = (UIButton *)g.view;
    NSString *title = b.currentTitle ?: @"";
    if (title.length < 2) return;
    unichar d = [title characterAtIndex:0];
    if (d < '2' || d > '9') return;
    static const char *map[] = {"", "", "abc", "def", "ghi", "jkl", "mno", "pqrs", "tuv", "wxyz"};
    const char *letters = map[d - '0'];
    [self hideT9LetterPanel];

    UIView *overlay = [[UIView alloc] initWithFrame:self.view.bounds];
    overlay.backgroundColor = [UIColor colorWithWhite:0 alpha:0.12];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(hideT9LetterPanel)];
    [overlay addGestureRecognizer:tap];
    [self.view addSubview:overlay];

    IMESkin *sk = [IMESkin shared];
    NSInteger n = (NSInteger)strlen(letters);
    CGFloat bw = 40, gap = 6, side = 8;
    CGFloat bwTotal = side * 2 + (n + 1) * bw + n * gap;
    CGFloat bh = 40;
    CGFloat wx = MIN(MAX(4, CGRectGetMidX([b convertRect:b.bounds toView:self.view]) - bwTotal / 2.0),
                     CGRectGetWidth(self.view.bounds) - bwTotal - 4);
    CGFloat wy = MAX(4, CGRectGetMinY([b convertRect:b.bounds toView:self.view]) - bh - 8);
    UIView *panel = [[UIView alloc] initWithFrame:CGRectMake(wx, wy, bwTotal, bh)];
    panel.backgroundColor = sk.keyboardBg;
    panel.layer.cornerRadius = 9;
    panel.layer.borderWidth = 1;
    panel.layer.borderColor = [sk.separator CGColor];
    panel.layer.shadowColor = [UIColor blackColor].CGColor;
    panel.layer.shadowOpacity = 0.18;
    panel.layer.shadowRadius = 8;
    panel.layer.shadowOffset = CGSizeMake(0, 3);
    [overlay addSubview:panel];

    NSMutableArray<NSString *> *items = [NSMutableArray arrayWithObject:[NSString stringWithFormat:@"数字%c", d]];
    for (NSInteger i = 0; i < n; i++) [items addObject:[NSString stringWithFormat:@"%c", letters[i]]];
    for (NSInteger i = 0; i < (NSInteger)items.count; i++) {
        UIButton *k = [UIButton buttonWithType:UIButtonTypeCustom];
        k.frame = CGRectMake(side + i * (bw + gap), 4, bw, bh - 8);
        NSString *t = items[i];
        [k setTitle:t forState:UIControlStateNormal];
        k.titleLabel.font = [UIFont boldSystemFontOfSize:(i == 0 ? 10.5 : 18)];
        BOOL isDigit = (i == 0);
        [k setTitleColor:isDigit ? sk.accent : [UIColor whiteColor] forState:UIControlStateNormal];
        k.backgroundColor = isDigit ? [UIColor whiteColor] : sk.accent;
        k.layer.cornerRadius = 6;
        k.layer.borderWidth = isDigit ? 1 : 0;
        k.layer.borderColor = [sk.accent CGColor];
        objc_setAssociatedObject(k, "ime_t9pick", t, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [k addTarget:self action:@selector(tapT9LetterPick:) forControlEvents:UIControlEventTouchUpInside];
        [panel addSubview:k];
    }
    self.t9LetterPanel = overlay;
}

- (void)tapT9LetterPick:(UIButton *)sender {
    NSString *pick = objc_getAssociatedObject(sender, "ime_t9pick");
    [self hideT9LetterPanel];
    if (pick.length == 0) return;
    unichar c = [pick characterAtIndex:0];
    if (c >= 'a' && c <= 'z') {
        // 字母输入：追加到字母串（之前如果是数字串则改为字母输入），候选直接出 QQ / qq
        BOOL hasDigit = NO;
        for (NSUInteger i = 0; i < self.composing.length; i++) {
            unichar x = [self.composing characterAtIndex:i];
            if (x >= '0' && x <= '9') { hasDigit = YES; break; }
        }
        if (hasDigit) self.composing = @"";
        self.composing = [self.composing stringByAppendingFormat:@"%C", c];
        self.candidateSource = IMECandidateSourcePinyin;
        [self reloadCandidates];
        [self reloadPredictions];
        return;
    }
    if (c >= '2' && c <= '9') {
        // 主动点「数字X」才进入数字拼音输入
        [self typeT9Digit:[NSString stringWithFormat:@"%C", c]];
    }
}

- (void)handleT9DigitLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    UIButton *b = (UIButton *)g.view;
    NSString *t = b.currentTitle ?: @"";
    if (t.length == 0) return;
    unichar c = [t characterAtIndex:0];
    if (c < '1' || c > '9') return;
    [self tapCandidateAtIndex:(NSInteger)(c - '1')];
}

- (void)handleShiftLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    if (self.candidates.count == 0) return;
    self.abcSelectMode = !self.abcSelectMode;
    [self layoutTopBar];
    [self rebuildKeys];
}

- (void)resetRecentSentence {
    [self.recentChinese setString:@""];
    [self.recentPinyin setString:@""];
    self.recentCommitTime = [NSDate date];
}

/* 真实按键校验：九键=纯数字，26 键=纯字母 */
- (BOOL)isAllDigits:(NSString *)s {
    if (s.length == 0) return NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c < '0' || c > '9') return NO;
    }
    return YES;
}

- (BOOL)isAllLetters:(NSString *)s {
    if (s.length == 0) return NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'))) return NO;
    }
    return YES;
}

/* 记选词：key 是用户真实按下的那一段键（九键数字串 / 26 键字母串），
   多音字、生僻词、自造词全部按真实按键记住，下次同样输入精确命中直接置顶 */
- (void)rememberSelection:(NSString *)word key:(NSString *)key {
    if (word.length == 0) return;
    NSString *k = key ?: @"";
    BOOL t9 = [self isAllDigits:k];
    [[IMEEngine shared] learnSelection:word forKey:k t9Mode:t9];
}

/* 连续上屏的中文自动记为整句：整句记忆用真实按键序列，下次同样输入整句置顶。
   一段话点选完（整串输入被一次消费掉）立刻收口重置，不会把两句话粘成一句导致记忆失效 */
- (void)recordRecentSentenceWithWord:(NSString *)word pinyin:(NSString *)py {
    if (word.length == 0) return;
    if (self.recentCommitTime.timeIntervalSinceNow < -12.0) [self resetRecentSentence];
    [self.recentChinese appendString:word];
    if (py.length) [self.recentPinyin appendString:py];
    self.recentCommitTime = [NSDate date];
    if (self.recentChinese.length >= 2) {
        NSString *key = self.recentPinyin ?: @"";
        if ([self isAllDigits:key]) {
            [[IMEEngine shared] learnSentence:self.recentChinese forKey:key t9Mode:YES];
        } else if ([self isAllLetters:key]) {
            [[IMEEngine shared] learnSentence:self.recentChinese forKey:key t9Mode:NO];
        } else {
            NSString *flat = nil, *t9 = nil;
            [[IMEEngine shared] sentencePinyinForChinese:self.recentChinese pinyin:&flat t9:&t9];
            [[IMEEngine shared] learnSentence:self.recentChinese pinyin:flat t9:t9];
        }
        if (self.recentPinyin.length == 0) {
            // 用词库拼音补一段键序列，保证下一次还能按同一个键命中
            NSString *flat = nil, *t9 = nil;
            [[IMEEngine shared] sentencePinyinForChinese:self.recentChinese pinyin:&flat t9:&t9];
            if (flat.length) self.recentPinyin = [flat mutableCopy];
        }
    }
    if (self.recentChinese.length > 30) {
        [self.recentChinese deleteCharactersInRange:NSMakeRange(0, self.recentChinese.length - 24)];
        [self.recentPinyin setString:@""];
    }
}

- (void)commitCandidate:(NSString *)word {
    if (self.phraseEditMode && self.editingPhrases) {
        NSInteger idx = self.editingPhraseIndex;
        if (idx >= 0 && idx < (NSInteger)self.editingPhrases.count) {
            self.composing = @"";
            self.candidateSource = IMECandidateSourceNone;
            self.abcSelectMode = NO;
            [self appendPhraseEditText:word];
            [self reloadCandidates];
            return;
        }
        // 编辑行已不存在（幽灵状态残留）：清掉状态，继续走正常上屏，绝不吞掉候选
        self.phraseEditMode = NO;
        self.editingPhrases = nil;
        self.editingPhraseIndex = -1;
        [self hidePhraseEditor];
    }
    [self hideExpandedCandidates];
    // 逐音节自选：点顶栏 hui 挑「回」后，自动消耗 hui 按键并跳到 lai 的同音字列表
    if (self.syllablePickIndex >= 0 && self.syllablePickIndex < (NSInteger)self.syllablePickKeys.count &&
        self.candidateSource == IMECandidateSourcePinyin) {
        NSInteger si = self.syllablePickIndex;
        NSString *seg = self.syllablePickKeys[si];
        NSString *py = self.syllablePickPinyin[si];
        NSString *ctx = [self currentContext];
        [self.textDocumentProxy insertText:word];
        [self rememberSelection:word key:py];
        if (ctx.length) [[IMEEngine shared] learnPrediction:word after:ctx];
        [self recordRecentSentenceWithWord:word pinyin:py];
        [[IMEStore shared] flush];
        NSUInteger offset = 0;
        for (NSInteger i = 0; i < si; i++) offset += self.syllablePickKeys[i].length;
        NSMutableString *rest = [self.composing mutableCopy];
        if (offset + seg.length <= rest.length) [rest deleteCharactersInRange:NSMakeRange(offset, seg.length)];
        self.composing = rest.length ? [rest copy] : @"";
        self.candidateSource = self.composing.length ? IMECandidateSourcePinyin : IMECandidateSourceNone;
        self.syllablePickIndex = -1;
        [self reloadCandidates];
        if (self.composing.length && self.syllablePickPinyin.count >= 1) {
            // 自动进入下一个音节的同音字，不用再点一次
            self.syllablePickIndex = 0;
            [self reloadCandidates];
        }
        [self reloadPredictions];
        return;
    }
    // 拼音自选上屏：点顶栏 yang 选中「阳」，只消耗这一整读音对应的按键，余下继续拼
    if (self.pinyinChoice.length && word.length == 1 &&
        self.candidateSource == IMECandidateSourcePinyin) {
        BOOL t9 = (self.mode == IMEKeyboardModeChinese9);
        NSString *consume = [[IMEEngine shared] keyForPinyin:self.pinyinChoice t9Mode:t9];
        NSString *ctx = [self currentContext];
        [self.textDocumentProxy insertText:word];
        [self rememberSelection:word key:self.pinyinChoice];
        if (ctx.length) [[IMEEngine shared] learnPrediction:word after:ctx];
        [[IMEStore shared] flush];
        self.pinyinChoice = nil;
        NSMutableString *rest = [self.composing mutableCopy];
        if (consume.length <= rest.length) [rest deleteCharactersInRange:NSMakeRange(0, consume.length)];
        self.composing = rest.length ? [rest copy] : @"";
        self.candidateSource = self.composing.length ? IMECandidateSourcePinyin : IMECandidateSourceNone;
        [self reloadCandidates];
        [self reloadPredictions];
        return;
    }
    // 分段上屏（通用）：不管点的是开头词、中间词还是结尾词（ne zai gan ma 里点「干嘛」），
    // 只消耗它自己那一段按键，余下拼音留在拼写区接着拼，
    // 绝不会因为点了「干嘛」就把「我想你了你在」整串吞掉。
    if (self.candidateSource == IMECandidateSourcePinyin && self.composing.length > 0) {
        NSRange kr = [[IMEEngine shared] keyRangeForWord:word input:self.composing];
        if (kr.location != NSNotFound && kr.length > 0) {
            NSString *key = [self.composing substringWithRange:kr];
            NSString *ctx2 = [self currentContext];
            [self.textDocumentProxy insertText:word];
            [self rememberSelection:word key:key];
            if (ctx2.length) [[IMEEngine shared] learnPrediction:word after:ctx2];
            [self recordRecentSentenceWithWord:word pinyin:key];
            [[IMEStore shared] flush];
            BOOL fullConsume = (kr.location == 0 && kr.length >= self.composing.length);
            NSMutableString *rest = [self.composing mutableCopy];
            if (kr.location + kr.length <= rest.length) [rest deleteCharactersInRange:kr];
            self.composing = rest.length ? [rest copy] : @"";
            self.candidateSource = self.composing.length ? IMECandidateSourcePinyin : IMECandidateSourceNone;
            self.abcSelectMode = NO;
            // 整串输入被这一个候选一次吃完（选的是整句/整词）：立刻收口，下一句单独记忆
            if (fullConsume && word.length >= 2) [self resetRecentSentence];
            [self reloadCandidates];
            [self reloadPredictions];
            return;
        }
    }
    // 逐音选字：点单字同音候选时只上屏这一字，剩余拼音留在拼写区继续挑下一个字
    if ([IMEStore shared].syllableSelect && self.candidateSource == IMECandidateSourcePinyin &&
        word.length == 1 && [[IMEEngine shared] word:word matchesFirstSyllableOfInput:self.composing]) {
        NSArray<NSString *> *segs = [[IMEEngine shared] syllablesForInput:self.composing];
        NSString *first = segs.firstObject ?: self.composing;
        NSString *ctx = [self currentContext];
        [self.textDocumentProxy insertText:word];
        [self rememberSelection:word key:first];
        if (ctx.length) [[IMEEngine shared] learnPrediction:word after:ctx];
        [self recordRecentSentenceWithWord:word pinyin:first];
        [[IMEStore shared] flush];
        NSMutableString *rest = [self.composing mutableCopy];
        if (first.length <= rest.length) [rest deleteCharactersInRange:NSMakeRange(0, first.length)];
        self.composing = rest.length ? [rest copy] : @"";
        self.candidateSource = self.composing.length ? IMECandidateSourcePinyin : IMECandidateSourceNone;
        self.abcSelectMode = NO;
        [self reloadCandidates];
        [self reloadPredictions];
        return;
    }
    // 真实按键：九键就是数字串、26 键就是字母串，不再改写成词库拼音（多音字会被改错）
    NSString *input = self.composing;
    NSString *ctx = [self currentContext];
    [self.textDocumentProxy insertText:word];
    [self rememberSelection:word key:input];
    if (ctx.length) [[IMEEngine shared] learnPrediction:word after:ctx];
    [self recordRecentSentenceWithWord:word pinyin:input];
    if (word.length >= 2) [self resetRecentSentence]; // 一次消费完整串输入 = 一句话收口
    [[IMEStore shared] flush];
    self.composing = @"";
    self.candidateSource = IMECandidateSourceNone;
    self.abcSelectMode = NO;
    [self reloadCandidates];
    [self reloadPredictions];
}

- (void)commitText:(NSString *)text {
    if (text.length == 0) return;
    if (self.phraseEditMode) {
        [self appendPhraseEditText:text];
        return;
    }
    [self.textDocumentProxy insertText:text];
    unichar c = [text characterAtIndex:0];
    if ((c >= 0x4E00 && c <= 0x9FFF)) {
        [self recordRecentSentenceWithWord:text pinyin:nil];
    } else {
        [self resetRecentSentence];
    }
    [self reloadPredictions];
}

#pragma mark - 手写

- (void)handwritingChanged {
    if (self.mode != IMEKeyboardModeHandwriting) return;
    self.candidateSource = IMECandidateSourceHandwriting;
    self.candidates = [self.handwritingView recognizeCandidatesWithLimit:10];
    self.sentenceCandidates = @[];
    [self layoutSentenceBar];
    [self layoutCandidateBar];
}

#pragma mark - 语音（键盘内直接识别，不跳转）

- (void)startVoice {
    // 键盘扩展里弹不出系统授权框：没授权就直接告诉用户去 App 里点一次「允许」
    if (![IMEVoiceRecorder permissionsGranted]) {
        self.voiceRecording = NO;
        [self updateVoiceUI];
        if (self.voiceStatusLabel) {
            self.voiceStatusLabel.text = @"请先打开「极跃输入法」App 一次，点「允许」麦克风与语音识别，再回来点开始录音";
        }
        return;
    }
    self.voiceRecording = YES;
    self.voiceText = @"";
    [self updateVoiceUI];
    __weak typeof(self) weak = self;
    [IMEVoiceRecorder shared].onPartial = ^(NSString *text) {
        weak.voiceText = text ?: @"";
        [weak updateVoiceUI];
    };
    [IMEVoiceRecorder shared].onFinish = ^(NSString *text, NSString *errMsg) {
        weak.voiceRecording = NO;
        if (text.length) {
            weak.voiceText = text;
            [weak updateVoiceUI];
            return;
        }
        weak.voiceText = @"";
        // 键盘扩展内没识别出来：把刚录到的音频交给宿主 App 识别（App 内授权/离线/在线都稳）
        NSData *audio = [IMEVoiceRecorder shared].lastAudioData;
        if (errMsg.length && audio.length > 2048 && weak.hasFullAccess) {
            NSString *token = [IMEVoiceBridge beginHandoffWithAudio:audio];
            if (token.length) {
                [[NSUserDefaults standardUserDefaults] setObject:token forKey:@"imeVoiceHandoffToken"];
                [[NSUserDefaults standardUserDefaults] synchronize];
                [weak updateVoiceUI];
                weak.voiceStatusLabel.text = @"已把录音交给极跃 App 识别，识别完切回这里点「上屏」";
                weak.voiceTextLabel.text = @"正在跳转到「极跃输入法」App 识别…";
                [weak openURLFromKeyboard:[NSURL URLWithString:[NSString stringWithFormat:@"jiyueime://voice?token=%@", token]]];
                [weak startVoicePollIfNeeded];
                return;
            }
        }
        [weak updateVoiceUI];
        if (errMsg.length && weak.voiceStatusLabel) weak.voiceStatusLabel.text = errMsg;
    };
    [[IMEVoiceRecorder shared] start];
}

- (void)openURLFromKeyboard:(NSURL *)url {
    // 键盘扩展没有 UIApplication.sharedApplication，沿响应链调用 UIApplication 的 openURL:
    SEL sel = NSSelectorFromString(@"openURL:");
    UIResponder *r = self;
    while (r) {
        if ([r respondsToSelector:sel]) {
            [r performSelector:sel withObject:url];
            return;
        }
        r = [r nextResponder];
    }
}

- (void)pollVoiceHandoffResult {
    NSString *token = [[NSUserDefaults standardUserDefaults] stringForKey:@"imeVoiceHandoffToken"];
    if (token.length == 0) return;
    NSString *text = [IMEVoiceBridge takeResultForToken:token];
    if (text.length == 0) return;
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"imeVoiceHandoffToken"];
    [[NSUserDefaults standardUserDefaults] synchronize];
    self.voiceText = text;
    [self updateVoiceUI];
    if (self.voiceStatusLabel) self.voiceStatusLabel.text = @"App 识别完成，点「上屏」插入";
}

- (void)startVoicePollIfNeeded {
    NSString *token = [[NSUserDefaults standardUserDefaults] stringForKey:@"imeVoiceHandoffToken"];
    if (token.length == 0) return;
    if (self.voicePollTimer) return;
    __weak typeof(self) weakSelf = self;
    self.voicePollTimer = [NSTimer scheduledTimerWithTimeInterval:0.9 repeats:YES block:^(NSTimer *t) {
        [weakSelf pollVoiceHandoffResult];
        NSString *tk = [[NSUserDefaults standardUserDefaults] stringForKey:@"imeVoiceHandoffToken"];
        if (tk.length == 0) {
            [t invalidate];
            weakSelf.voicePollTimer = nil;
        }
    }];
}

- (void)stopVoice {
    [[IMEVoiceRecorder shared] stop];
    self.voiceRecording = NO;
    [self updateVoiceUI];
}

- (void)cancelVoice {
    if ([IMEVoiceRecorder shared].recording) [[IMEVoiceRecorder shared] cancel];
    self.voiceRecording = NO;
}

- (void)updateVoiceUI {
    if (!self.voiceStatusLabel) return;
    IMESkin *sk = [IMESkin shared];
    self.voiceStatusLabel.textColor = sk.accent;
    [self.voiceToggleButton setTitle:self.voiceRecording ? @"停止录音" : @"开始录音" forState:UIControlStateNormal];
    self.voiceToggleButton.backgroundColor = sk.accent;
    self.voiceToggleButton.enabled = YES;
    if (!self.hasFullAccess) {
        self.voiceStatusLabel.text = @"语音需「允许完全访问」：请装「极跃输入法·完全访问」版，或在 设置→通用→键盘→极跃输入法 中开启";
        self.voiceTextLabel.text = @"开启完全访问后即可在键盘内直接语音转文字";
        self.voiceTextLabel.textColor = [UIColor colorWithRed:0.55 green:0.58 blue:0.63 alpha:1.0];
        self.voiceCommitButton.enabled = NO;
        return;
    }
    self.voiceStatusLabel.text = self.voiceRecording ? @"正在聆听，请说话…" :
        (self.voiceText.length ? @"识别完成，点「上屏」插入" : @"点「开始录音」在键盘内语音输入");
    self.voiceTextLabel.text = self.voiceText.length ? self.voiceText : @"识别结果会显示在这里";
    self.voiceTextLabel.textColor = self.voiceText.length ? sk.textColor : [UIColor colorWithRed:0.55 green:0.58 blue:0.63 alpha:1.0];
    [self.voiceToggleButton setTitle:self.voiceRecording ? @"停止录音" : @"开始录音" forState:UIControlStateNormal];
    self.voiceToggleButton.backgroundColor = sk.accent;
    self.voiceCommitButton.enabled = self.voiceText.length > 0;
}

#pragma mark - 键面

- (UIButton *)makeKey:(NSString *)title frame:(CGRect)frame special:(BOOL)special tag:(NSInteger)tag {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = frame;
    b.tag = tag;
    [b setTitle:title forState:UIControlStateNormal];
    CGFloat fs = title.length > 2 ? MIN(12.0, frame.size.height * 0.36)
                                  : MIN(20.0, frame.size.height * 0.60);
    b.titleLabel.font = [UIFont systemFontOfSize:fs weight:UIFontWeightRegular];
    b.titleLabel.adjustsFontSizeToFitWidth = YES;
    b.titleLabel.minimumScaleFactor = 0.6;
    b.titleLabel.numberOfLines = title.length > 2 ? 2 : 1;
    IMESkin *sk = [IMESkin shared];
    [b setTitleColor:sk.textColor forState:UIControlStateNormal];
    b.backgroundColor = special ? sk.specialKeyBg : sk.keyBg;
    b.layer.cornerRadius = 6;
    b.layer.shadowColor = [UIColor colorWithRed:0 green:0 blue:0 alpha:0.10].CGColor;
    b.layer.shadowOffset = CGSizeMake(0, 1);
    b.layer.shadowRadius = 0;
    if ([title isEqualToString:@"删除"]) {
        // 轻点一下删一格；按住 0.34 秒后进入连续快速删除
        [b addTarget:self action:@selector(deleteTouchDown:) forControlEvents:UIControlEventTouchDown];
        [b addTarget:self action:@selector(deleteTouchUp:) forControlEvents:UIControlEventTouchUpInside];
        [b addTarget:self action:@selector(deleteTouchCancel:) forControlEvents:UIControlEventTouchCancel | UIControlEventTouchDragExit];
    } else {
        [b addTarget:self action:@selector(tapKey:) forControlEvents:UIControlEventTouchUpInside];
    }
    if ([title isEqualToString:@"大写"] || [title isEqualToString:@"选词"]) {
        UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                                        action:@selector(handleShiftLongPress:)];
        lp.minimumPressDuration = 0.45;
        [b addGestureRecognizer:lp];
    } else if (title.length == 1) {
        unichar c = [title.lowercaseString characterAtIndex:0];
        if (c >= 'a' && c <= 'z') {
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                                            action:@selector(handleLetterLongPress:)];
            lp.minimumPressDuration = 0.45;
            [b addGestureRecognizer:lp];
        }
    } else if (self.mode == IMEKeyboardModeChinese9 && title.length > 1) {
        unichar c = [title characterAtIndex:0];
        if (c >= '2' && c <= '9') {
            // 长按 2~9 键：弹出该键的字母（p q r s）和数字本身，选字母就输入英文字母
            // （QQ / WX / ok…），真正做到「按字母出字母，只有主动选数字才出数字」
            UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                                            action:@selector(handleT9LetterLongPress:)];
            lp.minimumPressDuration = 0.38;
            [b addGestureRecognizer:lp];
        }
    }
    [self.keysContainer addSubview:b];
    return b;
}

typedef struct {
    CGFloat unit;
    CGFloat returnW;
    CGFloat returnX;
    CGFloat periodRight;
} IMEBottomMetrics;

// 底行几何基准：九键右侧功能列与「回车」等宽并右边缘齐平，1~9 三列放宽到「句号」右边缘
static IMEBottomMetrics imeBottomMetrics(CGFloat W, CGFloat gap, CGFloat side) {
    CGFloat avail = W - 2 * side - 5 * gap;
    CGFloat unit = avail / 9.3;
    IMEBottomMetrics m;
    m.unit = unit;
    m.returnW = unit * 1.95;
    m.returnX = W - side - m.returnW;
    m.periodRight = side + unit * 7.35 + 4 * gap; // 句号右边缘 = 回车左边缘 - gap
    return m;
}

- (void)rebuildKeys {
    UIView *box = self.keysContainer;
    for (UIView *v in box.subviews) [v removeFromSuperview];

    CGFloat W = box.bounds.size.width, H = box.bounds.size.height;
    if (W <= 0 || H <= 0) return;
    CGFloat gap = self.keyGap, side = self.keySide, topGap = 5;
    CGFloat rowH = MAX(18, (H - topGap - 3 * gap) / 4.0);
    CGFloat bottomY = topGap + 3 * (rowH + gap);

    if (self.mode == IMEKeyboardModeHandwriting) {
        self.handwritingView.frame = CGRectMake(0, 0, W, H - rowH - gap);
        self.handwritingView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [box addSubview:self.handwritingView];
        [self drawBottomRowY:(H - rowH) rowH:rowH handwriting:YES];
        return;
    }

    if (self.mode == IMEKeyboardModeVoice) {
        CGFloat ph = H - rowH - gap;
        IMESkin *sk = [IMESkin shared];
        UIView *panel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, W, ph)];
        panel.backgroundColor = sk.barBg;
        [box addSubview:panel];

        self.voiceStatusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 4, W - 32, 34)];
        self.voiceStatusLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightMedium];
        self.voiceStatusLabel.numberOfLines = 2;
        [panel addSubview:self.voiceStatusLabel];

        self.voiceTextLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 40, W - 32, MAX(18, ph - 86))];
        self.voiceTextLabel.font = [UIFont systemFontOfSize:16];
        self.voiceTextLabel.numberOfLines = 0;
        [panel addSubview:self.voiceTextLabel];

        CGFloat btnW = (W - 40) / 2.0;
        self.voiceToggleButton = [UIButton buttonWithType:UIButtonTypeSystem];
        self.voiceToggleButton.frame = CGRectMake(16, ph - 38, btnW, 30);
        [self.voiceToggleButton setTitle:@"开始录音" forState:UIControlStateNormal];
        [self.voiceToggleButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        self.voiceToggleButton.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        self.voiceToggleButton.layer.cornerRadius = 7;
        [self.voiceToggleButton addTarget:self action:@selector(tapVoiceToggle) forControlEvents:UIControlEventTouchUpInside];
        [panel addSubview:self.voiceToggleButton];

        self.voiceCommitButton = [UIButton buttonWithType:UIButtonTypeSystem];
        self.voiceCommitButton.frame = CGRectMake(24 + btnW, ph - 38, btnW, 30);
        [self.voiceCommitButton setTitle:@"上屏" forState:UIControlStateNormal];
        [self.voiceCommitButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        self.voiceCommitButton.backgroundColor = [UIColor colorWithRed:0.20 green:0.70 blue:0.35 alpha:1.0];
        self.voiceCommitButton.titleLabel.font = [UIFont boldSystemFontOfSize:15];
        self.voiceCommitButton.layer.cornerRadius = 7;
        [self.voiceCommitButton addTarget:self action:@selector(tapVoiceCommit) forControlEvents:UIControlEventTouchUpInside];
        [panel addSubview:self.voiceCommitButton];

        [self updateVoiceUI];
        [self drawBottomRowY:(H - rowH) rowH:rowH handwriting:NO];
        return;
    }

    if (self.mode == IMEKeyboardModeNumeric9) {
        // 左下「123」直达纯数字九键：只有 1~9、0、清空、删除，不掺字母、英文和标点
        IMEBottomMetrics bm = imeBottomMetrics(W, gap, side);
        CGFloat colW = (bm.periodRight - side - 2 * gap) / 3.0;
        NSArray<NSArray<NSString *> *> *rows = @[
            @[@"1", @"2", @"3", @"清空"],
            @[@"4", @"5", @"6", @"0"],
            @[@"7", @"8", @"9", @"删除"]
        ];
        for (NSInteger r = 0; r < 3; r++) {
            CGFloat y = topGap + r * (rowH + gap);
            NSArray<NSString *> *row = rows[r];
            for (NSInteger c = 0; c < 3; c++) {
                [self makeKey:row[c] frame:CGRectMake(side + c * (colW + gap), y, colW, rowH)
                     special:NO tag:1000 + c];
            }
            [self makeKey:row[3] frame:CGRectMake(bm.returnX, y, bm.returnW, rowH)
                 special:YES tag:1003];
        }
        [self drawBottomRowY:bottomY rowH:rowH handwriting:NO];
        return;
    }

    if (self.mode == IMEKeyboardModeChinese9) {
        // 右侧「清空 / 数字 / 删除」与底行「回车」等宽并右边缘齐平；
        // 1~9 三列放宽到「句号」右边缘，3 / 6 / 9 竖成一线，列间距与底行统一
        IMEBottomMetrics bm = imeBottomMetrics(W, gap, side);
        CGFloat colW = (bm.periodRight - side - 2 * gap) / 3.0;
        NSArray<NSArray<NSString *> *> *rows = @[
            @[@"1 标点", @"2 abc", @"3 def", @"清空"],
            @[@"4 ghi", @"5 jkl", @"6 mno", @"数字"],
            @[@"7 pqrs", @"8 tuv", @"9 wxyz", @"删除"]
        ];
        for (NSInteger r = 0; r < 3; r++) {
            CGFloat y = topGap + r * (rowH + gap);
            NSArray<NSString *> *row = rows[r];
            for (NSInteger c = 0; c < 3; c++) {
                [self makeKey:row[c] frame:CGRectMake(side + c * (colW + gap), y, colW, rowH)
                     special:NO tag:1000 + c];
            }
            [self makeKey:row[3] frame:CGRectMake(bm.returnX, y, bm.returnW, rowH)
                 special:YES tag:1003];
        }
        [self drawBottomRowY:bottomY rowH:rowH handwriting:NO];
        return;
    }

    if (self.mode == IMEKeyboardModeSymbols) {
        // 符号分类页：上面候选栏横排分类，键面 3 行 × 10 = 29 个符号 + 第 30 键「删除」
        NSArray<NSDictionary *> *cats = imeSymbolCategories();
        NSInteger ci = MAX(0, MIN(self.symbolCategoryIndex, (NSInteger)cats.count - 1));
        self.symbolCategoryIndex = ci;
        NSArray<NSString *> *syms = cats[ci][@"items"];
        for (NSInteger r = 0; r < 3; r++) {
            NSMutableArray<NSString *> *row = [NSMutableArray arrayWithCapacity:10];
            for (NSInteger c = 0; c < 10; c++) {
                NSInteger idx = r * 10 + c;
                if (idx == 29) [row addObject:@"删除"];
                else if (idx < (NSInteger)syms.count) [row addObject:syms[idx]];
                else [row addObject:@""];
            }
            [self drawRow:row y:topGap + r * (rowH + gap) rowH:rowH indent:0
                 specials:(r == 2 ? @[@9] : nil)];
        }
        [self drawBottomRowY:bottomY rowH:rowH handwriting:NO];
        return;
    }

    if (self.mode == IMEKeyboardModeNumbers) {
        NSArray *r1 = @[@"1", @"2", @"3", @"4", @"5", @"6", @"7", @"8", @"9", @"0"];
        NSArray *r2 = @[@"-", @"/", @":", @";", @"(", @")", @"¥", @"&", @"@", @"\""];
        NSArray *r3 = @[@"九键", @".", @",", @"?", @"!", @"'", @"删除"];
        [self drawRow:r1 y:topGap rowH:rowH indent:0 specials:nil];
        [self drawRow:r2 y:topGap + rowH + gap rowH:rowH indent:0 specials:nil];
        [self drawRow:r3 y:topGap + 2*(rowH + gap) rowH:rowH indent:0 specials:@[@(6)]];
        [self drawBottomRowY:bottomY rowH:rowH handwriting:NO];
        return;
    }

    if (self.mode == IMEKeyboardModeEnglish26) {
        [self drawRow:@[@"Q", @"W", @"E", @"R", @"T", @"Y", @"U", @"I", @"O", @"P"] y:topGap rowH:rowH indent:0 specials:nil];
        [self drawRow:@[@"A", @"S", @"D", @"F", @"G", @"H", @"J", @"K", @"L"] y:topGap + rowH + gap rowH:rowH indent:0.5 specials:nil];
        [self drawRow:@[self.shiftOn ? @"小写" : @"大写", @"Z", @"X", @"C", @"V", @"B", @"N", @"M", @"删除"]
                    y:topGap + 2*(rowH + gap) rowH:rowH indent:0 specials:@[@(0), @(8)]];
    } else {
        [self drawRow:@[@"q", @"w", @"e", @"r", @"t", @"y", @"u", @"i", @"o", @"p"] y:topGap rowH:rowH indent:0 specials:nil];
        [self drawRow:@[@"a", @"s", @"d", @"f", @"g", @"h", @"j", @"k", @"l"] y:topGap + rowH + gap rowH:rowH indent:0.5 specials:nil];
        [self drawRow:@[self.abcSelectMode ? @"选词" : @"大写", @"z", @"x", @"c", @"v", @"b", @"n", @"m", @"删除"]
                    y:topGap + 2*(rowH + gap) rowH:rowH indent:0 specials:@[@(0), @(8)]];
    }
    [self drawBottomRowY:bottomY rowH:rowH handwriting:NO];
}

- (void)drawRow:(NSArray<NSString *> *)keys
              y:(CGFloat)y
          rowH:(CGFloat)rowH
        indent:(CGFloat)indent
       specials:(NSArray<NSNumber *> * _Nullable)specials {
    CGFloat W = self.keysContainer.bounds.size.width;
    CGFloat gap = self.keyGap, side = self.keySide;
    CGFloat indentPx = indent * ((W - 2 * side) / 10.0);
    CGFloat avail = W - 2 * side - (keys.count - 1) * gap - indentPx;
    CGFloat unit = avail / (keys.count + 0.4 * (CGFloat)specials.count);
    CGFloat x = side + indentPx;
    for (NSInteger i = 0; i < keys.count; i++) {
        BOOL sp = [specials containsObject:@(i)];
        CGFloat kw = sp ? unit * 1.4 : unit;
        [self makeKey:keys[i] frame:CGRectMake(x, y, kw, rowH) special:sp tag:1000 + i];
        x += kw + gap;
    }
}

- (void)drawBottomRowY:(CGFloat)y rowH:(CGFloat)rowH handwriting:(BOOL)handwriting {
    CGFloat W = self.keysContainer.bounds.size.width;
    CGFloat gap = self.keyGap, side = self.keySide;
    // 9.3 个单位正好铺满整行，右侧不留空白，回车与右列功能键齐平贴右
    CGFloat unit = imeBottomMetrics(W, gap, side).unit;
    CGFloat x = side;
    // 左下角不再放「切换」误触键：短按打开常用短语面板，长按 0.55s 才呼出系统键盘切换列表
    self.nextKeyboardButton = [self makeKey:@"常用" frame:CGRectMake(x, y, unit, rowH) special:YES tag:2001];
    [self.nextKeyboardButton removeTarget:nil action:NULL forControlEvents:UIControlEventAllEvents];
    [self.nextKeyboardButton addTarget:self action:@selector(tapKey:) forControlEvents:UIControlEventTouchUpInside];
    UILongPressGestureRecognizer *switchLP = [[UILongPressGestureRecognizer alloc] initWithTarget:self
                                                                                           action:@selector(handleNextKeyboardLongPress:)];
    switchLP.minimumPressDuration = 0.55;
    [self.nextKeyboardButton addGestureRecognizer:switchLP];
    x += unit + gap;

    if (handwriting) {
        // 手写专用底行：识别 / 撤销(回退最后一笔) / 清除(整屏) / 删除(删最后一个字，长按连删) / 空格
        [self makeKey:@"识别" frame:CGRectMake(x, y, unit * 1.4, rowH) special:NO tag:2010];
        x += unit * 1.4 + gap;
        [self makeKey:@"撤销" frame:CGRectMake(x, y, unit * 1.3, rowH) special:YES tag:2014];
        x += unit * 1.3 + gap;
        [self makeKey:@"清除" frame:CGRectMake(x, y, unit * 1.3, rowH) special:YES tag:2011];
        x += unit * 1.3 + gap;
        [self makeKey:@"删除" frame:CGRectMake(x, y, unit * 1.3, rowH) special:YES tag:2012];
        x += unit * 1.3 + gap;
        [self makeKey:@"空格" frame:CGRectMake(x, y, MAX(unit * 2.0, W - side - x), rowH) special:NO tag:2004];
        return;
    }

    [self makeKey:@"123" frame:CGRectMake(x, y, unit * 1.05, rowH) special:YES tag:2002];
    x += unit * 1.05 + gap;
    [self makeKey:@"中/英" frame:CGRectMake(x, y, unit * 1.2, rowH) special:YES tag:2007];
    x += unit * 1.2 + gap;
    [self makeKey:@"空格" frame:CGRectMake(x, y, unit * 2.7, rowH) special:NO tag:2004];
    x += unit * 2.7 + gap;
    // 空格右边：中文出句号「。」，英文出小数点「.」；删除键保留在第三排
    NSString *periodTitle = (self.mode == IMEKeyboardModeEnglish26) ? @"." : @"。";
    [self makeKey:periodTitle frame:CGRectMake(x, y, unit * 1.4, rowH) special:YES tag:2006];
    x += unit * 1.4 + gap;
    [self makeKey:@"回车" frame:CGRectMake(x, y, unit * 1.95, rowH) special:YES tag:2005];
}

- (void)tapVoiceToggle {
    if (!self.hasFullAccess) {
        [self updateVoiceUI];
        return;
    }
    if (self.voiceRecording) [self stopVoice];
    else [self startVoice];
}

- (void)tapVoiceCommit {
    if (self.voiceText.length) {
        [self commitText:self.voiceText];
        self.voiceText = @"";
        [self updateVoiceUI];
    }
}

- (void)tapKey:(UIButton *)sender {
    NSString *t = sender.currentTitle ?: @"";
    NSInteger tag = sender.tag;

    static BOOL reportedFirstKey = NO;
    if (!reportedFirstKey) {
        reportedFirstKey = YES;
        [[IMEDiag shared] logEvent:@"kb_first_key" info:@{@"key": t}];
        [[IMEDiag shared] report:@"kb_first_key" role:@"keyboard" extra:nil synchronous:NO];
    }

    if (tag == 2001) {
        [self showPhrasePanel];
        return;
    }
    if (tag == 2007) {
        [self setMode:(self.mode == IMEKeyboardModeEnglish26 ? self.lastChineseMode : IMEKeyboardModeEnglish26)];
        return;
    }
    if (tag == 2002) {
        [self setMode:self.mode == IMEKeyboardModeNumeric9
                      ? (self.lastChineseMode ?: IMEKeyboardModeChinese9)
                      : IMEKeyboardModeNumeric9];
        return;
    }
    if ([t isEqualToString:@"清空"]) {
        [self clearAllInputText];
        return;
    }
    if (tag == 2010) {
        if (self.candidates.count) [self tapCandidateAtIndex:self.selectedCandidateIndex];
        return;
    }
    if (tag == 2014) {
        [self.handwritingView deleteLastStroke];
        [self handwritingChanged];
        return;
    }
    if (tag == 2011) {
        [self.handwritingView clearAll];
        [self handwritingChanged];
        return;
    }
    if (tag == 2012) {
        [self.handwritingView deleteLastChar];
        [self handwritingChanged];
        return;
    }
    if (tag == 2004) {
        if (self.abcSelectMode && self.candidates.count) {
            [self tapCandidateAtIndex:self.selectedCandidateIndex];
            return;
        }
        if ((self.composing.length > 0 || self.candidateSource == IMECandidateSourceHandwriting) && self.candidates.count) {
            [self tapCandidateAtIndex:self.selectedCandidateIndex];
        } else if (self.phraseEditMode) {
            [self appendPhraseEditText:@" "];
        } else {
            [self.textDocumentProxy insertText:@" "];
            self.composing = @"";
            self.abcSelectMode = NO;
            [self resetRecentSentence];
            [self reloadCandidates];
            [self reloadPredictions];
        }
        return;
    }
    if (tag == 2005) {
        if (self.mode == IMEKeyboardModeEnglish26 && self.candidates.count > 0) {
            [self commitCommand:self.candidates[MIN(self.selectedCandidateIndex, self.candidates.count - 1)]];
            return;
        }
        // 回车上屏全拼：打「信息」顶栏 xin xi，按回车直接把 xinxi 写进输入框（与主流输入法一致）
        if (self.composing.length > 0 &&
            (self.mode == IMEKeyboardModeChinese9 || self.mode == IMEKeyboardModeChinese26)) {
            NSString *disp = [self composingDisplayText] ?: @"";
            NSString *letters = [[disp componentsSeparatedByCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]]
                                 componentsJoinedByString:@""];
            if (letters.length == 0) letters = self.composing;
            if (self.phraseEditMode) [self appendPhraseEditText:letters];
            else [self.textDocumentProxy insertText:letters];
            [self clearComposing];
            self.abcSelectMode = NO;
            [self resetRecentSentence];
            [self reloadPredictions];
            return;
        }
        if ((self.composing.length > 0 || self.candidateSource == IMECandidateSourceHandwriting) && self.candidates.count) {
            [self tapCandidateAtIndex:self.selectedCandidateIndex];
        } else if (self.phraseEditMode) {
            [self finishPhraseEdit];
        } else {
            [self.textDocumentProxy insertText:@"\n"];
            self.composing = @"";
            self.abcSelectMode = NO;
            [self resetRecentSentence];
            [self reloadCandidates];
            [self reloadPredictions];
        }
        return;
    }
    if (tag == 2006) {
        NSString *p = [t isEqualToString:@"."] ? @"." : @"。";
        if (self.abcSelectMode) { self.abcSelectMode = NO; [self layoutTopBar]; [self rebuildKeys]; }
        if (self.composing.length > 0) {
            if (self.candidates.count) [self tapCandidateAtIndex:0];
            else [self clearComposing];
        }
        if (self.phraseEditMode) [self appendPhraseEditText:p];
        else [self.textDocumentProxy insertText:p];
        [self resetRecentSentence];
        [self reloadPredictions];
        return;
    }
    if ([t isEqualToString:@"删除"]) {
        if (self.abcSelectMode) { self.abcSelectMode = NO; [self layoutTopBar]; [self rebuildKeys]; return; }
        [self doBackspace]; return;
    }
    if ([t isEqualToString:@"大写"] || [t isEqualToString:@"小写"] || [t isEqualToString:@"选词"]) {
        if ([t isEqualToString:@"选词"]) {
            self.abcSelectMode = NO;
            [self layoutTopBar];
            [self rebuildKeys];
            return;
        }
        self.shiftOn = !self.shiftOn;
        [self rebuildKeys];
        return;
    }
    if ([t isEqualToString:@"九键"]) {
        // 数字面板 / 符号面板一键回九键拼音，不需要任何二次确认
        [self setMode:self.lastChineseMode ?: IMEKeyboardModeChinese9];
        return;
    }
    if ([t isEqualToString:@"符号"]) {
        [self setMode:IMEKeyboardModeSymbols];
        return;
    }
    if ([t isEqualToString:@"数字"]) {
        // 九键右侧「数字」：防误触，必须二次确认（第一次点亮并提示，2.2 秒内再点一次才进数字面板）
        if (self.numberConfirmed && self.numberPendingButton == sender) {
            [self cancelNumberConfirm];
            [self setMode:IMEKeyboardModeNumbers];
            return;
        }
        [self cancelNumberConfirm];
        self.numberConfirmed = YES;
        self.numberPendingButton = sender;
        self.numberPendingToken += 1;
        NSInteger token = self.numberPendingToken;
        IMESkin *sk = [IMESkin shared];
        sender.backgroundColor = [sk.accent colorWithAlphaComponent:0.30];
        [sender setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        sender.layer.borderWidth = 1.5;
        sender.layer.borderColor = [sk.accent CGColor];
        [self showModeToast:@"再点一次「数字」进数字面板"];
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.2 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            KeyboardViewController *ss = weakSelf;
            if (!ss || ss.numberPendingToken != token) return;
            [ss cancelNumberConfirm];
        });
        return;
    }
    if ([t isEqualToString:@"1 标点"]) {
        [self setMode:IMEKeyboardModeSymbols];
        return;
    }

    // 数字面板 / 符号面板 / 纯数字九键：按什么键立刻上什么字，一眼不等、不做候选截取
    if (self.mode == IMEKeyboardModeNumbers || self.mode == IMEKeyboardModeSymbols ||
        self.mode == IMEKeyboardModeNumeric9) {
        if (self.phraseEditMode) [self appendPhraseEditText:t];
        else [self.textDocumentProxy insertText:t];
        [self resetRecentSentence];
        [self reloadPredictions];
        return;
    }

    // A/B/C 选词模式：短按字母直接选对应候选
    if (self.abcSelectMode && t.length == 1) {
        unichar c = [t.lowercaseString characterAtIndex:0];
        if (c >= 'a' && c <= 'z') {
            [self tapCandidateAtIndex:(NSInteger)(c - 'a')];
            return;
        }
    }

    // 数字直选候选（九键的数字用于拼音输入，改由长按数字选词）
    if (self.candidates.count > 0 && self.mode != IMEKeyboardModeChinese9 &&
        self.mode != IMEKeyboardModeNumeric9 && self.mode != IMEKeyboardModeNumbers &&
        t.length == 1 && [t characterAtIndex:0] >= '1' && [t characterAtIndex:0] <= '9') {
        NSInteger idx = (NSInteger)([t characterAtIndex:0] - '1');
        if (idx < (NSInteger)self.candidates.count) {
            [self tapCandidateAtIndex:idx];
            return;
        }
    }

    if (self.mode == IMEKeyboardModeChinese9) {
        NSRange r = [t rangeOfString:@" "];
        if (r.location == 1) {
            [self typeT9Digit:[t substringToIndex:1]];
            return;
        }
    }

    if (t.length == 1 && (([t characterAtIndex:0] >= 'a' && [t characterAtIndex:0] <= 'z') ||
                          ([t characterAtIndex:0] >= 'A' && [t characterAtIndex:0] <= 'Z'))) {
        [self typeLetter:t.lowercaseString];
        return;
    }
    if (self.phraseEditMode) [self appendPhraseEditText:t];
    else [self.textDocumentProxy insertText:t];
    [self reloadPredictions];
}

- (void)typeT9Digit:(NSString *)digit {
    // 已经是字母串（长按选的 QQ 等）时再按数字键：从新数字开始走九键拼音，避免 qq7 这种混合串
    if (self.composing.length > 0) {
        unichar c0 = [self.composing characterAtIndex:0];
        if (!(c0 >= '0' && c0 <= '9')) self.composing = @"";
    }
    self.composing = [self.composing stringByAppendingString:digit];
    self.candidateSource = IMECandidateSourcePinyin;
    [self reloadCandidates];
    [self reloadPredictions];
}

- (void)typeLetter:(NSString *)ch {
    if (self.mode == IMEKeyboardModeEnglish26 || self.shiftOn) {
        NSString *out = self.shiftOn ? ch.uppercaseString : ch;
        if (self.phraseEditMode) [self appendPhraseEditText:out];
        else [self.textDocumentProxy insertText:out];
        if (self.shiftOn) { self.shiftOn = NO; [self rebuildKeys]; }
        if (self.mode == IMEKeyboardModeEnglish26) [self reloadCandidates];
        [self reloadPredictions];
        return;
    }
    self.composing = [self.composing stringByAppendingString:ch];
    self.candidateSource = IMECandidateSourcePinyin;
    [self reloadCandidates];
    [self reloadPredictions];
}

- (void)doBackspace {
    if (self.composing.length > 0) {
        self.composing = [self.composing substringToIndex:self.composing.length - 1];
        self.candidateSource = self.composing.length ? IMECandidateSourcePinyin : IMECandidateSourceNone;
        [self reloadCandidates];
        [self reloadPredictions];
    } else if (self.phraseEditMode && self.editingPhrases &&
               self.editingPhraseIndex >= 0 && self.editingPhraseIndex < (NSInteger)self.editingPhrases.count) {
        NSString *cur = self.editingPhrases[self.editingPhraseIndex];
        if (cur.length) {
            NSRange last = [cur rangeOfComposedCharacterSequenceAtIndex:cur.length - 1];
            self.editingPhrases[self.editingPhraseIndex] = [cur substringToIndex:last.location];
        }
        [self showPhraseEditor];
    } else {
        [self.textDocumentProxy deleteBackward];
        [self resetRecentSentence];
        if (self.mode == IMEKeyboardModeEnglish26) [self reloadCandidates];
        [self reloadPredictions];
    }
}

#pragma mark - 删除键：轻点单删 / 按住连续快删

- (void)stopDeleteRepeat {
    if (self.deleteRepeatTimer) {
        [self.deleteRepeatTimer invalidate];
        self.deleteRepeatTimer = nil;
    }
}

- (void)deleteTouchDown:(UIButton *)sender {
    [self stopDeleteRepeat];
    self.deleteDidRepeat = NO;
    self.deleteHoldingTag = sender.tag;
    self.deleteRepeatTimer = [NSTimer scheduledTimerWithTimeInterval:0.34
                                                              target:self
                                                            selector:@selector(deleteRepeatBegin:)
                                                            userInfo:nil
                                                             repeats:NO];
}

- (void)deleteRepeatBegin:(NSTimer *)timer {
    [self stopDeleteRepeat];
    self.deleteDidRepeat = YES;
    [self performDeleteOnceForTag:self.deleteHoldingTag];
    self.deleteRepeatTimer = [NSTimer scheduledTimerWithTimeInterval:0.075
                                                              target:self
                                                            selector:@selector(deleteRepeatTick:)
                                                            userInfo:nil
                                                             repeats:YES];
}

- (void)deleteRepeatTick:(NSTimer *)timer {
    [self performDeleteOnceForTag:self.deleteHoldingTag];
}

- (void)performDeleteOnceForTag:(NSInteger)tag {
    if (tag == 2012) {
        [self.handwritingView deleteLastChar];
        [self handwritingChanged];
        return;
    }
    if (self.abcSelectMode) {
        self.abcSelectMode = NO;
        [self layoutTopBar];
        [self rebuildKeys];
        return;
    }
    [self doBackspace];
}

- (void)deleteTouchUp:(UIButton *)sender {
    BOOL repeated = self.deleteDidRepeat;
    [self stopDeleteRepeat];
    self.deleteDidRepeat = NO;
    if (!repeated) [self performDeleteOnceForTag:sender.tag];
}

- (void)deleteTouchCancel:(UIButton *)sender {
    [self stopDeleteRepeat];
    self.deleteDidRepeat = NO;
}

- (void)clearComposing {
    self.composing = @"";
    self.candidateSource = IMECandidateSourceNone;
    [self resetRecentSentence];
    [self reloadCandidates];
    [self reloadPredictions];
}

- (void)clearAllInputText {
    // 一键清空：只清输入法面板里还没上屏的拼音，绝不删除宿主输入框已经打好的文字
    [self clearComposing];
    self.abcSelectMode = NO;
    if (self.phraseEditMode && self.editingPhrases &&
        self.editingPhraseIndex >= 0 && self.editingPhraseIndex < (NSInteger)self.editingPhrases.count) {
        self.editingPhrases[self.editingPhraseIndex] = @"";
        [self showPhraseEditor];
    }
    [self resetRecentSentence];
    [self reloadCandidates];
    [self reloadPredictions];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopDeleteRepeat];
    [self.voicePollTimer invalidate];
    self.voicePollTimer = nil;
    [self cancelVoice];
    [[IMEStore shared] flush];
}

- (void)dealloc {
    [self stopDeleteRepeat];
    [self cancelVoice];
    [[IMEStore shared] flush];
}

@end
