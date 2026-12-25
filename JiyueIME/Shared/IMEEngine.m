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
/// 二元搭配哈希表（prev + 0x1F + next → weight），解码与组词时 O(1) 查语境概率
@property (nonatomic, strong) NSDictionary<NSString *, NSNumber *> *bigramMap;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *wordPinyin;
@property (nonatomic, strong) NSArray<NSString *> *phraseWordsByFreq;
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

/* 九键数字键对应的字母 + 常见英文/字母词表：九键中文下打字母（QQ / WX / ok…）
   必须直接给出英文字母候选，不能把按键数字原样塞进拼写区、也不能只给不相干的汉字。 */
static const char *imeT9LettersOf(char d) {
    switch (d) {
        case '2': return "abc";
        case '3': return "def";
        case '4': return "ghi";
        case '5': return "jkl";
        case '6': return "mno";
        case '7': return "pqrs";
        case '8': return "tuv";
        case '9': return "wxyz";
        default: return "";
    }
}

static char imeT9LetterToDigit(char c) {
    if (c >= 'a' && c <= 'c') return '2';
    if (c >= 'd' && c <= 'f') return '3';
    if (c >= 'g' && c <= 'i') return '4';
    if (c >= 'j' && c <= 'l') return '5';
    if (c >= 'm' && c <= 'o') return '6';
    if (c >= 'p' && c <= 's') return '7';
    if (c >= 't' && c <= 'v') return '8';
    if (c >= 'w' && c <= 'z') return '9';
    return 0;
}

static NSArray<NSString *> *imeLatinTokenList(void) {
    static NSArray<NSString *> *toks = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 高频字母词排前面（qq 置顶），其余按字母序补齐
        toks = @[@"qq", @"wx", @"ok", @"app", @"tv", @"vip", @"vx", @"ai", @"ip", @"id",
                 @"gg", @"mm", @"dd", @"pp", @"tt", @"yy", @"zz", @"xx", @"cpu", @"gpu",
                 @"bug", @"wifi", @"lol", @"yyds", @"xswl", @"awsl", @"pk", @"vs", @"mv",
                 @"pc", @"ppt", @"sms", @"gps", @"nfc", @"usb", @"sim", @"diy", @"kfc",
                 @"wb", @"tb", @"jd", @"pdd", @"zfb", @"pyq", @"em"]; 
    });
    return toks;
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
    NSMutableDictionary<NSString *, NSNumber *> *bmap = [NSMutableDictionary dictionaryWithCapacity:(NSUInteger)b];
    for (int i = 0; i < b; i++) {
        _bigrams[i].prev = kIMEBigrams[i].prev;
        _bigrams[i].next = kIMEBigrams[i].next;
        _bigrams[i].weight = kIMEBigrams[i].weight;
        NSString *pk = [NSString stringWithUTF8String:kIMEBigrams[i].prev];
        NSString *nk = [NSString stringWithUTF8String:kIMEBigrams[i].next];
        if (pk.length && nk.length) {
            bmap[[pk stringByAppendingFormat:@"\x1f%@", nk]] = @(kIMEBigrams[i].weight);
        }
    }
    _bigramMap = [bmap copy];

    // 手写字形模板字集：按单字词频取前 3500 个最常用字。
    // 旧写法只按词典原始顺序抓前 1200 个单字，字集被生僻字/词条顺序左右，常用字覆盖不全。
    NSMutableDictionary<NSString *, NSNumber *> *handFreq = [NSMutableDictionary dictionaryWithCapacity:4096];
    for (int i = 0; i < _builtinCount; i++) {
        if (self.builtin[i].syllables != 1) continue;
        NSString *w = [NSString stringWithUTF8String:self.builtin[i].word];
        if (w.length != 1) continue;
        NSNumber *old = handFreq[w];
        if (!old || self.builtin[i].freq > old.intValue) handFreq[w] = @(self.builtin[i].freq);
    }
    {
        NSMutableArray<NSNumber *> *idx = [NSMutableArray arrayWithCapacity:(NSUInteger)pCount];
        for (int i = 0; i < pCount; i++) [idx addObject:@(i)];
        [idx sortUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
            int fa = kIMEPhrases[a.intValue].freq, fb = kIMEPhrases[b.intValue].freq;
            if (fa > fb) return NSOrderedAscending;
            if (fa < fb) return NSOrderedDescending;
            return NSOrderedSame;
        }];
        NSMutableArray<NSString *> *pw = [NSMutableArray arrayWithCapacity:(NSUInteger)pCount];
        for (NSNumber *ix in idx) {
            const char *w = kIMEPhrases[ix.intValue].word;
            if (w && w[0]) [pw addObject:[NSString stringWithUTF8String:w]];
        }
        _phraseWordsByFreq = [pw copy];
    }

    NSArray<NSString *> *handSorted = [handFreq.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        int fa = handFreq[a].intValue, fb = handFreq[b].intValue;
        if (fa > fb) return NSOrderedAscending;
        if (fa < fb) return NSOrderedDescending;
        return [a compare:b];
    }];
    NSInteger handCap = MIN((NSInteger)handSorted.count, 3500);
    _handwritingChars = handCap > 0 ? [[handSorted subarrayWithRange:NSMakeRange(0, (NSUInteger)handCap)] copy] : @[];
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
            if (visited > 12000 || found.count >= 300) return;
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

- (int)bigramWeightFrom:(NSString *)prev to:(NSString *)next {
    if (prev.length == 0 || next.length == 0) return 0;
    NSNumber *n = self.bigramMap[[prev stringByAppendingFormat:@"\x1f%@", next]];
    return n ? n.intValue : 0;
}

// 按音节实时组合高频双字/三字词组（词库缺的常用搭配，如 6474 → 你去）。
// 主流输入法做法：只保留有真实语料搭配支撑的组合，绝不把「尼好 / 你号 / 米糕卜」这类
// 随机拼字塞进候选。每个相邻字对必须能在二元搭配表里查到权重，否则直接丢掉。
- (NSArray<NSDictionary *> *)generatedPhrasesForInput:(NSString *)input limit:(NSInteger)limit {
    NSArray<NSString *> *segs = [self syllablesForInput:input];
    if (segs.count < 2 || segs.count > 3) return @[];
    BOOL t9Mode = ([input characterAtIndex:0] >= '0' && [input characterAtIndex:0] <= '9');
    NSDictionary<NSString *, NSMutableArray<NSDictionary *> *> *idx = t9Mode ? self.syllableCharsT9 : self.syllableCharsFull;
    NSInteger perSyl = (segs.count == 2) ? 10 : 5;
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
            NSString *ch = it[@"w"];
            if (ch.length != 1) continue;
            if ([it[@"f"] intValue] < 1500) continue; // 冷僻字不进实时组词
            int bw = 0;
            if (k > 0) {
                NSString *prev = [cur substringFromIndex:cur.length - 1];
                bw = [self bigramWeightFrom:prev to:ch];
                if (bw <= 0) continue; // 无语料支撑的搭配直接丢
            }
            NSUInteger oldLen = cur.length;
            [cur appendString:ch];
            double add = log([it[@"f"] doubleValue] + 1.0) + (k > 0 ? log((double)bw + 1.0) * 0.1 : 0.0);
            walk(k + 1, cur, score + add);
            [cur deleteCharactersInRange:NSMakeRange(oldLen, cur.length - oldLen)];
        }
    };
    walk(0, [NSMutableString string], 0.0);
    [all sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return [a[@"w"] compare:b[@"w"]];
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

/* 输入是否「还在往拼音上走」：能整串切成音节，或末尾停在半个音节上
   （26 键 nih → ni + h（ha 的开头），九键 644 → 64(ni) + 4（hi 的开头））。
   处于这种状态时只出中文候选，绝不塞 mgg / MGH 这类按键组合字母串。 */
/* 定位候选词对应的按键区间（必须落在音节边界上）：
   前缀词消耗开头，子串词消耗中间/尾巴（…zai gan ma 里点「干嘛」只消耗 426），
   余下按键继续留在拼写区；对不上词典拼音时（整句 / 生成词）按整串消耗。 */
- (NSRange)keyRangeForWord:(NSString *)word input:(NSString *)input {
    NSString *raw = imeNormalizeInput(input ?: @"");
    if (raw.length == 0 || word.length == 0) return NSMakeRange(NSNotFound, 0);
    BOOL t9Mode = ([raw characterAtIndex:0] >= '0' && [raw characterAtIndex:0] <= '9');
    NSString *py = [self pinyinForWord:word];
    if (py.length == 0) {
        for (IMESentenceMemory *rec in [IMEStore shared].allSentences) {
            if ([rec.text isEqualToString:word]) { py = rec.pinyin; break; }
        }
    }
    if (py.length == 0) {
        for (IMEWordMemory *rec in [IMEStore shared].allWords) {
            if ([rec.word isEqualToString:word]) { py = rec.pinyin; break; }
        }
    }
    if (py.length == 0) {
        return word.length >= 2 ? NSMakeRange(0, raw.length) : NSMakeRange(NSNotFound, 0);
    }
    NSString *flat = [[py stringByReplacingOccurrencesOfString:@"'" withString:@""]
                      stringByReplacingOccurrencesOfString:@" " withString:@""];
    NSString *key = t9Mode ? imeT9OfPinyin(flat) : flat;
    if (key.length == 0 || key.length > raw.length) return NSMakeRange(NSNotFound, 0);
    NSMutableSet<NSNumber *> *bounds = [NSMutableSet setWithObject:@0];
    NSUInteger acc = 0;
    for (NSString *syl in [self syllablesForInput:raw]) {
        acc += syl.length;
        if (acc <= raw.length) [bounds addObject:@(acc)];
    }
    [bounds addObject:@(raw.length)];
    NSRange search = NSMakeRange(0, raw.length);
    while (search.length >= key.length) {
        NSRange r = [raw rangeOfString:key options:0 range:search];
        if (r.location == NSNotFound) break;
        if ([bounds containsObject:@(r.location)] && [bounds containsObject:@(r.location + r.length)]) return r;
        NSUInteger next = r.location + 1;
        if (next > raw.length) break;
        search = NSMakeRange(next, raw.length - next);
    }
    return NSMakeRange(NSNotFound, 0);
}

- (BOOL)inputCanStillBePinyin:(NSString *)raw t9Mode:(BOOL)t9Mode {
    NSString *s0 = imeNormalizeInput(raw ?: @"");
    if (s0.length == 0) return NO;
    NSSet<NSString *> *keySet = t9Mode ? [NSSet setWithArray:[self.displayT9Syllable allKeys]]
                                       : self.displayFullKeys;
    if (keySet.count == 0) return NO;
    NSUInteger maxKeyLen = 0;
    for (NSString *k in keySet) {
        if (k.length > maxKeyLen) maxKeyLen = k.length;
    }
    if (maxKeyLen == 0) return NO;
    NSUInteger n = s0.length;
    NSMutableDictionary<NSNumber *, NSNumber *> *memo = [NSMutableDictionary dictionary];
    __block BOOL (^can)(NSUInteger);
    can = ^BOOL(NSUInteger pos) {
        NSNumber *mv = memo[@(pos)];
        if (mv) return mv.boolValue;
        BOOL res = NO;
        if (pos >= n) {
            res = YES;
        } else {
            // 末尾停在半个音节：剩余串是某个音节键的真前缀
            NSString *rest = [s0 substringFromIndex:pos];
            if (rest.length >= 1 && rest.length <= maxKeyLen) {
                for (NSString *k in keySet) {
                    if (k.length > rest.length && [k hasPrefix:rest]) { res = YES; break; }
                }
            }
            if (!res) {
                for (NSUInteger L = 1; L <= maxKeyLen && pos + L <= n; L++) {
                    NSString *seg = [s0 substringWithRange:NSMakeRange(pos, L)];
                    if (![keySet containsObject:seg]) continue;
                    if (can(pos + L)) { res = YES; break; }
                }
            }
        }
        memo[@(pos)] = @(res);
        return res;
    };
    return can(0);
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

/* 顶栏「双拼连写」回显：整串音节完整覆盖时把读音连成一个字母串
   （26 键 woxiangnile → woxiangnile，九键 966426453 → woxiangnile）；
   覆盖不全时只回显已解析出的拼音字母，任何情况下都不把按键数字甩给用户。 */
- (NSString *)pinyinJoinedForInput:(NSString *)input
                                t9:(BOOL)t9Mode
                   preferredPinyin:(NSString *)preferred {
    NSString *raw = imeNormalizeInput(input ?: @"");
    if (raw.length == 0) return @"";
    if (preferred.length) {
        NSString *flat = [[preferred stringByReplacingOccurrencesOfString:@"'" withString:@""]
                          stringByReplacingOccurrencesOfString:@" " withString:@""];
        BOOL match = t9Mode ? [imeT9OfPinyin(flat) isEqualToString:raw]
                            : [imeNormalizeInput(flat) isEqualToString:raw];
        if (match) return flat;
    }
    NSArray<NSString *> *segs = [self displaySyllablesForInput:raw t9Mode:t9Mode];
    if (segs.count) {
        NSMutableString *out = [NSMutableString string];
        for (NSString *seg in segs) {
            NSString *py = t9Mode ? self.displayT9Syllable[seg] : seg;
            if (py.length == 0) return [out copy] ?: @"";
            [out appendString:py];
        }
        if (out.length) return [out copy];
    }
    NSMutableString *out = [NSMutableString string];
    NSUInteger pos = 0;
    while (pos < raw.length) {
        BOOL found = NO;
        for (NSUInteger L = MIN((NSUInteger)6, raw.length - pos); L >= (t9Mode ? 2 : 1); L--) {
            NSString *seg = [raw substringWithRange:NSMakeRange(pos, L)];
            NSString *py = nil;
            if (t9Mode) {
                py = self.displayT9Syllable[seg];
            } else if ([self.displayFullKeys containsObject:seg]) {
                py = seg;
            }
            if (py.length == 0) continue;
            [out appendString:py];
            pos += L;
            found = YES;
            break;
        }
        if (!found) break;
    }
    // 末尾还有半截音节（九键 644 = 64(ni) + 4 未定）：用当前候选词的字母补上，
    // 九键打 644、候选第一是「你好」→ 顶栏显示 nih；26 键本来就是字母，直接补
    if (pos < raw.length && preferred.length) {
        NSString *flat = [[preferred stringByReplacingOccurrencesOfString:@"'" withString:@""]
                          stringByReplacingOccurrencesOfString:@" " withString:@""];
        NSString *pkey = t9Mode ? imeT9OfPinyin(flat) : flat;
        if (pkey.length >= raw.length &&
            [[pkey substringToIndex:raw.length] isEqualToString:raw]) {
            [out appendString:[flat substringWithRange:NSMakeRange(pos, raw.length - pos)]];
        }
    }
    return [out copy] ?: @"";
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
    // 前缀词组必须落在音节边界上：主流输入法在音节图上取词，
    // 不允许把 xia 当成 xian 的前缀、或把半个音节当成一个词。
    NSMutableSet<NSNumber *> *bounds = [NSMutableSet setWithObject:@0];
    NSUInteger acc = 0;
    for (NSString *syl in [self syllablesForInput:raw]) {
        acc += syl.length;
        if (acc <= inLen) [bounds addObject:@(acc)];
    }
    NSMutableArray<NSDictionary *> *items = [NSMutableArray arrayWithCapacity:64];

    for (int i = 0; i < self.builtinCount; i++) {
        IMEBuiltinItem it = self.builtin[i];
        const char *k = t9Mode ? it.t9 : it.full;
        size_t kl = strlen(k);
        if (kl == 0 || kl >= inLen) continue;
        if (![bounds containsObject:@(kl)]) continue;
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

/* 任意位置子串候选（主流输入法「音节图 + 词图」里的中间词边）：
   匹配起点和终点必须都落在音节边界上，绝不允许从 xiang 中间抠出 xian 当西安、
   或从「吃饭了吗」尾巴抠出 le(53) 当候选。单音节输入直接不出子串词，只走同音字。
   多字词排在单字之前，单字最多带 8 个同音字，避免候选栏被同音字刷屏。 */
- (NSArray<NSDictionary *> *)substringCandidatesForInput:(NSString *)input
                                                   t9Mode:(BOOL)t9Mode
                                                    limit:(NSInteger)limit {
    NSString *raw = imeNormalizeInput(input ?: @"");
    const char *inC = raw.UTF8String;
    size_t inLen = strlen(inC);
    if (inLen < 3 || limit <= 0) return @[];
    NSArray<NSString *> *segs = [self syllablesForInput:raw];
    if (segs.count < 2) return @[];
    NSMutableSet<NSNumber *> *bounds = [NSMutableSet setWithObject:@0];
    NSUInteger acc = 0;
    for (NSString *syl in segs) {
        acc += syl.length;
        if (acc <= inLen) [bounds addObject:@(acc)];
    }
    if (![bounds containsObject:@(inLen)]) return @[];

    NSMutableArray<NSDictionary *> *multi = [NSMutableArray arrayWithCapacity:120];
    NSMutableArray<NSDictionary *> *single = [NSMutableArray arrayWithCapacity:120];
    for (int i = 0; i < self.builtinCount; i++) {
        IMEBuiltinItem it = self.builtin[i];
        const char *k = t9Mode ? it.t9 : it.full;
        size_t kl = strlen(k);
        if (kl == 0 || kl > inLen) continue;
        NSUInteger hitPos = NSNotFound;
        for (size_t st = 0; st + kl <= inLen; st++) {
            if (![bounds containsObject:@(st)] || ![bounds containsObject:@(st + kl)]) continue;
            if (memcmp(inC + st, k, kl) == 0) { hitPos = st; break; }
        }
        if (hitPos == NSNotFound) continue;
        NSString *w = [NSString stringWithUTF8String:it.word];
        NSUInteger cl = w.length;
        if (cl == 0) continue;
        if (cl == 1 && it.freq < 3000) continue;
        if (cl >= 2 && it.freq < 500) continue;
        NSInteger spanSyl = 0;
        for (size_t b = hitPos + 1; b <= hitPos + kl; b++) {
            if ([bounds containsObject:@(b)]) spanSyl++;
        }
        double score = 1260000000.0 + MIN((double)cl, 3.0) * 10000000.0
                     + (double)spanSyl * 6000000.0
                     - (double)hitPos * 400000.0
                     + log((double)it.freq + 1.0) * 300.0;
        if (cl >= 2) [multi addObject:@{@"w": w, @"s": @(score)}];
        else [single addObject:@{@"w": w, @"s": @(score)}];
    }
    NSComparator byScore = ^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return [a[@"w"] compare:b[@"w"]];
    };
    [multi sortUsingComparator:byScore];
    [single sortUsingComparator:byScore];
    NSMutableArray<NSDictionary *> *out = [NSMutableArray arrayWithCapacity:(NSUInteger)limit];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSInteger singleCap = MIN((NSInteger)8, limit);
    NSInteger multiCap = MAX((NSInteger)2, (NSInteger)limit - singleCap);
    for (NSDictionary *it in multi) {
        if ([seen containsObject:it[@"w"]]) continue;
        [seen addObject:it[@"w"]];
        [out addObject:it];
        if ((NSInteger)out.count >= multiCap) break;
    }
    for (NSDictionary *it in single) {
        if ([seen containsObject:it[@"w"]]) continue;
        [seen addObject:it[@"w"]];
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
    // 内置短语按词频从高到低（启动时预排序一次，这里 O(1) 取用）
    for (NSString *w in self.phraseWordsByFreq) {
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

    // 0) 个人整句记忆：用户选过的整句话，下次同样拼音/九键数字直接置顶（最高优先级）
    for (IMESentenceMemory *rec in [IMEStore shared].allSentences) {
        if (rec.text.length == 0) continue;
        NSString *key = t9Mode ? (rec.t9.length ? rec.t9 : imeT9OfPinyin(rec.pinyin))
                               : rec.pinyin;
        const char *keyC = key.UTF8String;
        if (!keyC || strlen(keyC) == 0) continue;
        int level = imeMatchLevel(keyC, "", inC);
        if (level == 0) continue;
        // 整句记忆只有整串命中才置顶；只是前缀命中的记忆压到完整单字（1.5e9）之下，
        // 绝不能因为以前打过一句话，就把「你 / 我」这些单字和常用词挤出候选栏
        if (level == 1) continue;
        // 选过的整句：整串命中 2.35e9 稳居第一；重新打到一半（前缀命中）也给 2.10e9，
        // 压在整句解码 1.85e9 与前缀词组 1.8e9 之上，边打边回忆也能直接点回原句
        double score = (level == 3 ? 2350000000.0 : 2100000000.0)
                     + (double)MIN(rec.seq, (NSInteger)1000000)
                     + (double)MIN(rec.hits, (NSInteger)100) * 0.5;
        NSMutableDictionary *mi = [@{@"w": rec.text, @"s": @(score),
                                     @"exact": @(level == 3 ? 1 : 0),
                                     @"whole": @(level == 3 ? 1 : 0)} mutableCopy];
        if (level == 2) mi[@"prefix"] = @1; // 边打边回忆：前缀命中也要留在候选栏
        [items addObject:[mi copy]];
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

    // 1) 个人选词记忆：只要命中输入，一律排到所有内置候选之前，最近选的排最前
    //    （选过的字 / 词组 / 整句都用用户真实按下的键匹配，多音字也不会记错）
    for (IMEWordMemory *rec in [IMEStore shared].allWords) {
        NSString *py = rec.pinyin.length ? rec.pinyin : [self pinyinForWord:rec.word];
        if (py.length == 0) continue;
        NSMutableString *initials = [NSMutableString string];
        for (NSString *syl in [py componentsSeparatedByString:@"'"]) {
            if (syl.length) [initials appendFormat:@"%C", [syl characterAtIndex:0]];
        }
        int level = 0;
        if (t9Mode) {
            NSString *t9k = rec.t9.length ? rec.t9 : imeT9OfPinyin(py);
            level = imeMatchT9Level(t9k.UTF8String, inC);
            if (level == 0) {
                // 兜底：以前在 26 键下记的选词，用词库拼音折算九键再比一次
                NSString *canon = [self pinyinForWord:rec.word];
                if (canon.length) {
                    level = imeMatchT9Level(imeT9OfPinyin(canon).UTF8String, inC);
                }
            }
        } else {
            NSString *flat = [py stringByReplacingOccurrencesOfString:@"'" withString:@""];
            level = imeMatchLevel(flat.UTF8String, initials.UTF8String, inC);
            if (level == 0) {
                NSString *canon = [self pinyinForWord:rec.word];
                if (canon.length) {
                    NSString *cf = [canon stringByReplacingOccurrencesOfString:@"'" withString:@""];
                    level = imeMatchLevel(cf.UTF8String, initials.UTF8String, inC);
                }
            }
        }
        if (level == 0) continue;
        // 选词记忆：整串精确命中直接置顶（严格高于整句解码 1.85e9 与单字 1.55e9）；
        // 前缀命中压到完整单字之下；只对首字母的命中沉底，
        // 避免「以前选过 哪些/你们」把输入 ni 时的 你/呢/泥 全挤没
        double score;
        if (level == 3) score = 2450000000.0 + (double)MIN(rec.seq, (NSInteger)1000000)
                               + (double)MIN(rec.hits, (NSInteger)50) * 0.5;
        else if (level == 2) score = 2150000000.0 + (double)MIN(rec.seq, (NSInteger)1000000) * 0.001
                                     + (double)MIN(rec.hits, (NSInteger)50) * 0.01;
        else score = 300000000.0;
        NSMutableDictionary *wi = [@{@"w": rec.word, @"s": @(score),
                                     @"exact": @(level == 3 ? 1 : 0),
                                     @"whole": @(level == 3 ? 1 : 0)} mutableCopy];
        if (level == 2) wi[@"prefix"] = @1;
        [items addObject:[wi copy]];
    }

    NSArray<NSString *> *inputSegs = [self syllablesForInput:input];
    NSInteger segCount = (NSInteger)inputSegs.count;
    BOOL completeSyllable = t9Mode ? (self.displayT9Syllable[input] != nil)
                                   : [self.displayFullKeys containsObject:input];

    // 2) 内置词库：按主流输入法的「音节图 + 词图」分层打分
    //    ① 整串精确命中：单音节同音字（53 → 了/可/乐，9264 → 王/往/杨/阳）优先于歧义切词（哑谜/米糕/溺死）
    //    ② 未打完的音节/词组补全：整档低于任何完整命中，整个音节已输完时不再拿更长的词当补全
    //    ③ 首字母简拼：只做保底
    int n = kIMELexiconCount;
    for (int i = 0; i < self.builtinCount; i++) {
        IMEBuiltinItem it = self.builtin[i];
        int level = t9Mode ? imeMatchT9Level(it.t9, inC) : imeMatchLevel(it.full, it.initials, inC);
        if (level == 0) continue;
        // 音节输完也保留联想补全（ni → 你好 / 你呢），只是排在单字之后
        double lf = log((double)it.freq + 1.0);
        BOOL phrase = (i >= n);
        // 短语库词频封顶：短语再常用也不该拿虚拟高词频把真实词挤下去
        if (phrase) lf = log((double)MIN(it.freq, 20000) + 1.0);
        double score = 0;
        if (level == 3) {
            if (it.syllables == 1 && it.word[0] != '\0') {
                score = (t9Mode ? 1550000000.0 : 1500000000.0) + lf * 100000.0;
            } else {
                BOOL canonicalSplit = (it.syllables == segCount);
                if (!canonicalSplit) {
                    // 切分对不上整串的多音节词（26 键 xian 的「西安 / 西岸」、九键 64426 的「米糕 / 哑谜」）
                    // 一律压在同音单字之后，先让 你 / 先 / 现 / 线 这些单字出头
                    score = (t9Mode ? 1120000000.0 : 1340000000.0) + lf * 100000.0;
                } else {
                    // 整串精确命中且音节对齐：词组排在单字补全之上，六键九键与 26 键一个标准，
                    // 不再看词频高低把常见词（你好 725 / 学校 17020）踢到同音字后面
                    score = 1500000000.0 + lf * 1500000.0 + it.syllables * 2000000.0
                          + (phrase ? 1000000.0 : 0.0);
                }
            }
            if (phrase && it.syllables > 1) hasExactWholePhrase = YES;
        } else if (level == 2) {
            double kl = t9Mode ? (double)strlen(it.t9) : (double)strlen(it.full);
            double cover = MIN(1.0, kl / (double)MAX((size_t)1, inLen));
            // 半拼（nih / 644）：联想词提到单字之上，你好 / 你呢 / 你会 直接排第一；
            // 整音节已输完（ni）：单字仍是第一档，联想词跟在后面
            double base = completeSyllable ? 960000000.0 : 1250000000.0;
            // 补全长度惩罚：离整词越近越靠前（nih → 你好 / 你呢 在前，你好，吃饭了吗 这种长句沉底）
            double extra = MAX(0.0, kl - (double)inLen);
            score = base + cover * 120000000.0 + lf * 10000.0
                  + it.syllables * 1000000.0 - extra * 10000000.0
                  + (phrase ? 12000000.0 : 0.0);
        } else {
            score = 90000000.0 + lf * 10000.0 + it.syllables * 10000.0;
        }
        NSMutableDictionary *bi = [@{@"w": [NSString stringWithUTF8String:it.word], @"s": @(score), @"exact": @(level == 3 ? 1 : 0), @"whole": @(level == 3 ? 1 : 0)} mutableCopy];
        if (level == 2) bi[@"prefix"] = @1;
        [items addObject:[bi copy]];
    }

    // 2.4) 英文字母候选：九键数字串（77 → QQ / qq / PP…）或拼不成拼音的字母串（qq → QQ / qq）
    //      拼音能完整切分时排在中文之后；切不出拼音（纯字母缩写）时直接排最前
    BOOL inputParsedAsPinyin = ([self displaySyllablesForInput:input t9Mode:t9Mode].count > 0);
    // 只要用户还在拼拼音（含末尾半个音节，如 nih / 644），就一位字母候选都不出：
    // mgg / MGH / mgh 这种按键组合字母串只在输入根本拼不成拼音时（77 → QQ、qq）才出现
    BOOL stillPinyin = [self inputCanStillBePinyin:input t9Mode:t9Mode];
    NSArray<NSString *> *latinCands = stillPinyin ? @[]
        : (t9Mode ? [self latinCandidatesForT9Digits:input limit:12]
                  : [self latinCandidatesForLetterInput:input limit:4]);
    if (latinCands.count) {
        double base = inputParsedAsPinyin ? 1320000000.0 : 1660000000.0;
        NSInteger li = 0;
        for (NSString *lw in latinCands) {
            [items addObject:@{@"w": lw, @"s": @(base - (double)li * 1000.0), @"exact": @1}];
            li++;
        }
    }

    // 2.45) 半拼补字：末尾音节还没打完（九键 644 = ni + 半个音、26 键 nih = ni + h），
    //       先把最后一个完整音节的同音字顶上来（644 → 你 / 呢 / 泥），候选栏不再空着
    if (stillPinyin && !inputParsedAsPinyin) {
        NSUInteger bestLen = 0;
        for (NSUInteger L = input.length; L >= (t9Mode ? 2u : 1u); L--) {
            NSString *pre = [input substringToIndex:L];
            if ([self displaySyllablesForInput:pre t9Mode:t9Mode].count) { bestLen = L; break; }
        }
        if (bestLen > 0) {
            NSArray<NSString *> *segs = [self displaySyllablesForInput:[input substringToIndex:bestLen] t9Mode:t9Mode];
            NSString *lastKey = segs.lastObject;
            NSString *py = t9Mode ? (self.displayT9Syllable[lastKey] ?: @"") : lastKey;
            if (py.length) {
                NSArray<NSString *> *chars = [self charactersForPinyin:py limit:10];
                NSInteger ci = 0;
                for (NSString *ch in chars) {
                    [items addObject:@{@"w": ch, @"s": @(1120000000.0 - (double)ci * 1000.0), @"exact": @0}];
                    ci++;
                }
            }
        }
    }

    // 2.5) 音节实时组词：只保留有二元搭配语料支撑的组合，放在完整词之后
    if (segCount == 2 || segCount == 3) {
        NSArray<NSDictionary *> *gen = [self generatedPhrasesForInput:input limit:8];
        NSInteger gj = 0;
        for (NSDictionary *it in gen) {
            double combined = [it[@"s"] doubleValue];
            double score = 1420000000.0 + combined * 10000.0 - (double)gj * 100000.0;
            [items addObject:@{@"w": it[@"w"], @"s": @(score), @"exact": @1}];
            gj++;
        }
    }

    // 3) 整句解码：至少 4 个音节才出整句（3 音节以内候选栏词组已够，避免「你奇案」这类硬拼句）
    if (segCount >= 3) {
        NSArray<NSString *> *combo = [self sentenceCandidatesForInput:input t9Mode:t9Mode limit:3];
        NSInteger r = 0;
        for (NSString *w in combo) {
            if (w.length == 0) continue;
            double score = 1850000000.0 - (double)r * 100000.0;
            [items addObject:@{@"w": w, @"s": @(score), @"exact": @1, @"combo": @1}];
            r++;
        }
    }

    // 3.5) 前缀词组：整句没完整命中且至少 3 音节，先给可上屏的词组（音节边界对齐）
    if (!hasExactWholePhrase && segCount >= 3) {
        NSArray<NSDictionary *> *chunks = [self leadingPhraseCandidatesForInput:input limit:16];
        for (NSDictionary *ch in chunks) {
            double score = 1800000000.0 + [ch[@"s"] doubleValue];
            [items addObject:@{@"w": ch[@"w"], @"s": @(score), @"exact": @1, @"whole": @1}];
        }
    }

    // 3.6) 音节对齐的子串候选：至少 2 音节；单音节输入只出同音字，绝不做跨词乱切
    if (segCount >= 2) {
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
        // 整句（combo）既进上方整句栏，也留在候选栏第一位，点一下整句直接上屏；
        // 候选栏其余位置保留 1~3 字词组与整串精确命中的长词
        BOOL isPrefixWord = [it[@"prefix"] boolValue];
        if (isPrefixWord && w.length > 8) continue;
        if (w.length > 3 && ![it[@"whole"] boolValue] && ![it[@"combo"] boolValue] && !isPrefixWord) continue;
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
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *it in items) {
        NSString *w = it[@"w"];
        if (w.length < 3) continue;
        // 整句栏只收中文成句：英文缩写 / 字母串（MGG / mgg）一律不进这一行
        BOOL asciiOnly = YES;
        for (NSUInteger i = 0; i < w.length && asciiOnly; i++) {
            unichar c = [w characterAtIndex:i];
            if (c > 0x7f) asciiOnly = NO;
        }
        if (asciiOnly) continue;
        if (![it[@"exact"] boolValue]) continue; // 整句栏只收整串命中，不混入更长的补全词
        if ([seen containsObject:w]) continue;
        [seen addObject:w];
        [out addObject:w];
        if ((NSInteger)out.count >= limit) break;
    }
    return out;
}

- (NSArray<NSString *> *)sentenceCandidatesForInput:(NSString *)input t9Mode:(BOOL)t9Mode limit:(NSInteger)limit {
    const char *inC = input.UTF8String;
    size_t n = strlen(inC);
    if (n == 0 || limit <= 0) return @[];
    // 整句解码：至少 3 个音节就出整句（woxiangni → 我想你），2 音节内交给候选栏词组
    if ([self syllablesForInput:input].count < 3) return @[];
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
        // 单字每位置只留最常用 1 个（了 之后直接砍掉 乐/勒/仂/叻 这类凑整句的生僻字），多字词留 2 个
        if (singles.count > 1) [singles removeObjectsInRange:NSMakeRange(1, singles.count - 1)];
        if (multis.count > 2) [multis removeObjectsInRange:NSMakeRange(2, multis.count - 2)];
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
    __block void (^dfs)(size_t, NSMutableString *, double, NSInteger, NSString *);
    dfs = ^(size_t pos, NSMutableString *cur, double score, NSInteger segs, NSString *lastChar) {
        IMEEngine *ss = ws;
        if (!ss) return;
        if (visited > 20000 || found.count > 120) return;
        visited++;
        if (pos >= n) {
            if (cur.length > 0) [found addObject:@{@"w": [cur copy], @"s": @(score)}];
            return;
        }
        if (segs >= 16) return;
        for (NSNumber *num in matches[pos]) {
            IMEBuiltinItem it = ss.builtin[num.intValue];
            const char *key = t9Mode ? it.t9 : it.full;
            size_t kl = strlen(key);
            if (kl == 0) continue;
            NSString *part = [NSString stringWithUTF8String:it.word];
            if (part.length == 0) continue;
            // 多字词给正分，单字重罚（只用最常用字）；相邻字再按二元搭配加减，杜绝生僻尾字凑整句
            double add = log((double)it.freq + 1.0)
                       + (part.length >= 2 ? (10.0 + (double)part.length * 2.0) : -10.0);
            if (lastChar.length) {
                int bw = [ss bigramWeightFrom:lastChar to:[part substringToIndex:1]];
                add += (bw > 0 ? 2.5 : -4.0);
            }
            NSUInteger oldLen = cur.length;
            [cur appendString:part];
            dfs(pos + kl, cur, score + add, segs + 1, [part substringFromIndex:part.length - 1]);
            [cur deleteCharactersInRange:NSMakeRange(oldLen, cur.length - oldLen)];
        }
    };
    dfs(0, [NSMutableString string], 0.0, 0, @"");
    [found sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        double sa = [a[@"s"] doubleValue], sb = [b[@"s"] doubleValue];
        if (sa > sb) return NSOrderedAscending;
        if (sa < sb) return NSOrderedDescending;
        return [a[@"w"] compare:b[@"w"]];
    }];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    if (found.count == 0) return out;
    double best = [found[0][@"s"] doubleValue];
    for (NSDictionary *d in found) {
        if ([d[@"s"] doubleValue] < best - 6.0) break; // 明显更差的拼句直接砍掉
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

static BOOL imeAllDigits(NSString *s) {
    if (s.length == 0) return NO;
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c < '0' || c > '9') return NO;
    }
    return YES;
}

/* 把真实按键还原成拼音字母：九键数字串按音节 DP 反查，26 键本来就是字母 */
- (NSString *)pinyinFromKey:(NSString *)key t9Mode:(BOOL)t9Mode {
    NSString *k = imeNormalizeInput(key ?: @"");
    if (k.length == 0) return @"";
    if (!t9Mode) return k;
    NSArray<NSString *> *segs = [self displaySyllablesForInput:k t9Mode:YES];
    if (segs.count == 0) return @"";
    NSMutableString *out = [NSMutableString string];
    NSUInteger total = 0;
    for (NSString *seg in segs) {
        NSString *py = self.displayT9Syllable[seg];
        if (py.length == 0) return @"";
        [out appendString:py];
        total += seg.length;
    }
    if (total != k.length) return @"";
    return [out copy];
}

- (void)learnSelection:(NSString *)word forKey:(NSString *)key t9Mode:(BOOL)t9Mode {
    if (word.length == 0) return;
    NSString *k = imeNormalizeInput(key ?: @"");
    BOOL digits = imeAllDigits(k);
    if (t9Mode || digits) {
        NSString *t9 = digits ? k : imeT9OfPinyin(k);
        NSString *py = [self pinyinFromKey:t9 t9Mode:YES];
        if (py.length == 0) {
            NSString *canon = [self pinyinForWord:word];
            py = [canon stringByReplacingOccurrencesOfString:@"'" withString:@""];
        }
        if (py.length == 0) py = k;
        if (t9.length == 0) t9 = imeT9OfPinyin(py);
        [[IMEStore shared] recordWord:word pinyin:py ?: @"" t9:t9 ?: @""];
        return;
    }
    // 26 键：用户敲的字母就是这次选词的键，原样记住
    NSString *py = k.length ? k : [[self pinyinForWord:word] stringByReplacingOccurrencesOfString:@"'" withString:@""];
    NSString *t9 = py.length ? imeT9OfPinyin(py) : @"";
    [[IMEStore shared] recordWord:word pinyin:py ?: @"" t9:t9 ?: @""];
}

- (void)learnSentence:(NSString *)text forKey:(NSString *)key t9Mode:(BOOL)t9Mode {
    if (text.length < 2) return;
    NSString *k = imeNormalizeInput(key ?: @"");
    if (k.length == 0) {
        [self learnSentence:text pinyin:nil t9:nil];
        return;
    }
    BOOL digits = imeAllDigits(k);
    if (t9Mode || digits) {
        NSString *t9 = digits ? k : imeT9OfPinyin(k);
        NSString *py = [self pinyinFromKey:t9 t9Mode:YES];
        if (py.length == 0) {
            NSString *a = nil, *b = nil;
            [self sentencePinyinForChinese:text pinyin:&a t9:&b];
            py = a ?: @"";
        }
        if (t9.length == 0) t9 = imeT9OfPinyin(py);
        [[IMEStore shared] recordSentence:text pinyin:py t9:t9];
        return;
    }
    NSString *py = k;
    [[IMEStore shared] recordSentence:text pinyin:py t9:imeT9OfPinyin(py)];
}

- (void)learnSelection:(NSString *)word forInput:(NSString *)input {
    if (word.length == 0) return;
    NSString *k0 = imeNormalizeInput(input ?: @"");
    if (k0.length) {
        [self learnSelection:word forKey:k0 t9Mode:imeAllDigits(k0)];
        return;
    }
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

- (NSArray<NSString *> *)latinCandidatesForT9Digits:(NSString *)digits limit:(NSInteger)limit {
    if (digits.length == 0 || limit <= 0) return @[];
    for (NSUInteger i = 0; i < digits.length; i++) {
        unichar c = [digits characterAtIndex:i];
        if (c < '2' || c > '9') return @[];
    }
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:(NSUInteger)limit];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    // 常见字母词优先（77 → QQ/qq、99 → WX/wx、65 → OK/ok…）
    for (NSString *tok in imeLatinTokenList()) {
        NSMutableString *t9 = [NSMutableString string];
        for (NSUInteger i = 0; i < tok.length; i++) {
            char d = imeT9LetterToDigit((char)[tok characterAtIndex:i]);
            if (!d) { [t9 setString:@""]; break; }
            [t9 appendFormat:@"%c", d];
        }
        if (![t9 isEqualToString:digits]) continue;
        for (NSString *v in @[tok.uppercaseString, tok]) {
            if ([seen containsObject:v]) continue;
            [seen addObject:v];
            [out addObject:v];
            if ((NSInteger)out.count >= limit) return out;
        }
    }
    // 2~3 位纯数字：把能组成的字母串都摊开（先同键重复，再按字母序），点一下就能上屏字母
    if (digits.length >= 2 && digits.length <= 3) {
        NSMutableArray<NSString *> *legs = [NSMutableArray array];
        for (NSUInteger i = 0; i < digits.length; i++) {
            [legs addObject:[NSString stringWithUTF8String:imeT9LettersOf((char)[digits characterAtIndex:i])]];
        }
        NSMutableArray<NSString *> *combos = [NSMutableArray arrayWithObject:@""];
        for (NSString *leg in legs) {
            NSMutableArray<NSString *> *next = [NSMutableArray array];
            for (NSString *pre in combos) {
                for (NSUInteger k = 0; k < leg.length; k++) {
                    unichar ch = [leg characterAtIndex:k];
                    [next addObject:[pre stringByAppendingFormat:@"%C", ch]];
                }
            }
            combos = next;
        }
        [combos sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
            // 同字母重复（qq / pp / rr / ss）排前，其余字母序
            BOOL ra = (a.length >= 2 && [[a substringToIndex:1] isEqualToString:[a substringWithRange:NSMakeRange(1, 1)]]);
            BOOL rb = (b.length >= 2 && [[b substringToIndex:1] isEqualToString:[b substringWithRange:NSMakeRange(1, 1)]]);
            if (ra != rb) return ra ? NSOrderedAscending : NSOrderedDescending;
            return [a compare:b];
        }];
        for (NSString *c in combos) {
            for (NSString *v in @[c.uppercaseString, c]) {
                if ([seen containsObject:v]) continue;
                [seen addObject:v];
                [out addObject:v];
                if ((NSInteger)out.count >= limit) return out;
            }
        }
    }
    return out;
}

- (NSArray<NSString *> *)latinCandidatesForLetterInput:(NSString *)raw limit:(NSInteger)limit {
    NSString *s = imeNormalizeInput(raw ?: @"");
    if (s.length == 0 || limit <= 0) return @[];
    for (NSUInteger i = 0; i < s.length; i++) {
        unichar c = [s characterAtIndex:i];
        if (c < 'a' || c > 'z') return @[];
    }
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithObject:s.uppercaseString];
    [out addObject:s];
    NSString *cap = [s stringByReplacingCharactersInRange:NSMakeRange(0, 1)
                                              withString:[[s substringToIndex:1] uppercaseString]];
    if (cap.length && ![out containsObject:cap]) [out addObject:cap];
    if ((NSInteger)out.count > limit) [out removeObjectsInRange:NSMakeRange((NSUInteger)limit, (NSUInteger)out.count - (NSUInteger)limit)];
    return out;
}

@end
