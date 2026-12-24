#import "IMEEngine.h"
#import "IMECommandData.h"
#import "IMEStore.h"
#import "IMELexiconData.h"
#import "IMEPhraseData.h"
#import "IMEBigramData.h"
#include <string.h>
#include <math.h>

typedef struct {
    const char *full;
    const char *initials;
    const char *t9;
    const char *word;
    const char *firstFull;
    const char *firstT9;
    int freq;
    int syllables;
} IMEBuiltinItem;

typedef struct {
    const char *prev;
    const char *next;
    int weight;
} IMEBigramItem;

/* 顶栏拼音回显专用：402 个标准普通话音节（不含 hanguo / jinguan 等词库误入项）。
   只用于拼写区自动组词，候选词排序完全沿用原有逻辑。 */
static const char *kIMEDisplaySyllables[] = {
    "a", "ai", "an", "ang", "ao", "ba", "bai", "ban",
    "bang", "bao", "bei", "ben", "beng", "bi", "bian", "biao",
    "bie", "bin", "bing", "bo", "bu", "ca", "cai", "can",
    "cang", "cao", "ce", "cen", "ceng", "cha", "chai", "chan",
    "chang", "chao", "che", "chen", "cheng", "chi", "chong", "chou",
    "chu", "chuai", "chuan", "chuang", "chui", "chun", "chuo", "ci",
    "cong", "cou", "cu", "cuan", "cui", "cun", "cuo", "da",
    "dai", "dan", "dang", "dao", "de", "dei", "deng", "di",
    "dian", "diao", "die", "ding", "diu", "dong", "dou", "du",
    "duan", "dui", "dun", "duo", "e", "en", "er", "fa",
    "fan", "fang", "fei", "fen", "feng", "fo", "fou", "fu",
    "ga", "gai", "gan", "gang", "gao", "ge", "gei", "gen",
    "geng", "gong", "gou", "gu", "gua", "guai", "guan", "guang",
    "gui", "gun", "guo", "ha", "hai", "han", "hang", "hao",
    "he", "hei", "hen", "heng", "hong", "hou", "hu", "hua",
    "huai", "huan", "huang", "hui", "hun", "huo", "ji", "jia",
    "jian", "jiang", "jiao", "jie", "jin", "jing", "jiong", "jiu",
    "ju", "juan", "jue", "jun", "ka", "kai", "kan", "kang",
    "kao", "ke", "kei", "ken", "keng", "kong", "kou", "ku",
    "kua", "kuai", "kuan", "kuang", "kui", "kun", "kuo", "la",
    "lai", "lan", "lang", "lao", "le", "lei", "leng", "li",
    "lia", "lian", "liang", "liao", "lie", "lin", "ling", "liu",
    "lo", "long", "lou", "lu", "luan", "lun", "luo", "lv",
    "lve", "ma", "mai", "man", "mang", "mao", "me", "mei",
    "men", "meng", "mi", "mian", "miao", "mie", "min", "ming",
    "mo", "mou", "mu", "na", "nai", "nan", "nang", "nao",
    "ne", "nei", "nen", "neng", "ni", "nian", "niang", "niao",
    "nie", "nin", "ning", "niu", "nong", "nu", "nuan", "nuo",
    "nv", "o", "ou", "pa", "pai", "pan", "pang", "pao",
    "pei", "pen", "peng", "pi", "pian", "piao", "pie", "pin",
    "ping", "po", "pou", "pu", "qi", "qia", "qian", "qiang",
    "qiao", "qie", "qin", "qing", "qiong", "qiu", "qu", "quan",
    "que", "qun", "ran", "rang", "rao", "re", "ren", "reng",
    "ri", "rong", "rou", "ru", "ruan", "rui", "run", "ruo",
    "sa", "sai", "san", "sang", "sao", "se", "sen", "seng",
    "sha", "shai", "shan", "shang", "shao", "she", "shei", "shen",
    "sheng", "shi", "shou", "shu", "shua", "shuai", "shuan", "shuang",
    "shui", "shun", "shuo", "si", "song", "sou", "su", "suan",
    "sui", "sun", "suo", "ta", "tai", "tan", "tang", "tao",
    "te", "tei", "teng", "ti", "tian", "tiao", "tie", "ting",
    "tong", "tou", "tu", "tuan", "tui", "tun", "tuo", "wa",
    "wai", "wan", "wang", "wei", "wen", "weng", "wo", "wu",
    "xi", "xia", "xian", "xiang", "xiao", "xie", "xin", "xing",
    "xiong", "xiu", "xu", "xuan", "xue", "xun", "ya", "yan",
    "yang", "yao", "ye", "yi", "yin", "ying", "yo", "yong",
    "you", "yu", "yuan", "yue", "yun", "za", "zai", "zan",
    "zang", "zao", "ze", "zei", "zen", "zeng", "zha", "zhai",
    "zhan", "zhang", "zhao", "zhe", "zhei", "zhen", "zheng", "zhi",
    "zhong", "zhou", "zhu", "zhua", "zhuai", "zhuan", "zhuang", "zhui",
    "zhun", "zhuo", "zi", "zong", "zou", "zu", "zuan", "zui",
    "zun", "zuo",
};
static const int kIMEDisplaySyllableCount = sizeof(kIMEDisplaySyllables) / sizeof(kIMEDisplaySyllables[0]);

@interface IMEEngine ()
@property (nonatomic, assign) IMEBuiltinItem *builtin;
@property (nonatomic, assign) int builtinCount;
@property (nonatomic, assign) IMEBigramItem *bigrams;
@property (nonatomic, assign) int bigramCount;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *wordPinyin;
@property (nonatomic, strong) NSMutableSet<NSString *> *syllableKeysFull;
@property (nonatomic, strong) NSMutableSet<NSString *> *syllableKeysT9;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *syllableWeightFull;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *syllableWeightT9;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *syllableCharsFull;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSMutableArray<NSDictionary *> *> *syllableCharsT9;
@property (nonatomic, strong) NSSet<NSString *> *displayFullKeys;
@property (nonatomic, strong) NSDictionary<NSString *, NSString *> *displayT9Syllable;
@property (nonatomic, strong) NSDictionary<NSString *, NSNumber *> *displayT9Weight;
@property (nonatomic, strong) NSArray<NSString *> *handwritingChars;
@end

static NSString *imeNormalizeInput(NSString *raw) {
    if (raw.length == 0) return @"";
    const char *src = raw.lowercaseString.UTF8String;
    char *buf = (char *)malloc(strlen(src) + 1);
    int j = 0;
    for (int i = 0; (src[i] != '\0'); i++) {
        char c = src[i];
        if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')) buf[j++] = c;
    }
    buf[j] = '\0';
    NSString *out = [NSString stringWithUTF8String:buf];
    free(buf);
    return out ?: @"";
}

static char imeT9Char(char c) {
    if (c >= 'a' && c <= 'c') return '2';
    if (c >= 'd' && c <= 'f') return '3';
    if (c >= 'g' && c <= 'i') return '4';
    if (c >= 'j' && c <= 'l') return '5';
    if (c >= 'm' && c <= 'o') return '6';
    if (c >= 'p' && c <= 's') return '7';
    if (c >= 't' && c <= 'v') return '8';
    if (c >= 'w' && c <= 'z') return '9';
    return c;
}

static NSString *imeT9OfPinyin(NSString *py) {
    const char *s = [py stringByReplacingOccurrencesOfString:@"'" withString:@""].UTF8String;
    char *buf = (char *)malloc(strlen(s) + 1);
    for (size_t i = 0; s[i]; i++) buf[i] = imeT9Char(s[i]);
    buf[strlen(s)] = '\0';
    NSString *out = [NSString stringWithUTF8String:buf];
    free(buf);
    return out ?: @"";
}

static int imeMatchLevel(const char *candidate, const char *initials, const char *input) {
    size_t inLen = strlen(input);
    if (inLen == 0) return 0;
    if (strcmp(candidate, input) == 0) return 3;
    if (strncmp(candidate, input, inLen) == 0) return 2;
    if (strncmp(initials, input, inLen) == 0) return 1;
    return 0;
}

static inline int imeUTF8CharCount(const char *s) {
    int len = 0;
    for (const char *p = s; *p; p++) if (((unsigned char)*p & 0xC0) != 0x80) len++;
    return len;
}

static int imeMatchT9Level(const char *t9, const char *input) {
    size_t inLen = strlen(input);
    if (inLen == 0) return 0;
    if (strcmp(t9, input) == 0) return 3;
    if (strncmp(t9, input, inLen) == 0) return 2;
    return 0;
}

/* 音节切分 DP：第一目标「音节数最少」，第二目标「同音节数内真实单字词频最高」。
   每段固定重罚 10000 远大于词频项（log 累加 < 20），确保完整音节永远压过拆拼：
   九键 9264 → 9264(yang)，不会被切成 92(ya/wa) + 64(ni)。
   返回的是输入键串分段（九键为数字串，26 键为拼音字母），供词库索引与顶栏回显共用。 */
static NSArray<NSString *> *imeSyllableDP(NSString *raw,
                                          BOOL t9Mode,
                                          NSSet<NSString *> *fullKeys,
                                          NSDictionary<NSString *, NSString *> *t9Syllable,
                                          NSDictionary<NSString *, NSNumber *> *weights) {
    NSUInteger len = raw.length;
    if (len == 0) return @[];
    NSMutableArray<NSNumber *> *best = [NSMutableArray arrayWithCapacity:len + 1];
    NSMutableArray<NSArray<NSString *> *> *parts = [NSMutableArray arrayWithCapacity:len + 1];
    for (NSUInteger i = 0; i <= len; i++) {
        [best addObject:@(-1e18)];
        [parts addObject:@[]];
    }
    best[0] = @0.0;
    for (NSUInteger pos = 0; pos < len; pos++) {
        double base = [best[pos] doubleValue];
        if (base < -1e17) continue;
        for (NSUInteger L = 1; L <= 6 && pos + L <= len; L++) {
            if (t9Mode && L < 2) continue; // 九键单个数字不是完整音节
            NSString *seg = [raw substringWithRange:NSMakeRange(pos, L)];
            NSString *canonical = nil;
            if (t9Mode) canonical = t9Syllable[seg];
            else if ([fullKeys containsObject:seg]) canonical = seg;
            if (canonical.length == 0) continue;
            double w = [weights[canonical] doubleValue];
            if (w <= 0) w = 1000.0;
            double score = base - 10000.0 + log(w + 1.0) + (double)L * 0.05
                         - (!t9Mode && L == 1 ? 1.0 : 0.0);
            if (score > [best[pos + L] doubleValue]) {
                best[pos + L] = @(score);
                NSMutableArray *np = [parts[pos] mutableCopy];
                [np addObject:seg];
                parts[pos + L] = np;
            }
        }
    }
    return parts[len];
}

@implementation IMEEngine

+ (instancetype)shared {
    static IMEEngine *inst = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        inst = [[IMEEngine alloc] init];
    });
    return inst;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        [self buildIndex];
    }
    return self;
}

- (void)buildIndex {
    int n = kIMELexiconCount;
    int pCount = kIMEPhraseCount;
    _builtin = (IMEBuiltinItem *)calloc((size_t)(n + pCount), sizeof(IMEBuiltinItem));
    _builtinCount = n + pCount;
    _wordPinyin = [NSMutableDictionary dictionaryWithCapacity:(NSUInteger)_builtinCount];
    _syllableKeysFull = [NSMutableSet setWithCapacity:512];
    _syllableKeysT9 = [NSMutableSet setWithCapacity:512];
    _syllableWeightFull = [NSMutableDictionary dictionaryWithCapacity:512];
    _syllableWeightT9 = [NSMutableDictionary dictionaryWithCapacity:512];
    _syllableCharsFull = [NSMutableDictionary dictionaryWithCapacity:512];
    _syllableCharsT9 = [NSMutableDictionary dictionaryWithCapacity:512];

    for (int i = 0; i < _builtinCount; i++) {
        const char *py = (i < n) ? kIMELexicon[i].pinyin : kIMEPhrases[i - n].pinyin;
        const char *word = (i < n) ? kIMELexicon[i].word : kIMEPhrases[i - n].word;
        const char *p = py;
        size_t fullLen = strlen(py);
        char *full = (char *)malloc(fullLen + 1);
        char *initials = (char *)malloc(fullLen + 1);
        char *t9 = (char *)malloc(fullLen + 1);
        char *firstFull = (char *)malloc(fullLen + 1);
        char *firstT9 = (char *)malloc(fullLen + 1);
        int fi = 0, ii = 0, syl = 0;
        int ffi = 0, fti = 0;
        int freq = (i < n) ? kIMELexicon[i].freq : kIMEPhrases[i - n].freq;
        while (*p) {
            const char *q = strchr(p, '\'');
            size_t segLen = q ? (size_t)(q - p) : strlen(p);
            if (segLen > 0) {
                memcpy(full + fi, p, segLen);
                for (size_t k = 0; k < segLen; k++) t9[fi + (int)k] = imeT9Char(p[k]);
                fi += (int)segLen;
                initials[ii++] = p[0];
                syl++;
                if (syl == 1) {
                    memcpy(firstFull + ffi, p, segLen);
                    ffi += (int)segLen;
                    for (size_t k = 0; k < segLen; k++) firstT9[fti + (int)k] = imeT9Char(p[k]);
                    fti += (int)segLen;
                }
            }
            if (!q) break;
            p = q + 1;
        }
        full[fi] = '\0';
        initials[ii] = '\0';
        t9[fi] = '\0';
        firstFull[ffi] = '\0';
        firstT9[fti] = '\0';
        _builtin[i].full = full;
        _builtin[i].initials = initials;
        _builtin[i].t9 = t9;
        _builtin[i].word = word;
        _builtin[i].firstFull = firstFull;
        _builtin[i].firstT9 = firstT9;
        _builtin[i].freq = freq;
        _builtin[i].syllables = syl;
        if (ffi > 0 && fti > 0) {
            NSString *fk = [NSString stringWithUTF8String:firstFull];
            NSString *tk = [NSString stringWithUTF8String:firstT9];
            [_syllableKeysFull addObject:fk];
            [_syllableKeysT9 addObject:tk];
            if (syl == 1 && word[0] != '\0') {
                NSString *ch = [NSString stringWithUTF8String:word];
                if (ch.length == 1) {
                    // 音节权重只累加真实单字词频，剔除 900000 级人工短语权重。
                    // 旧写法把短语权重混进来，所有音节权重趋同，DP 会因为「多切一段多赚一次 log(w)」
                    // 把完整音节 9264(yang) 硬切成 92(ya/wa) + 64(ni)。
                    _syllableWeightFull[fk] = @(_syllableWeightFull[fk].intValue + freq);
                    NSDictionary *entry = @{@"w": ch, @"f": @(freq)};
                    NSMutableArray<NSDictionary *> *af = _syllableCharsFull[fk];
                    if (!af) { af = [NSMutableArray array]; _syllableCharsFull[fk] = af; }
                    NSMutableArray<NSDictionary *> *at = _syllableCharsT9[tk];
                    if (!at) { at = [NSMutableArray array]; _syllableCharsT9[tk] = at; }
                    [af addObject:entry];
                    [at addObject:entry];
                }
            }
        }
        NSString *wStr = [NSString stringWithUTF8String:word];
        NSString *pyStr = [NSString stringWithUTF8String:py];
        if (wStr && pyStr && _wordPinyin[wStr] == nil) {
            _wordPinyin[wStr] = pyStr;
        }
    }
    // 每个音节按词频排序并保留前 40 个单字，供任意词组实时组合
    NSComparator byCharFreq = ^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double fa = [a[@"f"] doubleValue], fb = [b[@"f"] doubleValue];
        if (fa > fb) return NSOrderedAscending;
        if (fa < fb) return NSOrderedDescending;
        return NSOrderedSame;
    };
    for (NSString *k in _syllableCharsFull) {
        NSMutableArray *arr = _syllableCharsFull[k];
        [arr sortUsingComparator:byCharFreq];
        if (arr.count > 80) [arr removeObjectsInRange:NSMakeRange(80, arr.count - 80)];
    }
    for (NSString *k in _syllableCharsT9) {
        NSMutableArray *arr = _syllableCharsT9[k];
        [arr sortUsingComparator:byCharFreq];
        if (arr.count > 80) [arr removeObjectsInRange:NSMakeRange(80, arr.count - 80)];
    }

    // 顶栏拼音回显表：标准音节全集 + 每个九键数字串的最常用标准音节
    NSMutableSet *dfKeys = [NSMutableSet setWithCapacity:kIMEDisplaySyllableCount];
    NSMutableDictionary<NSString *, NSString *> *dtSyl = [NSMutableDictionary dictionaryWithCapacity:260];
    NSMutableDictionary<NSString *, NSNumber *> *dtW = [NSMutableDictionary dictionaryWithCapacity:260];
    for (int i = 0; i < kIMEDisplaySyllableCount; i++) {
        NSString *py = [NSString stringWithUTF8String:kIMEDisplaySyllables[i]];
        NSString *tk = imeT9OfPinyin(py);
        [dfKeys addObject:py];
        NSNumber *w = _syllableWeightFull[py] ?: @(1000);
        NSNumber *old = dtW[tk];
        if (!old || w.intValue > old.intValue) {
            dtW[tk] = w;
            dtSyl[tk] = py;
        }
    }
    _displayFullKeys = dfKeys;
    _displayT9Syllable = dtSyl;
    _displayT9Weight = dtW;
    _syllableWeightT9 = [dtW mutableCopy];

    int b = kIMEBigramCount;
    _bigrams = (IMEBigramItem *)calloc((size_t)b, sizeof(IMEBigramItem));
    _bigramCount = b;
    for (int i = 0; i < b; i++) {
        _bigrams[i].prev = kIMEBigrams[i].prev;
        _bigrams[i].next = kIMEBigrams[i].next;
        _bigrams[i].weight = kIMEBigrams[i].weight;
    }

    NSMutableArray<NSString *> *chars = [NSMutableArray arrayWithCapacity:1000];
    NSMutableSet<NSString *> *seenChar = [NSMutableSet set];
    for (int i = 0; i < n && chars.count < 1200; i++) {
        if (self.builtin[i].syllables != 1) continue;
        NSString *w = [NSString stringWithUTF8String:self.builtin[i].word];
        if (w.length == 1 && ![seenChar containsObject:w]) {
            [seenChar addObject:w];
            [chars addObject:w];
        }
    }
    _handwritingChars = [chars copy];
}

- (NSArray<NSString *> *)handwritingCharSet {
    return self.handwritingChars ?: @[];
}

- (NSString *)pinyinForWord:(NSString *)word {
    return self.wordPinyin[word] ?: @"";
}

- (NSArray<NSString *> *)syllablesForInput:(NSString *)input {
    NSString *raw = imeNormalizeInput(input ?: @"");
    if (raw.length == 0) return @[];
    BOOL t9Mode = ([raw characterAtIndex:0] >= '0' && [raw characterAtIndex:0] <= '9');
    NSArray<NSString *> *res = imeSyllableDP(raw, t9Mode, self.syllableKeysFull,
                                             self.displayT9Syllable, self.syllableWeightFull);
    return res.count ? res : @[raw];
}

- (NSArray<NSString *> *)syllableCandidatesForInput:(NSString *)input limit:(NSInteger)limit {
    NSArray<NSString *> *segs = [self syllablesForInput:input];
    if (segs.count == 0) return @[];
    NSString *first = segs[0];
    BOOL t9Mode = ([first characterAtIndex:0] >= '0' && [first characterAtIndex:0] <= '9');
    NSMutableArray<NSDictionary *> *items = [NSMutableArray arrayWithCapacity:48];
    for (int i = 0; i < self.builtinCount; i++) {
        IMEBuiltinItem it = self.builtin[i];
        const char *k = t9Mode ? it.firstT9 : it.firstFull;
        if (!k || strcmp(k, first.UTF8String) != 0) continue;
        NSString *w = [NSString stringWithUTF8String:it.word];
        if (w.length == 0) continue;
        // 先给首音节的单个同音字（你 / 尼 / 泥…），再给双字词、最后长短语，不再混入冷僻字与整句
        double tier = (w.length == 1) ? 300000000.0 : (w.length == 2 ? 200000000.0 : 100000000.0);
        double score = tier + log((double)it.freq + 1.0) * 1000.0;
        [items addObject:@{@"w": w, @"s": @(score)}];
    }
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *it in items) {
        NSString *w = it[@"w"];
        if (!w || [seen containsObject:w]) continue;
        [seen addObject:w];
        [out addObject:w];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

#pragma mark - 拼音自选（整串多音读法，如九键 9264 → yang / wang / zang / ya ni …）

/* 枚举「完整覆盖整串输入」的全部标准拼音读法：
   迭代加深保证先列 1 个整体音节（9264 → yang / wang / zang），
   再列 2 个及以上音节拆法（ya ni / wa ni …），同段数按真实单字词频排序。
   顶栏把这些读法全部做成可点选 chip，点哪个就出哪个读音的字。 */
- (NSArray<NSString *> *)pinyinReadingsForInput:(NSString *)input limit:(NSInteger)limit {
    NSString *raw = imeNormalizeInput(input ?: @"");
    if (raw.length == 0 || limit <= 0) return @[];
    BOOL t9Mode = ([raw characterAtIndex:0] >= '0' && [raw characterAtIndex:0] <= '9');
    NSUInteger len = raw.length;

    NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *byKey =
        [NSMutableDictionary dictionaryWithCapacity:300];
    for (int i = 0; i < kIMEDisplaySyllableCount; i++) {
        NSString *s = [NSString stringWithUTF8String:kIMEDisplaySyllables[i]];
        NSString *k = t9Mode ? imeT9OfPinyin(s) : s;
        NSMutableArray *arr = byKey[k];
        if (!arr) { arr = [NSMutableArray array]; byKey[k] = arr; }
        [arr addObject:s];
    }

    NSMutableArray<NSDictionary *> *found = [NSMutableArray arrayWithCapacity:64];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSInteger maxSegs = 1; maxSegs <= 4 && found.count < limit * 3; maxSegs++) {
        __block NSInteger visited = 0;
        __block void (^walk)(NSUInteger, NSMutableArray<NSString *> *, double, NSInteger);
        walk = ^(NSUInteger pos, NSMutableArray<NSString *> *path, double score, NSInteger count) {
            if (visited > 8000 || found.count >= 300) return;
            if (pos == len) {
                NSString *reading = [path componentsJoinedByString:@" "];
                if (reading.length == 0 || [seen containsObject:reading]) return;
                [seen addObject:reading];
                double rank = -10000.0 * (double)count + score;
                [found addObject:@{@"r": reading, @"s": @(rank), @"c": @(count)}];
                return;
            }
            if (count >= maxSegs) return;
            visited++;
            NSUInteger maxL = MIN((NSUInteger)6, len - pos);
            for (NSUInteger L = (t9Mode ? 2 : 1); L <= maxL; L++) {
                NSString *key = [raw substringWithRange:NSMakeRange(pos, L)];
                NSArray<NSString *> *syls = byKey[key];
                if (syls.count == 0) continue;
                for (NSString *s in syls) {
                    double w = [self.syllableWeightFull[s] doubleValue];
                    if (w <= 0) w = 1000.0;
                    [path addObject:s];
                    walk(pos + L, path, score + log(w + 1.0) + (double)L * 0.05, count + 1);
                    [path removeLastObject];
                }
            }
        };
        walk(0, [NSMutableArray array], 0.0, 0);
    }
    [found sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return [a[@"r"] compare:b[@"r"]];
    }];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:MIN(limit, (NSInteger)found.count)];
    for (NSDictionary *d in found) {
        [out addObject:d[@"r"]];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

- (NSArray<NSString *> *)pinyinOptionsForInput:(NSString *)input limit:(NSInteger)limit {
    return [self pinyinReadingsForInput:input limit:limit];
}

- (NSString *)keyForPinyin:(NSString *)pinyin t9Mode:(BOOL)t9Mode {
    NSString *flat = [[pinyin lowercaseString] stringByReplacingOccurrencesOfString:@"'" withString:@""];
    flat = [flat stringByReplacingOccurrencesOfString:@" " withString:@""];
    return t9Mode ? imeT9OfPinyin(flat) : flat;
}

- (NSArray<NSString *> *)charactersForPinyin:(NSString *)pinyin limit:(NSInteger)limit {
    if (pinyin.length == 0) return @[];
    const char *py = pinyin.UTF8String;
    NSMutableArray<NSDictionary *> *items = [NSMutableArray arrayWithCapacity:64];
    for (int i = 0; i < self.builtinCount; i++) {
        IMEBuiltinItem it = self.builtin[i];
        if (it.syllables != 1 || strcmp(it.full, py) != 0) continue;
        NSString *w = [NSString stringWithUTF8String:it.word];
        if (w.length != 1) continue;
        [items addObject:@{@"w": w, @"f": @(it.freq)}];
    }
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"f"] compare:a[@"f"]];
    }];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:limit];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *it in items) {
        NSString *w = it[@"w"];
        if (!w || [seen containsObject:w]) continue;
        [seen addObject:w];
        [out addObject:w];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

// 按音节实时组合高频双字/三字词组，覆盖词库里缺失的任意常用搭配（如 6474 → 你去）
- (NSArray<NSDictionary *> *)generatedPhrasesForInput:(NSString *)input limit:(NSInteger)limit {
    NSArray<NSString *> *segs = [self syllablesForInput:input];
    if (segs.count < 2 || segs.count > 3) return @[];
    BOOL t9Mode = ([input characterAtIndex:0] >= '0' && [input characterAtIndex:0] <= '9');
    NSDictionary<NSString *, NSMutableArray<NSDictionary *> *> *idx = t9Mode ? self.syllableCharsT9 : self.syllableCharsFull;
    NSInteger perSyl = (segs.count == 2) ? 24 : 10;
    NSMutableArray<NSArray<NSDictionary *> *> *choices = [NSMutableArray arrayWithCapacity:segs.count];
    for (NSString *seg in segs) {
        NSArray *arr = idx[seg];
        if (arr.count == 0) return @[];
        [choices addObject:[arr subarrayWithRange:NSMakeRange(0, MIN(perSyl, (NSInteger)arr.count))]];
    }
    NSMutableArray<NSDictionary *> *all = [NSMutableArray array];
    __block void (^walk)(NSInteger, NSMutableString *, double);
    walk = ^(NSInteger k, NSMutableString *cur, double score) {
        if (k == (NSInteger)choices.count) {
            [all addObject:@{@"w": [cur copy], @"s": @(score)}];
            return;
        }
        for (NSDictionary *it in choices[k]) {
            NSUInteger oldLen = cur.length;
            [cur appendString:it[@"w"]];
            walk(k + 1, cur, score + log([it[@"f"] doubleValue] + 1.0));
            [cur deleteCharactersInRange:NSMakeRange(oldLen, cur.length - oldLen)];
        }
    };
    walk(0, [NSMutableString string], 0.0);
    [all sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *it in all) {
        NSString *w = it[@"w"];
        if (!w || [seen containsObject:w]) continue;
        [seen addObject:w];
        [out addObject:it];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

- (BOOL)word:(NSString *)word matchesFirstSyllableOfInput:(NSString *)input {
    if (word.length != 1) return NO;
    NSArray<NSString *> *segs = [self syllablesForInput:input];
    if (segs.count == 0) return NO;
    NSString *first = segs[0];
    NSString *py = [self pinyinForWord:word];
    if (py.length == 0) return NO;
    NSString *syl = [py componentsSeparatedByString:@"'"][0];
    BOOL t9Mode = ([first characterAtIndex:0] >= '0' && [first characterAtIndex:0] <= '9');
    if (t9Mode) return [imeT9OfPinyin(syl) isEqualToString:first];
    return [syl isEqualToString:first];
}

- (NSString *)pinyinForSyllableKey:(NSString *)key t9Mode:(BOOL)t9Mode {
    if (key.length == 0) return @"";
    if (t9Mode) {
        NSString *s = self.displayT9Syllable[key];
        if (s.length) return s;
    }
    for (int i = 0; i < self.builtinCount; i++) {
        IMEBuiltinItem it = self.builtin[i];
        const char *k = t9Mode ? it.firstT9 : it.firstFull;
        if (k && strcmp(k, key.UTF8String) == 0) {
            return [NSString stringWithUTF8String:it.firstFull];
        }
    }
    return key;
}

/* 顶栏专用音节切分：与候选索引共用「整音节优先」DP，
   保证 9264 → yang、64426 → ni hao、nihaochifanlema → ni hao chi fan le ma。 */
- (NSArray<NSString *> *)displaySyllablesForInput:(NSString *)raw t9Mode:(BOOL)t9Mode {
    return imeSyllableDP(raw, t9Mode, self.displayFullKeys,
                         self.displayT9Syllable, self.syllableWeightFull);
}

- (NSString *)pinyinDisplayForInput:(NSString *)input
                                 t9:(BOOL)t9Mode
                     preferredPinyin:(NSString *)preferred {
    NSString *raw = imeNormalizeInput(input ?: @"");
    if (raw.length == 0) return @"";
    // 候选词拼音与输入完全吻合时直接采用，多音字也与当前选中的词保持一致
    if (preferred.length) {
        NSString *flat = [preferred stringByReplacingOccurrencesOfString:@"'" withString:@""];
        BOOL match = t9Mode ? [imeT9OfPinyin(flat) isEqualToString:raw]
                            : [imeNormalizeInput(flat) isEqualToString:raw];
        if (match) return [preferred stringByReplacingOccurrencesOfString:@"'" withString:@" "];
    }

    NSArray<NSString *> *segs = [self displaySyllablesForInput:raw t9Mode:t9Mode];
    if (segs.count) {
        NSMutableArray<NSString *> *letters = [NSMutableArray arrayWithCapacity:segs.count];
        for (NSString *seg in segs) {
            NSString *py = t9Mode ? self.displayT9Syllable[seg] : seg;
            if (py.length == 0) return raw;
            [letters addObject:py];
        }
        return [letters componentsJoinedByString:@" "];
    }

    // 拼音还没打完：已组成音节 + 剩余原始按键，绝不输出 abc / ghi / mno 键帽字母
    NSMutableArray<NSString *> *letters = [NSMutableArray array];
    NSUInteger pos = 0;
    while (pos < raw.length) {
        BOOL found = NO;
        for (NSUInteger L = MIN((NSUInteger)6, raw.length - pos); L >= (t9Mode ? 2 : 1); L--) {
            NSString *seg = [raw substringWithRange:NSMakeRange(pos, L)];
            if (t9Mode && !self.displayT9Syllable[seg]) continue;
            if (!t9Mode && ![self.displayFullKeys containsObject:seg]) continue;
            NSString *py = t9Mode ? self.displayT9Syllable[seg] : seg;
            [letters addObject:py];
            pos += L;
            found = YES;
            break;
        }
        if (!found) {
            [letters addObject:[raw substringFromIndex:pos]];
            break;
        }
    }
    return [letters componentsJoinedByString:@" "];
}

/* 整句没完整命中时，给出当前输入的最长多字前缀词组。
   例如打「你好，吃饭了吗，今天天气不错」而词库没有整句时，
   先给「你好」「你好，吃饭了吗」这类词组，选完只消耗对应按键，余下继续拼后半句。 */
- (NSArray<NSDictionary *> *)leadingPhraseCandidatesForInput:(NSString *)input limit:(NSInteger)limit {
    NSString *raw = imeNormalizeInput(input ?: @"");
    if (raw.length < 3) return @[];
    BOOL t9Mode = ([raw characterAtIndex:0] >= '0' && [raw characterAtIndex:0] <= '9');
    const char *inC = raw.UTF8String;
    size_t inLen = strlen(inC);
    NSMutableArray<NSDictionary *> *items = [NSMutableArray arrayWithCapacity:64];

    for (int i = 0; i < self.builtinCount; i++) {
        IMEBuiltinItem it = self.builtin[i];
        const char *k = t9Mode ? it.t9 : it.full;
        size_t kl = strlen(k);
        if (kl == 0 || kl >= inLen) continue;
        if (strncmp(inC, k, kl) != 0) continue;
        NSString *w = [NSString stringWithUTF8String:it.word];
        if (w.length < 2) continue;
        double score = (double)kl * 100000.0 + log((double)it.freq + 1.0) * 10.0;
        [items addObject:@{@"w": w, @"key": [NSString stringWithUTF8String:k], @"s": @(score)}];
    }
    for (IMESentenceMemory *rec in [IMEStore shared].allSentences) {
        if (rec.text.length < 2) continue;
        NSString *key = t9Mode ? rec.t9 : rec.pinyin;
        if (key.length == 0 || key.length >= raw.length) continue;
        if (![raw hasPrefix:key]) continue;
        double score = (double)key.length * 100000.0 + 90000.0;
        [items addObject:@{@"w": rec.text, @"key": key, @"s": @(score)}];
    }
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return [a[@"w"] compare:b[@"w"]];
    }];
    NSMutableArray<NSDictionary *> *out = [NSMutableArray arrayWithCapacity:limit];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *it in items) {
        NSString *w = it[@"w"];
        if (!w || [seen containsObject:w]) continue;
        [seen addObject:w];
        [out addObject:it];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

- (NSString *)prefixKeyForWord:(NSString *)word input:(NSString *)input {
    if (word.length < 2) return nil;
    NSString *raw = imeNormalizeInput(input ?: @"");
    if (raw.length < 3) return nil;
    BOOL t9Mode = ([raw characterAtIndex:0] >= '0' && [raw characterAtIndex:0] <= '9');
    NSString *py = [self pinyinForWord:word];
    if (py.length == 0) {
        for (IMESentenceMemory *rec in [IMEStore shared].allSentences) {
            if ([rec.text isEqualToString:word]) { py = rec.pinyin; break; }
        }
    }
    if (py.length == 0) return nil;
    NSString *flat = [py stringByReplacingOccurrencesOfString:@"'" withString:@""];
    NSString *key = t9Mode ? imeT9OfPinyin(flat) : flat;
    if (key.length == 0 || key.length >= raw.length) return nil;
    return [raw hasPrefix:key] ? key : nil;
}

/* 任意位置子串候选：旧版只做整串精确匹配与前缀匹配，长句里夹在中间的「有」「袜子」「吗」全部消失。
   这里在整串按键里搜索所有词条的键串，按位置靠前、词长更长、词频更高排序。 */
- (NSArray<NSDictionary *> *)substringCandidatesForInput:(NSString *)input
                                                   t9Mode:(BOOL)t9Mode
                                                    limit:(NSInteger)limit {
    NSString *raw = imeNormalizeInput(input ?: @"");
    const char *inC = raw.UTF8String;
    size_t inLen = strlen(inC);
    if (inLen < 2) return @[];
    NSMutableArray<NSDictionary *> *items = [NSMutableArray arrayWithCapacity:160];
    for (int i = 0; i < self.builtinCount; i++) {
        IMEBuiltinItem it = self.builtin[i];
        const char *k = t9Mode ? it.t9 : it.full;
        size_t kl = strlen(k);
        if (kl == 0 || kl > inLen) continue;
        const char *hit = strstr(inC, k);
        if (!hit) continue;
        size_t pos = (size_t)(hit - inC);
        NSString *w = [NSString stringWithUTF8String:it.word];
        NSUInteger cl = w.length;
        if (cl == 0) continue;
        if (cl == 1 && it.freq < 3000) continue;
        if (cl >= 2 && it.freq < 500) continue;
        double score = 1450000000.0 + (double)cl * 14000000.0
                     - (double)pos * 600000.0
                     + log((double)it.freq + 1.0) * 20.0
                     + (pos == 0 ? 15000000.0 : 0.0)
                     + (kl == inLen ? 30000000.0 : 0.0);
        [items addObject:@{@"w": w, @"s": @(score)}];
    }
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return [a[@"w"] compare:b[@"w"]];
    }];
    NSMutableArray<NSDictionary *> *out = [NSMutableArray arrayWithCapacity:limit];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *it in items) {
        NSString *w = it[@"w"];
        if (!w || [seen containsObject:w]) continue;
        [seen addObject:w];
        [out addObject:it];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

- (NSArray<NSString *> *)frequentPhrasesWithLimit:(NSInteger)limit {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    // 用户自定义常用语句置顶
    for (NSString *custom in [IMEStore shared].allCustomPhrases) {
        if (custom.length == 0 || [seen containsObject:custom]) continue;
        [seen addObject:custom];
        [out addObject:custom];
        if (out.count >= limit) return out;
    }
    // 个人整句记忆
    for (IMESentenceMemory *rec in [IMEStore shared].allSentences) {
        if (rec.text.length == 0 || [seen containsObject:rec.text]) continue;
        [seen addObject:rec.text];
        [out addObject:rec.text];
        if (out.count >= limit) return out;
    }
    // 内置高频对话短语按词频排序
    NSMutableArray<NSDictionary *> *ranked = [NSMutableArray arrayWithCapacity:kIMEPhraseCount];
    for (int i = 0; i < kIMEPhraseCount; i++) {
        [ranked addObject:@{@"w": [NSString stringWithUTF8String:kIMEPhrases[i].word],
                            @"f": @(kIMEPhrases[i].freq)}];
    }
    [ranked sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"f"] compare:b[@"f"]];
    }];
    for (NSDictionary *d in ranked) {
        NSString *w = d[@"w"];
        if (w.length == 0 || [seen containsObject:w]) continue;
        [seen addObject:w];
        [out addObject:w];
        if (out.count >= limit) break;
    }
    return out;
}

- (NSString *)chineseContextFrom:(NSString *)text maxLength:(NSUInteger)maxLength {
    if (text.length == 0) return @"";
    NSUInteger start = text.length;
    NSUInteger count = 0;
    while (start > 0 && count < maxLength) {
        unichar c = [text characterAtIndex:start - 1];
        if (c >= 0x4E00 && c <= 0x9FFF) {
            start--; count++;
        } else {
            break;
        }
    }
    return [text substringFromIndex:start];
}

- (NSArray<NSString *> *)candidatesForInput:(NSString *)rawInput {
    return [self candidatesForInput:rawInput context:@""];
}

- (NSArray<NSDictionary *> *)rankedItemsForInput:(NSString *)rawInput context:(NSString *)context {
    NSString *input = imeNormalizeInput(rawInput ?: @"");
    if (input.length == 0) return @[];
    const char *inC = input.UTF8String;
    size_t inLen = strlen(inC);
    BOOL t9Mode = (inC[0] >= '0' && inC[0] <= '9');

    NSMutableArray<NSDictionary *> *items = [NSMutableArray arrayWithCapacity:64];
    BOOL hasExactWholePhrase = NO;

    // 0) 个人整句记忆：用户打过的整句话，下次同样拼音/九键数字直接置顶
    for (IMESentenceMemory *rec in [IMEStore shared].allSentences) {
        NSString *key = t9Mode ? rec.t9 : rec.pinyin;
        const char *keyC = key.UTF8String;
        if (!keyC || strlen(keyC) == 0) continue;
        int level = imeMatchLevel(keyC, "", inC);
        if (level == 0) continue;
        double score = 1860000000.0 + (double)rec.seq * 0.01
                     + (double)MIN(rec.hits, 100) * 0.1
                     + (level == 3 ? 500000.0 : 0.0);
        [items addObject:@{@"w": rec.text, @"s": @(score), @"exact": @(level == 3 ? 1 : 0)}];
        if (level == 3 && rec.text.length >= 2) hasExactWholePhrase = YES;
    }

    // 0.5) 上下文接续联想：上一词/上一句 + 当前输入，直接给出续接词组或整句
    NSString *ctx = [self chineseContextFrom:context maxLength:6];
    if (ctx.length) {
        for (NSString *next in [self predictionsForContext:ctx]) {
            NSString *py = [self pinyinForWord:next];
            if (py.length == 0) continue;
            NSString *flat = [py stringByReplacingOccurrencesOfString:@"'" withString:@""];
            NSString *key = t9Mode ? imeT9OfPinyin(flat) : flat;
            int level = imeMatchLevel(key.UTF8String, "", inC);
            if (level == 0) continue;
            double score = 1820000000.0 + (double)next.length * 200000.0
                         + (level == 3 ? 2000000.0 : 0.0);
            [items addObject:@{@"w": next, @"s": @(score), @"exact": @(level == 3 ? 1 : 0)}];
        }
    }

    // 1) 个人选词记忆：只要命中输入，一律排到内置词之前，最近选的排最前
    for (IMEWordMemory *rec in [IMEStore shared].allWords) {
        NSString *py = rec.pinyin.length ? rec.pinyin : [self pinyinForWord:rec.word];
        if (py.length == 0) continue;
        int level = 0;
        if (t9Mode) {
            level = imeMatchT9Level(imeT9OfPinyin(py).UTF8String, inC);
        } else {
            NSString *flat = [py stringByReplacingOccurrencesOfString:@"'" withString:@""];
            NSMutableString *initials = [NSMutableString string];
            for (NSString *syl in [py componentsSeparatedByString:@"'"]) {
                if (syl.length) [initials appendFormat:@"%C", [syl characterAtIndex:0]];
            }
            level = imeMatchLevel(flat.UTF8String, initials.UTF8String, inC);
        }
        if (level == 0) continue;
        double score = 2000000000.0 + (double)rec.seq + (double)MIN(rec.hits, 50) * 0.01;
        [items addObject:@{@"w": rec.word, @"s": @(score), @"exact": @(level == 3 ? 1 : 0)}];
    }

    // 2) 内置真实高频词库 + 102 条高频对话词组/整句（jieba 词频 + 主流语序）
    //    单字精确命中保持首选，其后立刻给出常用双字词、词组与整句，确保第一屏可见
    int n = kIMELexiconCount;
    for (int i = 0; i < self.builtinCount; i++) {
        IMEBuiltinItem it = self.builtin[i];
        int level = t9Mode ? imeMatchT9Level(it.t9, inC) : imeMatchLevel(it.full, it.initials, inC);
        if (level == 0) continue;
        double lf = log((double)it.freq + 1.0);
        BOOL phrase = (i >= n);
        double score = 0;
        if (level == 3) {
            if (it.syllables == 1) {
                // 多音节输入时单字一律让位给词组/整句，不再抢第一屏
                score = (inLen >= 3 ? 1400000000.0 : 1500000000.0) + lf * 100000.0;
            } else if (phrase) {
                score = 1950000000.0 + it.syllables * 1000000.0 + lf * 10000.0;
                if (strlen(it.t9) == inLen || (strlen(it.full) == inLen)) hasExactWholePhrase = YES;
            } else {
                score = 1300000000.0 + it.syllables * 10000000.0 + lf * 10000.0;
            }
        } else if (level == 2) {
            // 覆盖率 = 候选键长 / 输入长度（越接近 1 表示覆盖越多输入），旧写法分子分母颠倒导致长输入单字霸屏
            double cover = t9Mode ? ((double)strlen(it.t9) / (double)inLen)
                                  : ((double)strlen(it.full) / (double)inLen);
            score = 1000000000.0 + cover * 300000000.0 + lf * 10000.0
                  + it.syllables * 1000000.0 + (phrase ? 20000000.0 : 0.0);
        } else {
            score = 100000000.0 + lf * 10000.0 + it.syllables * 10000.0;
        }
        [items addObject:@{@"w": [NSString stringWithUTF8String:it.word], @"s": @(score), @"exact": @(level == 3 ? 1 : 0)}];
    }

    // 2.5) 词组优先：按音节实时组合高频双字/三字词组，补上词库里缺的常用搭配
    NSArray<NSDictionary *> *gen = [self generatedPhrasesForInput:input limit:24];
    for (NSDictionary *it in gen) {
        double combined = [it[@"s"] doubleValue];
        double tier = (combined > 20.0) ? 1420000000.0 : 1280000000.0;
        [items addObject:@{@"w": it[@"w"], @"s": @(tier + combined * 10000.0), @"exact": @1}];
    }

    // 3) 整句 / 多词连续输入：把整串输入按词条分词拼接，支持任意长度（九键数字串与 26 键字母串通用）
    if (inLen >= 3) {
        NSArray<NSString *> *combo = [self sentenceCandidatesForInput:input t9Mode:t9Mode limit:12];
        NSInteger r = 0;
        for (NSString *w in combo) {
            if (w.length == 0) continue;
            double score = 1780000000.0 - (double)r * 100000.0;
            [items addObject:@{@"w": w, @"s": @(score), @"exact": @1, @"combo": @1}];
            r++;
        }
    }

    // 3.5) 整句词库没有完整命中时，给出可先上屏的多字前缀词组（如「你好」），
    //      点选后只消耗对应按键，余下按键继续出「吃饭了吗」，绝不直接掉回单字
    if (!hasExactWholePhrase && inLen >= 3) {
        NSArray<NSDictionary *> *chunks = [self leadingPhraseCandidatesForInput:input limit:16];
        for (NSDictionary *ch in chunks) {
            double score = 1800000000.0 + [ch[@"s"] doubleValue];
            [items addObject:@{@"w": ch[@"w"], @"s": @(score), @"exact": @1}];
        }
    }

    // 3.6) 任意位置词组与高频单字：长句中间夹的「有」「袜子」「吗」照样进候选
    if (inLen >= 2) {
        NSArray<NSDictionary *> *subs = [self substringCandidatesForInput:input t9Mode:t9Mode limit:24];
        for (NSDictionary *it in subs) {
            [items addObject:@{@"w": it[@"w"], @"s": it[@"s"], @"exact": @1}];
        }
    }

    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return [a[@"w"] compare:b[@"w"]];
    }];

    NSMutableArray<NSDictionary *> *dedup = [NSMutableArray arrayWithCapacity:items.count];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *it in items) {
        NSString *w = it[@"w"];
        if (!w || [seen containsObject:w]) continue;
        [seen addObject:w];
        [dedup addObject:it];
    }
    return dedup;
}

- (NSArray<NSString *> *)candidatesForInput:(NSString *)rawInput context:(NSString *)context {
    NSArray<NSDictionary *> *items = [self rankedItemsForInput:rawInput context:context];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:60];
    for (NSDictionary *it in items) {
        NSString *w = it[@"w"];
        // 整句与长短语交给上方「整句预选栏」；候选栏只保留 1~3 字的单字和词组
        if (w.length > 3 || [it[@"combo"] boolValue]) continue;
        [out addObject:w];
        if (out.count >= 60) break;
    }
    return out;
}

- (NSArray<NSString *> *)sentenceCandidatesForInput:(NSString *)rawInput
                                            context:(NSString *)context
                                              limit:(NSInteger)limit {
    NSArray<NSDictionary *> *items = [self rankedItemsForInput:rawInput context:context];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:MAX(1, limit)];
    for (NSDictionary *it in items) {
        NSString *w = it[@"w"];
        if (w.length < 4) continue;
        [out addObject:w];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

- (NSArray<NSString *> *)sentenceCandidatesForInput:(NSString *)input t9Mode:(BOOL)t9Mode limit:(NSInteger)limit {
    const char *inC = input.UTF8String;
    size_t n = strlen(inC);
    if (n == 0) return @[];
    NSMutableArray<NSMutableArray<NSNumber *> *> *matches = [NSMutableArray arrayWithCapacity:n];
    for (size_t pos = 0; pos < n; pos++) {
        // 单字与多字词分开留名额：否则「好/那/哦/鄂」这类超高词频单字会把「干吗」挤出候选
        NSMutableArray<NSNumber *> *singles = [NSMutableArray array];
        NSMutableArray<NSNumber *> *multis = [NSMutableArray array];
        for (int i = 0; i < self.builtinCount; i++) {
            const char *key = t9Mode ? self.builtin[i].t9 : self.builtin[i].full;
            size_t kl = strlen(key);
            if (kl == 0 || pos + kl > n) continue;
            if (memcmp(inC + pos, key, kl) != 0) continue;
            NSString *w = [NSString stringWithUTF8String:self.builtin[i].word];
            if (w.length <= 1) [singles addObject:@(i)];
            else [multis addObject:@(i)];
        }
        NSComparator byFreq = ^NSComparisonResult(NSNumber *a, NSNumber *b) {
            int fa = self.builtin[a.intValue].freq, fb = self.builtin[b.intValue].freq;
            if (fa > fb) return NSOrderedAscending;
            if (fa < fb) return NSOrderedDescending;
            return NSOrderedSame;
        };
        [singles sortUsingComparator:byFreq];
        [multis sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
            IMEBuiltinItem ia = self.builtin[a.intValue], ib = self.builtin[b.intValue];
            double sa = (double)ia.freq * (1.0 + 0.4 * (double)(imeUTF8CharCount(ia.word) - 1));
            double sb = (double)ib.freq * (1.0 + 0.4 * (double)(imeUTF8CharCount(ib.word) - 1));
            if (sa > sb) return NSOrderedAscending;
            if (sa < sb) return NSOrderedDescending;
            return NSOrderedSame;
        }];
        if (singles.count > 10) [singles removeObjectsInRange:NSMakeRange(10, singles.count - 10)];
        if (multis.count > 14) [multis removeObjectsInRange:NSMakeRange(14, multis.count - 14)];
        NSMutableArray<NSNumber *> *m = [NSMutableArray arrayWithArray:multis];
        [m addObjectsFromArray:singles];
        [m sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
            IMEBuiltinItem ia = self.builtin[a.intValue], ib = self.builtin[b.intValue];
            double sa = (double)ia.freq * (imeUTF8CharCount(ia.word) > 1 ? 3.0 : 1.0);
            double sb = (double)ib.freq * (imeUTF8CharCount(ib.word) > 1 ? 3.0 : 1.0);
            if (sa > sb) return NSOrderedAscending;
            if (sa < sb) return NSOrderedDescending;
            return NSOrderedSame;
        }];
        [matches addObject:m];
    }
    NSMutableArray<NSDictionary *> *found = [NSMutableArray array];
    __block NSInteger visited = 0;
    __weak typeof(self) ws = self;
    __block void (^dfs)(size_t, NSMutableString *, double, NSInteger);
    dfs = ^(size_t pos, NSMutableString *cur, double score, NSInteger segs) {
        IMEEngine *ss = ws;
        if (!ss) return;
        if (visited > 12000 || found.count > 120) return;
        visited++;
        if (pos >= n) {
            if (cur.length > 0) [found addObject:@{@"w": [cur copy], @"s": @(score)}];
            return;
        }
        if (segs >= 6) return;
        for (NSNumber *num in matches[pos]) {
            IMEBuiltinItem it = ss.builtin[num.intValue];
            const char *key = t9Mode ? it.t9 : it.full;
            size_t kl = strlen(key);
            if (kl == 0) continue;
            NSString *part = [NSString stringWithUTF8String:it.word];
            if (part.length == 0) continue;
            // 多字词加分、碎单字扣分，避免「好那哦鄂」这类逐字乱拼盖过「干吗呢」
            double add = log((double)it.freq + 1.0) + (part.length >= 2 ? 10.0 + (double)part.length * 2.0 : -8.0);
            NSUInteger oldLen = cur.length;
            [cur appendString:part];
            dfs(pos + kl, cur, score + add, segs + 1);
            [cur deleteCharactersInRange:NSMakeRange(oldLen, cur.length - oldLen)];
        }
    };
    dfs(0, [NSMutableString string], 0.0, 0);
    [found sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *d in found) {
        NSString *w = d[@"w"];
        if (w.length == 0 || [seen containsObject:w]) continue;
        [seen addObject:w];
        [out addObject:w];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

- (NSArray<NSString *> *)predictionsForContext:(NSString *)context {
    NSString *ctx = [self chineseContextFrom:context maxLength:6];
    if (ctx.length == 0) return @[];
    const char *ctxC = ctx.UTF8String;
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];

    // 1) 个人上下轮记忆优先
    for (IMEPairMemory *rec in [IMEStore shared].allPairs) {
        if (![ctx hasSuffix:rec.prev]) continue;
        double score = 2000000000.0 + (double)rec.seq + (double)MIN(rec.hits, 50) * 0.01;
        [items addObject:@{@"w": rec.next, @"s": @(score)}];
    }

    // 2) 主流对话联想，长上下文优先（最长 6 字，覆盖「我今天很开心」等整句接续）
    NSUInteger maxSuffix = MIN(6, ctx.length);
    for (NSUInteger L = maxSuffix; L >= 1; L--) {
        NSString *suffix = [ctx substringFromIndex:ctx.length - L];
        const char *sufC = suffix.UTF8String;
        for (int i = 0; i < self.bigramCount; i++) {
            if (strcmp(self.bigrams[i].prev, sufC) != 0) continue;
            // 后缀越长越精确：整句接续（如「我想你了」→「你在干嘛」）必须压过单字泛联想
            double score = 100000000.0 + (double)L * 10000000.0 + (double)self.bigrams[i].weight * 1000.0;
            [items addObject:@{@"w": [NSString stringWithUTF8String:self.bigrams[i].next], @"s": @(score)}];
        }
    }
    (void)ctxC;

    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return [a[@"w"] compare:b[@"w"]];
    }];

    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:8];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *it in items) {
        NSString *w = it[@"w"];
        if (!w || [seen containsObject:w]) continue;
        [seen addObject:w];
        [out addObject:w];
        if (out.count >= 8) break;
    }
    return out;
}

- (NSArray<NSString *> *)commandSuggestionsForInput:(NSString *)prefix limit:(NSInteger)limit {
    NSString *p = [[prefix lowercaseString] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSMutableArray<NSDictionary *> *items = [NSMutableArray arrayWithCapacity:64];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];

    BOOL adminContext = NO;
    if (p.length) {
        NSArray *adminWords = @[@"admin", @"root", @"sudo", @"su", @"passwd", @"chmod",
                                @"chown", @"useradd", @"visudo", @"whoami", @"configure", @"config"];
        for (NSString *aw in adminWords) {
            if ([p hasPrefix:aw] || [aw hasPrefix:p]) { adminContext = YES; break; }
        }
    }

    for (int i = 0; i < kIMECommandCount; i++) {
        const char *w = kIMECommands[i].word;
        NSString *cmd = [NSString stringWithUTF8String:w];
        if ([seen containsObject:cmd]) continue;
        double score = (double)kIMECommands[i].freq;
        BOOL prefixHit = (p.length == 0 || [cmd hasPrefix:p]);
        BOOL related = adminContext && ([cmd isEqualToString:@"root"] || [cmd isEqualToString:@"configure"] ||
                                        [cmd isEqualToString:@"sudo"] || [cmd isEqualToString:@"chmod"] ||
                                        [cmd isEqualToString:@"passwd"] || [cmd isEqualToString:@"visudo"] ||
                                        [cmd isEqualToString:@"whoami"] || [cmd isEqualToString:@"useradd"]);
        if (p.length > 0 && !prefixHit && !related) continue;
        if (!prefixHit) score *= 0.6;
        if (p.length && [cmd isEqualToString:p]) score *= 1.5; // 已完整输入时回车保持原词，滑选再换后续命令
        [seen addObject:cmd];
        [items addObject:@{@"w": cmd, @"s": @(score)}];
    }
    [items sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"s"] compare:a[@"s"]];
    }];
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:limit];
    for (NSDictionary *it in items) {
        [out addObject:it[@"w"]];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

- (void)learnSelection:(NSString *)word forInput:(NSString *)input {
    if (word.length == 0) return;
    NSString *py = [self pinyinForWord:word];
    if (py.length == 0) {
        // 用户自造词：把本次输入的字母按音节粗略还原，保证下次同样拼音仍能置顶
        NSString *norm = imeNormalizeInput(input ?: @"");
        py = norm.length ? norm : [self pinyinForWord:word];
    }
    [[IMEStore shared] recordWord:word pinyin:py ?: @""];
}

- (void)learnPrediction:(NSString *)next after:(NSString *)prev {
    if (next.length == 0) return;
    NSString *ctx = [self chineseContextFrom:prev maxLength:6];
    if (ctx.length == 0) return;
    [[IMEStore shared] recordPair:ctx next:next];
}

- (void)sentencePinyinForChinese:(NSString *)text pinyin:(NSString **)pinyin t9:(NSString **)t9 {
    NSMutableString *flat = [NSMutableString string];
    for (NSInteger i = 0; i < text.length; i++) {
        NSString *ch = [text substringWithRange:NSMakeRange(i, 1)];
        NSString *py = [self pinyinForWord:ch];
        if (py.length == 0) continue;
        [flat appendString:[py stringByReplacingOccurrencesOfString:@"'" withString:@""]];
    }
    NSString *pyOut = [flat copy];
    NSString *t9Out = imeT9OfPinyin(pyOut);
    if (pinyin) *pinyin = pyOut;
    if (t9) *t9 = t9Out;
}

- (void)learnSentence:(NSString *)text pinyin:(NSString *)pinyin t9:(NSString *)t9 {
    if (text.length < 2) return;
    NSString *py = pinyin;
    NSString *t9str = t9;
    if (py.length == 0 || t9str.length == 0) {
        [self sentencePinyinForChinese:text pinyin:&py t9:&t9str];
    }
    if (py.length == 0 || t9str.length == 0) return;
    [[IMEStore shared] recordSentence:text pinyin:py t9:t9str];
}

- (NSDictionary *)stats {
    IMEStore *st = [IMEStore shared];
    return @{
        @"builtinWords": @(self.builtinCount),
        @"builtinBigrams": @(self.bigramCount),
        @"personalWords": @(st.allWords.count),
        @"personalPairs": @(st.allPairs.count),
        @"personalSentences": @(st.allSentences.count),
        @"kbOffset": @(st.keyboardHeightOffset),
        @"appGroup": @(st.usesAppGroup),
        @"storagePath": st.storagePath
    };
}

- (NSArray<NSDictionary *> *)personalWordsSorted {
    NSMutableArray *out = [NSMutableArray array];
    NSDateFormatter *df = [NSDateFormatter new];
    df.dateFormat = @"MM-dd HH:mm";
    for (IMEWordMemory *r in [IMEStore shared].allWords) {
        [out addObject:@{@"word": r.word, @"pinyin": r.pinyin ?: @"", @"hits": @(r.hits), @"seq": @(r.seq)}];
    }
    return out;
}

- (void)clearMemory {
    [[IMEStore shared] clearAll];
}

- (void)flush {
    [[IMEStore shared] flush];
}

@end
