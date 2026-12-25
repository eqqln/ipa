#import "IMEStore.h"
#include <math.h>

static NSString * const kAppGroup = @"group.com.jiyue.ime2026";

@implementation IMEWordMemory
@end

@implementation IMEPairMemory
@end

@implementation IMESentenceMemory
@end

@interface IMEStore ()
@property (nonatomic, strong) NSMutableDictionary<NSString *, IMEWordMemory *> *words;
@property (nonatomic, strong) NSMutableDictionary<NSString *, IMEPairMemory *> *pairs;
@property (nonatomic, strong) NSMutableDictionary<NSString *, IMESentenceMemory *> *sentences;
@property (nonatomic, strong) NSMutableArray<NSString *> *customPhrases;
@property (nonatomic, assign) NSInteger sequence;
@property (nonatomic, strong) NSURL *storageURL;
@property (nonatomic, assign) BOOL usesAppGroup;
@property (nonatomic, strong) NSObject *lock;
@property (nonatomic, assign) BOOL saveScheduled;
@end

@implementation IMEStore

+ (instancetype)shared {
    static IMEStore *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[IMEStore alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _lock = [NSObject new];
        _words = [NSMutableDictionary dictionary];
        _pairs = [NSMutableDictionary dictionary];
        _sentences = [NSMutableDictionary dictionary];
        _customPhrases = [NSMutableArray array];
        _keyboardHeightOffset = 0;
        _handMode = 0;
        _syllableSelect = YES;
        _sequence = 0;
        [self resolveStorage];
        [self load];
    }
    return self;
}

- (NSArray<NSString *> *)candidateAppGroups {
    NSMutableArray *groups = [NSMutableArray arrayWithObject:kAppGroup];
    NSString *bid = [[NSBundle mainBundle] bundleIdentifier] ?: @"";
    NSString *host = [bid hasSuffix:@".keyboard"] ? [bid substringToIndex:bid.length - 9] : bid;
    if (host.length > 0) {
        [groups addObject:[NSString stringWithFormat:@"group.%@", host]];
        NSString *base = [[host componentsSeparatedByString:@"."] firstObject];
        if (base.length > 0) [groups addObject:[NSString stringWithFormat:@"group.%@.ime", base]];
    }
    [groups addObject:@"group.com.jiyue.ime"];
    return groups;
}

- (void)resolveStorage {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSURL *groupURL = nil;
    for (NSString *g in [self candidateAppGroups]) {
        groupURL = [fm containerURLForSecurityApplicationGroupIdentifier:g];
        if (groupURL) break;
    }
    NSURL *base = nil;
    if (groupURL) {
        base = [groupURL URLByAppendingPathComponent:@"Library/Application Support" isDirectory:YES];
        self.usesAppGroup = YES;
    }
    if (!base) {
        NSArray *caches = [fm URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask];
        base = caches.firstObject;
        self.usesAppGroup = NO;
    }
    if (!base) {
        base = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
        self.usesAppGroup = NO;
    }
    NSURL *dir = [base URLByAppendingPathComponent:@"JiyueIME" isDirectory:YES];
    if (!dir) {
        dir = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"JiyueIME"] isDirectory:YES];
    }
    [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSURL *file = [dir URLByAppendingPathComponent:@"memory.json"];
    if (!file) {
        file = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"JiyueIME/memory.json"]];
    }
    self.storageURL = file;
}

- (NSString *)storagePath {
    return self.storageURL.path ?: @"";
}

- (void)load {
    if (!self.storageURL) return;
    NSData *data = [NSData dataWithContentsOfURL:self.storageURL options:0 error:nil];
    if (!data || data.length == 0) return;
    NSDictionary *root = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![root isKindOfClass:[NSDictionary class]]) return;
    self.sequence = [root[@"seq"] respondsToSelector:@selector(integerValue)] ? [root[@"seq"] integerValue] : 0;
    NSInteger savedSkin = [root[@"skin"] respondsToSelector:@selector(integerValue)] ? [root[@"skin"] integerValue] : 0;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    if (savedSkin == 0 && [ud objectForKey:@"ime_skin_index"]) savedSkin = [ud integerForKey:@"ime_skin_index"];
    self.skinIndex = savedSkin;
    self.keyboardHeightOffset = [root[@"kbOffset"] respondsToSelector:@selector(doubleValue)] ? [root[@"kbOffset"] doubleValue] : 0.0;
    self.handMode = [root[@"hand"] respondsToSelector:@selector(integerValue)] ? [root[@"hand"] integerValue] : 0;
    self.syllableSelect = [root[@"syl"] respondsToSelector:@selector(boolValue)] ? [root[@"syl"] boolValue] : YES;
    NSArray *cp = root[@"customPhrases"];
    if ([cp isKindOfClass:[NSArray class]]) {
        for (id item in cp) {
            if (![item isKindOfClass:[NSString class]]) continue;
            NSString *s = [(NSString *)item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (s.length && ![self.customPhrases containsObject:s]) [self.customPhrases addObject:s];
        }
    }
    NSArray *ss = root[@"sentences"];
    if ([ss isKindOfClass:[NSArray class]]) {
        for (NSDictionary *d in ss) {
            if (![d isKindOfClass:[NSDictionary class]]) continue;
            NSString *t = d[@"t"];
            if (![t isKindOfClass:[NSString class]] || t.length == 0) continue;
            IMESentenceMemory *rec = [IMESentenceMemory new];
            rec.text = t;
            rec.pinyin = [d[@"p"] isKindOfClass:[NSString class]] ? d[@"p"] : @"";
            rec.t9 = [d[@"s9"] isKindOfClass:[NSString class]] ? d[@"s9"] : @"";
            rec.hits = [d[@"h"] respondsToSelector:@selector(integerValue)] ? [d[@"h"] integerValue] : 1;
            rec.seq = [d[@"s"] respondsToSelector:@selector(integerValue)] ? [d[@"s"] integerValue] : 0;
            self.sentences[t] = rec;
            if (rec.seq > self.sequence) self.sequence = rec.seq;
        }
    }
    NSArray *ws = root[@"words"];
    if ([ws isKindOfClass:[NSArray class]]) {
        for (NSDictionary *d in ws) {
            if (![d isKindOfClass:[NSDictionary class]]) continue;
            NSString *w = d[@"w"], *p = d[@"p"];
            if (![w isKindOfClass:[NSString class]] || w.length == 0) continue;
            IMEWordMemory *rec = [IMEWordMemory new];
            rec.word = w;
            rec.pinyin = [p isKindOfClass:[NSString class]] ? p : @"";
            id v9 = d[@"s9"];
            rec.t9 = [v9 isKindOfClass:[NSString class]] ? v9 : @"";
            rec.hits = [d[@"h"] respondsToSelector:@selector(integerValue)] ? [d[@"h"] integerValue] : 1;
            rec.seq = [d[@"s"] respondsToSelector:@selector(integerValue)] ? [d[@"s"] integerValue] : 0;
            self.words[w] = rec;
            if (rec.seq > self.sequence) self.sequence = rec.seq;
        }
    }
    NSArray *ps = root[@"pairs"];
    if ([ps isKindOfClass:[NSArray class]]) {
        for (NSDictionary *d in ps) {
            if (![d isKindOfClass:[NSDictionary class]]) continue;
            NSString *p = d[@"p"], *n = d[@"n"];
            if (![p isKindOfClass:[NSString class]] || ![n isKindOfClass:[NSString class]]) continue;
            IMEPairMemory *rec = [IMEPairMemory new];
            rec.prev = p; rec.next = n;
            rec.hits = [d[@"h"] respondsToSelector:@selector(integerValue)] ? [d[@"h"] integerValue] : 1;
            rec.seq = [d[@"s"] respondsToSelector:@selector(integerValue)] ? [d[@"s"] integerValue] : 0;
            self.pairs[[NSString stringWithFormat:@"%@\x01%@", p, n]] = rec;
            if (rec.seq > self.sequence) self.sequence = rec.seq;
        }
    }
}

- (void)saveSoon {
    @synchronized (self.lock) {
        if (self.saveScheduled) return;
        self.saveScheduled = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [self flush];
        });
    }
}

- (void)flush {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self flush]; });
        return;
    }
    @synchronized (self.lock) {
        self.saveScheduled = NO;
        NSMutableArray *ws = [NSMutableArray arrayWithCapacity:self.words.count];
        for (IMEWordMemory *r in self.words.allValues) {
            [ws addObject:@{@"w": r.word, @"p": r.pinyin ?: @"", @"s9": r.t9 ?: @"", @"h": @(r.hits), @"s": @(r.seq)}];
        }
        NSMutableArray *ps = [NSMutableArray arrayWithCapacity:self.pairs.count];
        for (IMEPairMemory *r in self.pairs.allValues) {
            [ps addObject:@{@"p": r.prev, @"n": r.next, @"h": @(r.hits), @"s": @(r.seq)}];
        }
        NSMutableArray *ss = [NSMutableArray arrayWithCapacity:self.sentences.count];
        for (IMESentenceMemory *r in self.sentences.allValues) {
            [ss addObject:@{@"t": r.text, @"p": r.pinyin ?: @"", @"s9": r.t9 ?: @"",
                            @"h": @(r.hits), @"s": @(r.seq)}];
        }
        NSDictionary *root = @{@"v": @6, @"seq": @(self.sequence), @"skin": @(self.skinIndex),
                               @"kbOffset": @(self.keyboardHeightOffset), @"hand": @(self.handMode),
                               @"syl": @(self.syllableSelect),
                               @"customPhrases": [self.customPhrases copy],
                               @"words": ws, @"pairs": ps, @"sentences": ss};
        [[NSUserDefaults standardUserDefaults] setInteger:self.skinIndex forKey:@"ime_skin_index"];
        if (!self.storageURL) return;
        NSError *err = nil;
        NSData *data = [NSJSONSerialization dataWithJSONObject:root options:0 error:&err];
        if (!data) return;
        [data writeToURL:self.storageURL options:NSDataWritingAtomic error:&err];
    }
}

- (void)recordWord:(NSString *)word pinyin:(NSString *)pinyin {
    [self recordWord:word pinyin:pinyin t9:nil];
}

- (void)recordWord:(NSString *)word pinyin:(NSString *)pinyin t9:(NSString *)t9 {
    if (word.length == 0) return;
    @synchronized (self.lock) {
        self.sequence += 1;
        IMEWordMemory *rec = self.words[word];
        if (!rec) {
            rec = [IMEWordMemory new];
            rec.word = word;
            rec.hits = 0;
            self.words[word] = rec;
        }
        if (pinyin.length) rec.pinyin = pinyin;
        if (t9.length) rec.t9 = t9;
        if (!rec.pinyin) rec.pinyin = @"";
        if (!rec.t9) rec.t9 = @"";
        rec.hits += 1;
        rec.seq = self.sequence;
        [self saveSoon];
    }
}

- (void)recordPair:(NSString *)prev next:(NSString *)next {
    if (prev.length == 0 || next.length == 0) return;
    @synchronized (self.lock) {
        NSString *key = [NSString stringWithFormat:@"%@\x01%@", prev, next];
        self.sequence += 1;
        IMEPairMemory *rec = self.pairs[key];
        if (!rec) {
            rec = [IMEPairMemory new];
            rec.prev = prev; rec.next = next; rec.hits = 0;
            self.pairs[key] = rec;
        }
        rec.hits += 1;
        rec.seq = self.sequence;
        [self saveSoon];
    }
}

- (void)setSkinIndex:(NSInteger)skinIndex {
    NSInteger clamped = MAX(0, MIN(4, skinIndex));
    @synchronized (self.lock) {
        if (_skinIndex == clamped) return;
        _skinIndex = clamped;
        [[NSUserDefaults standardUserDefaults] setInteger:clamped forKey:@"ime_skin_index"];
        [self saveSoon];
    }
}

- (void)setKeyboardHeightOffset:(CGFloat)keyboardHeightOffset {
    CGFloat clamped = MAX(-70.0, MIN(160.0, keyboardHeightOffset));
    @synchronized (self.lock) {
        if (fabs(_keyboardHeightOffset - clamped) < 0.5) return;
        _keyboardHeightOffset = clamped;
        [self saveSoon];
    }
}

- (void)setHandMode:(NSInteger)handMode {
    NSInteger clamped = MAX(0, MIN(2, handMode));
    @synchronized (self.lock) {
        if (_handMode == clamped) return;
        _handMode = clamped;
        [self saveSoon];
    }
}

- (void)recordSentence:(NSString *)text pinyin:(NSString *)pinyin t9:(NSString *)t9 {
    if (text.length < 2) return;
    @synchronized (self.lock) {
        self.sequence += 1;
        IMESentenceMemory *rec = self.sentences[text];
        if (!rec) {
            rec = [IMESentenceMemory new];
            rec.text = text;
            rec.hits = 0;
            self.sentences[text] = rec;
        }
        rec.pinyin = pinyin ?: rec.pinyin ?: @"";
        rec.t9 = t9 ?: rec.t9 ?: @"";
        rec.hits += 1;
        rec.seq = self.sequence;
        [self saveSoon];
    }
}

- (NSArray<IMESentenceMemory *> *)allSentences {
    @synchronized (self.lock) {
        return [self.sentences.allValues sortedArrayUsingComparator:^NSComparisonResult(IMESentenceMemory *a, IMESentenceMemory *b) {
            if (b.seq != a.seq) return b.seq > a.seq ? NSOrderedAscending : NSOrderedDescending;
            return [a.text compare:b.text];
        }];
    }
}

- (NSArray<NSString *> *)allCustomPhrases {
    @synchronized (self.lock) {
        return [self.customPhrases copy];
    }
}

- (void)setCustomPhrases:(NSArray<NSString *> *)phrases {
    @synchronized (self.lock) {
        [self.customPhrases removeAllObjects];
        NSMutableSet<NSString *> *seen = [NSMutableSet set];
        for (id item in phrases) {
            if (![item isKindOfClass:[NSString class]]) continue;
            NSString *s = [(NSString *)item stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (s.length && ![seen containsObject:s]) {
                [seen addObject:s];
                [self.customPhrases addObject:s];
            }
        }
        [self flush];
    }
}

- (NSArray<IMEWordMemory *> *)allWords {
    @synchronized (self.lock) {
        return [self.words.allValues sortedArrayUsingComparator:^NSComparisonResult(IMEWordMemory *a, IMEWordMemory *b) {
            if (b.seq != a.seq) return b.seq > a.seq ? NSOrderedAscending : NSOrderedDescending;
            return [a.word compare:b.word];
        }];
    }
}

- (NSArray<IMEPairMemory *> *)allPairs {
    @synchronized (self.lock) {
        return [self.pairs.allValues sortedArrayUsingComparator:^NSComparisonResult(IMEPairMemory *a, IMEPairMemory *b) {
            if (b.seq != a.seq) return b.seq > a.seq ? NSOrderedAscending : NSOrderedDescending;
            return [a.prev compare:b.prev];
        }];
    }
}

- (void)clearAll {
    @synchronized (self.lock) {
        [self.words removeAllObjects];
        [self.pairs removeAllObjects];
        [self.sentences removeAllObjects];
        self.sequence = 0;
        [self flush];
    }
}

- (NSDictionary *)exportDictionary {
    @synchronized (self.lock) {
        NSMutableArray *ws = [NSMutableArray array];
        for (IMEWordMemory *r in self.words.allValues) {
            [ws addObject:@{@"w": r.word, @"p": r.pinyin ?: @"", @"h": @(r.hits), @"s": @(r.seq)}];
        }
        NSMutableArray *ps = [NSMutableArray array];
        for (IMEPairMemory *r in self.pairs.allValues) {
            [ps addObject:@{@"p": r.prev, @"n": r.next, @"h": @(r.hits), @"s": @(r.seq)}];
        }
        NSMutableArray *ss = [NSMutableArray array];
        for (IMESentenceMemory *r in self.sentences.allValues) {
            [ss addObject:@{@"t": r.text, @"p": r.pinyin ?: @"", @"s9": r.t9 ?: @"",
                            @"h": @(r.hits), @"s": @(r.seq)}];
        }
        return @{@"v": @6, @"seq": @(self.sequence), @"kbOffset": @(self.keyboardHeightOffset),
                 @"hand": @(self.handMode), @"syl": @(self.syllableSelect),
                 @"customPhrases": [self.customPhrases copy],
                 @"words": ws, @"pairs": ps, @"sentences": ss};
    }
}

- (BOOL)importDictionary:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return NO;
    @synchronized (self.lock) {
        NSInteger seq = [dict[@"seq"] respondsToSelector:@selector(integerValue)] ? [dict[@"seq"] integerValue] : 0;
        if ([dict[@"kbOffset"] respondsToSelector:@selector(doubleValue)]) {
            self.keyboardHeightOffset = [dict[@"kbOffset"] doubleValue];
        }
        if ([dict[@"hand"] respondsToSelector:@selector(integerValue)]) {
            self.handMode = [dict[@"hand"] integerValue];
        }
        if ([dict[@"syl"] respondsToSelector:@selector(boolValue)]) {
            self.syllableSelect = [dict[@"syl"] boolValue];
        }
        NSArray *cp = dict[@"customPhrases"];
        if ([cp isKindOfClass:[NSArray class]]) {
            [self setCustomPhrases:cp];
        }
        NSArray *ss = dict[@"sentences"];
        if ([ss isKindOfClass:[NSArray class]]) {
            for (NSDictionary *d in ss) {
                NSString *t = d[@"t"];
                if (![t isKindOfClass:[NSString class]] || t.length == 0) continue;
                IMESentenceMemory *r = self.sentences[t] ?: [IMESentenceMemory new];
                r.text = t;
                r.pinyin = [d[@"p"] isKindOfClass:[NSString class]] ? d[@"p"] : @"";
                r.t9 = [d[@"s9"] isKindOfClass:[NSString class]] ? d[@"s9"] : @"";
                r.hits = [d[@"h"] respondsToSelector:@selector(integerValue)] ? [d[@"h"] integerValue] : 1;
                r.seq = [d[@"s"] respondsToSelector:@selector(integerValue)] ? [d[@"s"] integerValue] : seq;
                self.sentences[t] = r;
            }
        }
        NSArray *ws = dict[@"words"];
        if ([ws isKindOfClass:[NSArray class]]) {
            for (NSDictionary *d in ws) {
                NSString *w = d[@"w"];
                if (![w isKindOfClass:[NSString class]] || w.length == 0) continue;
                IMEWordMemory *r = self.words[w] ?: [IMEWordMemory new];
                r.word = w;
                r.pinyin = [d[@"p"] isKindOfClass:[NSString class]] ? d[@"p"] : @"";
                r.hits = [d[@"h"] respondsToSelector:@selector(integerValue)] ? [d[@"h"] integerValue] : 1;
                r.seq = [d[@"s"] respondsToSelector:@selector(integerValue)] ? [d[@"s"] integerValue] : seq;
                self.words[w] = r;
            }
        }
        NSArray *ps = dict[@"pairs"];
        if ([ps isKindOfClass:[NSArray class]]) {
            for (NSDictionary *d in ps) {
                NSString *p = d[@"p"], *n = d[@"n"];
                if (![p isKindOfClass:[NSString class]] || ![n isKindOfClass:[NSString class]]) continue;
                NSString *key = [NSString stringWithFormat:@"%@\x01%@", p, n];
                IMEPairMemory *r = self.pairs[key] ?: [IMEPairMemory new];
                r.prev = p; r.next = n;
                r.hits = [d[@"h"] respondsToSelector:@selector(integerValue)] ? [d[@"h"] integerValue] : 1;
                r.seq = [d[@"s"] respondsToSelector:@selector(integerValue)] ? [d[@"s"] integerValue] : seq;
                self.pairs[key] = r;
            }
        }
        if (seq > self.sequence) self.sequence = seq;
        [self flush];
    }
    return YES;
}

@end
