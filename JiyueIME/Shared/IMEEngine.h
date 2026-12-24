#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface IMEEngine : NSObject
+ (instancetype)shared;

/// 候选词：个人选过的词恒排在最前（按最近选择倒序），其后才是内置高频词
- (NSArray<NSString *> *)candidatesForInput:(NSString *)input;
/// 候选词（带上下文）：融合词组联想、整句联想与上下文接续
- (NSArray<NSString *> *)candidatesForInput:(NSString *)input context:(NSString * _Nullable)context;
/// 联想词：基于个人上下轮记忆 + 主流对话接续
- (NSArray<NSString *> *)predictionsForContext:(NSString *)context;
/// 用户选中某词时调用，写入个人首选记忆
- (void)learnSelection:(NSString *)word forInput:(NSString *)input;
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
