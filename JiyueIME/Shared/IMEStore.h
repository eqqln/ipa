#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface IMEWordMemory : NSObject
@property (nonatomic, copy) NSString *pinyin;   // 音节分隔，如 ni'hao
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

@interface IMEStore : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly) NSInteger sequence;
@property (nonatomic, assign) NSInteger skinIndex;
- (void)recordWord:(NSString *)word pinyin:(NSString *)pinyin;
- (void)recordPair:(NSString *)prev next:(NSString *)next;
- (NSArray<IMEWordMemory *> *)allWords;
- (NSArray<IMEPairMemory *> *)allPairs;
- (void)clearAll;
- (void)flush;
- (NSString *)storagePath;
- (BOOL)usesAppGroup;
- (NSDictionary *)exportDictionary;
- (BOOL)importDictionary:(NSDictionary *)dict;
@end

NS_ASSUME_NONNULL_END
