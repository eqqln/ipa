#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface IMEWordMemory : NSObject
@property (nonatomic, copy) NSString *pinyin;   // 用户选词时的真实按键（26 键=字母串，九键=数字串）
@property (nonatomic, copy) NSString *t9;       // 九键按键串（同样来自真实按键，多音字也不会记错）
@property (nonatomic, copy) NSString *word;
@property (nonatomic, assign) NSInteger hits;
@property (nonatomic, assign) NSInteger seq;
@end

@interface IMEPairMemory : NSObject
@property (nonatomic, copy) NSString *prev;
@property (nonatomic, copy) NSString *next;
@property (nonatomic, assign) NSInteger hits;
@property (nonatomic, assign) NSInteger seq;
@end

@interface IMESentenceMemory : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *pinyin;
@property (nonatomic, copy) NSString *t9;
@property (nonatomic, assign) NSInteger hits;
@property (nonatomic, assign) NSInteger seq;
@end

@interface IMEStore : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSInteger sequence;
@property (nonatomic, assign) NSInteger skinIndex;
@property (nonatomic, assign) CGFloat keyboardHeightOffset;
@property (nonatomic, assign) NSInteger handMode; // 0=全宽 1=左手 2=右手
@property (nonatomic, assign) BOOL syllableSelect; // 逐音选字：按音节逐个挑同音字
- (void)recordWord:(NSString *)word pinyin:(NSString *)pinyin;
- (void)recordWord:(NSString *)word pinyin:(NSString *)pinyin t9:(NSString *)t9;
- (void)recordPair:(NSString *)prev next:(NSString *)next;
- (void)recordSentence:(NSString *)text pinyin:(NSString *)pinyin t9:(NSString *)t9;
- (NSArray<IMEWordMemory *> *)allWords;
- (NSArray<IMEPairMemory *> *)allPairs;
- (NSArray<IMESentenceMemory *> *)allSentences;
/// 用户自定义常用语句（左下角「常用」面板可新增/修改/删除/保存）
- (NSArray<NSString *> *)allCustomPhrases;
- (void)setCustomPhrases:(NSArray<NSString *> *)phrases;
- (void)clearAll;
- (void)flush;
- (NSString *)storagePath;
- (BOOL)usesAppGroup;
- (NSDictionary *)exportDictionary;
- (BOOL)importDictionary:(NSDictionary *)dict;
@end

NS_ASSUME_NONNULL_END
