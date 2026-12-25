#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface IMEEngine : NSObject
+ (instancetype)shared;

/// 候选词：个人选过的词恒排在最前（按最近选择倒序），其后才是内置高频词
- (NSArray<NSString *> *)candidatesForInput:(NSString *)input;
/// 候选词（带上下文）：只含词组与单字，整句单独走 sentenceCandidatesForInput
- (NSArray<NSString *> *)candidatesForInput:(NSString *)input context:(NSString * _Nullable)context;
/// 整句预选栏：连续语句、长词组与整句记忆，单独横排显示
- (NSArray<NSString *> *)sentenceCandidatesForInput:(NSString *)input
                                            context:(NSString * _Nullable)context
                                              limit:(NSInteger)limit;
/// 联想词：基于个人上下轮记忆 + 主流对话接续
- (NSArray<NSString *> *)predictionsForContext:(NSString *)context;
/// 程序员 / 管理员命令联想：输入 admin 自动给 root / configure 等，回车直接补全上屏
- (NSArray<NSString *> *)commandSuggestionsForInput:(NSString *)prefix limit:(NSInteger)limit;
/// 用户选中某词时调用，写入个人首选记忆
- (void)learnSelection:(NSString *)word forInput:(NSString *)input;
/// 按「用户真实按下的键」记选词：key 是九键数字串或 26 键字母串，多音字/自造词都不会记错
- (void)learnSelection:(NSString *)word forKey:(NSString *)key t9Mode:(BOOL)t9Mode;
- (void)learnSentence:(NSString *)text forKey:(NSString *)key t9Mode:(BOOL)t9Mode;
- (NSString *)pinyinFromKey:(NSString *)key t9Mode:(BOOL)t9Mode;
/// 用户选中联想词时调用
- (void)learnPrediction:(NSString *)next after:(NSString *)prev;
/// 记住用户打过的整句，下次同样拼音直接置顶
- (void)learnSentence:(NSString *)text pinyin:(NSString *)pinyin t9:(NSString *)t9;
/// 把中文串转为拼音与 T9 数字串（用于整句记忆）
- (void)sentencePinyinForChinese:(NSString *)text
                          pinyin:(NSString * _Nullable * _Nullable)pinyin
                              t9:(NSString * _Nullable * _Nullable)t9;
/// 查询某个词的标准拼音（音节分隔）
- (NSString *)pinyinForWord:(NSString *)word;
/// 把连续拼音或九键数字按音节切分（如 ni'hao / 64 426）
- (NSArray<NSString *> *)syllablesForInput:(NSString *)input;
/// 逐音选字：给出首个音节的全部同音候选，按词频排序
- (NSArray<NSString *> *)syllableCandidatesForInput:(NSString *)input limit:(NSInteger)limit;
/// 拼音自选（整串多音读法）：完整覆盖当前按键的所有标准拼音组合，整音节优先、拆音节垫后
/// 九键 9264 → yang / wang / zang / ya ni / wa ni …；九键 326 → fa / da …
- (NSArray<NSString *> *)pinyinReadingsForInput:(NSString *)input limit:(NSInteger)limit;
/// 拼音自选：当前输入串所有可能的音节读法（九键 326 → fa / da …），供顶栏点选
- (NSArray<NSString *> *)pinyinOptionsForInput:(NSString *)input limit:(NSInteger)limit;
/// 单个拼音对应的输入键串（九键 yang → 9264，26 键 yang → yang）
- (NSString *)keyForPinyin:(NSString *)pinyin t9Mode:(BOOL)t9Mode;
/// 指定拼音的全部同音单字，按词频排序（fa → 法 / 发 / 罚 …）
- (NSArray<NSString *> *)charactersForPinyin:(NSString *)pinyin limit:(NSInteger)limit;
/// 判断候选字是否只对应输入的首音节（用于逐音上屏后保留剩余拼音）
- (BOOL)word:(NSString *)word matchesFirstSyllableOfInput:(NSString *)input;
/// 取某音节键位对应的拼音字母（九键数字串回显用）
- (NSString *)pinyinForSyllableKey:(NSString *)key t9Mode:(BOOL)t9Mode;
/// 顶栏拼写区拼音回显：按真实音节自动组词（64426 → ni hao / nihao → ni hao），优先跟随候选词拼音
- (NSString *)pinyinDisplayForInput:(NSString *)input
                                 t9:(BOOL)t9Mode
                     preferredPinyin:(NSString * _Nullable)preferred;
- (NSString *)pinyinJoinedForInput:(NSString *)input
                       t9:(BOOL)t9Mode
           preferredPinyin:(NSString *)preferred;
- (BOOL)inputCanStillBePinyin:(NSString *)raw t9Mode:(BOOL)t9Mode;
- (NSRange)keyRangeForWord:(NSString *)word input:(NSString *)input;
/// 前缀词组：整句没有完整命中时，给出可先上屏的多字词组及对应键串（余下按键继续拼后半句）
- (NSArray<NSDictionary *> *)leadingPhraseCandidatesForInput:(NSString *)input limit:(NSInteger)limit;
/// 判断候选词是否只是当前输入的前缀词组，返回其占用的输入键串；完整命中返回 nil
- (NSString * _Nullable)prefixKeyForWord:(NSString *)word input:(NSString *)input;
/// 任意位置子串候选：长输入中间的词组与高频单字也能出现（64426968929462 → 你好 / 有 / 袜子 / 吗）
- (NSArray<NSDictionary *> *)substringCandidatesForInput:(NSString *)input
                                                   t9Mode:(BOOL)t9Mode
                                                    limit:(NSInteger)limit;
/// 常用高频短语 + 个人整句记忆（左下角「常用」面板用）
- (NSArray<NSString *> *)frequentPhrasesWithLimit:(NSInteger)limit;
/// 取上下文末尾连续中文
- (NSString *)chineseContextFrom:(NSString * _Nullable)text maxLength:(NSUInteger)maxLength;
/// 手写识别用高频单字集（按真实词频排序）
- (NSArray<NSString *> *)handwritingCharSet;
- (NSDictionary *)stats;
- (NSArray<NSDictionary *> *)personalWordsSorted;
- (void)clearMemory;
- (void)flush;
@end

NS_ASSUME_NONNULL_END
