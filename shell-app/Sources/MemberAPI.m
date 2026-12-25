//
//  MemberAPI.m
//

#import "MemberAPI.h"

NSString * const kMemberDidChangeNotification = @"kMemberDidChangeNotification";

static NSString * const kTokenKey = @"shell.member.token";
static NSString * const kUserKey  = @"shell.member.username";
static NSString * const kCookieName = @"ipa_member_sess";

@implementation MemberProfile
- (instancetype)init {
    if ((self = [super init])) {
        _capabilityNames = @[];
        _allowedPlugins = @[];
        _levelName = @"未登录";
        _expireText = @"—";
    }
    return self;
}
@end

@interface MemberAPI ()
@property (nonatomic, copy, readwrite) NSString *token;
@property (nonatomic, copy, readwrite) NSString *lastUsername;
@property (nonatomic, strong) MemberProfile *profile;
@end

@implementation MemberAPI

+ (instancetype)shared {
    static MemberAPI *m = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ m = [[MemberAPI alloc] init]; });
    return m;
}

- (instancetype)init {
    if ((self = [super init])) {
        _server = @"https://ipa.shengka.net";
        _profile = [[MemberProfile alloc] init];
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        _token = [ud stringForKey:kTokenKey] ?: @"";
        _lastUsername = [ud stringForKey:kUserKey] ?: @"";
        _profile.loggedIn = _token.length > 0;
        _profile.username = _lastUsername;
    }
    return self;
}

#pragma mark - 套餐规则

+ (NSArray<NSString *> *)allowedKeysForLevel:(NSInteger)level {
    /* 以服务端 /api/plugin/apps 下发的 allowed_plugins 为准；这里是断网兜底：
       普通会员(0)=基础三件；VIP(1)=六件+授权码；SVIP/超级至尊(>=2)=全部八件 */
    if (level <= 0) return @[@"verify", @"adblock", @"swipeback"];
    if (level == 1) return @[@"verify", @"adblock", @"swipeback", @"anticrash", @"applock", @"antidebug"];
    return @[@"verify", @"adblock", @"swipeback", @"anticrash", @"applock", @"antidebug", @"authguard", @"brandkit"];
}

+ (NSString *)planTitleForLevel:(NSInteger)level {
    switch (level) {
        case 0: return @"免费版";
        case 1: return @"VIP 会员";
        case 2: return @"SVIP 会员";
        default: return @"超级会员";
    }
}

- (BOOL)isPluginAllowed:(NSString *)pluginKey {
    if (!self.profile.loggedIn) return NO;   /* 任何已登录用户（含免费注册）都能添加插件 */
    NSArray *srv = self.profile.allowedPlugins;
    if ([srv isKindOfClass:[NSArray class]] && srv.count > 0) return [srv containsObject:pluginKey];
    return [[MemberAPI allowedKeysForLevel:self.profile.level] containsObject:pluginKey];
}

#pragma mark - 内部请求

- (void)postPath:(NSString *)path
            body:(NSDictionary *)body
      completion:(void (^)(NSInteger status, NSDictionary *json, NSString *setCookie, NSError *err))completion {
    NSString *base = [self.server stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    NSURL *url = [NSURL URLWithString:[base stringByAppendingString:path]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    req.HTTPMethod = @"POST";
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    if (self.token.length) [req setValue:[NSString stringWithFormat:@"%@=%@", kCookieName, self.token] forHTTPHeaderField:@"Cookie"];
    req.HTTPBody = [NSJSONSerialization dataWithJSONObject:body ?: @{} options:0 error:nil];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)resp statusCode];
        NSString *setCookie = [[(NSHTTPURLResponse *)resp allHeaderFields] objectForKey:@"Set-Cookie"];
        NSDictionary *json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![json isKindOfClass:[NSDictionary class]]) json = nil;
        dispatch_async(dispatch_get_main_queue(), ^{ completion(status, json, setCookie, error); });
    }] resume];
}

- (void)getPath:(NSString *)path completion:(void (^)(NSInteger status, NSDictionary *json, NSError *err))completion {
    NSString *base = [self.server stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/"]];
    NSURL *url = [NSURL URLWithString:[base stringByAppendingString:path]];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:15];
    if (self.token.length) [req setValue:[NSString stringWithFormat:@"%@=%@", kCookieName, self.token] forHTTPHeaderField:@"Cookie"];
    [[[NSURLSession sharedSession] dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *resp, NSError *error) {
        NSInteger status = [(NSHTTPURLResponse *)resp statusCode];
        NSDictionary *json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![json isKindOfClass:[NSDictionary class]]) json = nil;
        dispatch_async(dispatch_get_main_queue(), ^{ completion(status, json, error); });
    }] resume];
}

- (void)captureTokenFromSetCookie:(NSString *)setCookie {
    if (![setCookie isKindOfClass:[NSString class]]) return;
    NSString *first = [[setCookie componentsSeparatedByString:@";"] firstObject] ?: @"";
    NSString *prefix = [kCookieName stringByAppendingString:@"="];
    if ([first hasPrefix:prefix]) {
        self.token = [first substringFromIndex:prefix.length];
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setObject:self.token forKey:kTokenKey];
        [ud synchronize];
    }
}

- (void)applyMemberJson:(NSDictionary *)m {
    if (![m isKindOfClass:[NSDictionary class]]) return;
    MemberProfile *p = self.profile;
    p.loggedIn = YES;
    p.mid = [NSString stringWithFormat:@"%@", m[@"id"] ?: @""];
    p.username = [NSString stringWithFormat:@"%@", m[@"username"] ?: self.lastUsername];
    p.level = [m[@"level"] integerValue];
    NSDictionary *li = [m[@"level_info"] isKindOfClass:[NSDictionary class]] ? m[@"level_info"] : nil;
    p.levelName = [NSString stringWithFormat:@"%@", li[@"name"] ?: [MemberAPI planTitleForLevel:p.level]];
    long long expMs = [[m[@"expire_at"] description] longLongValue];
    p.expired = [m[@"expired"] boolValue];
    if (expMs > 0) {
        NSDate *d = [NSDate dateWithTimeIntervalSince1970:expMs / 1000.0];
        NSDateFormatter *f = [NSDateFormatter new];
        f.dateFormat = @"yyyy-MM-dd HH:mm";
        p.expireText = [f stringFromDate:d] ?: @"—";
    } else {
        p.expireText = @"永久 / 无到期";
    }
    NSMutableArray *names = [NSMutableArray array];
    id caps = m[@"capabilities"];
    if ([caps isKindOfClass:[NSArray class]]) {
        for (id c in caps) {
            if ([c isKindOfClass:[NSDictionary class]] && c[@"name"]) [names addObject:c[@"name"]];
        }
    }
    p.capabilityNames = names;
    self.lastUsername = p.username;
    [[NSUserDefaults standardUserDefaults] setObject:p.username ?: @"" forKey:kUserKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMemberDidChangeNotification object:nil];
}

#pragma mark - 对外接口

- (void)registerUser:(NSString *)username password:(NSString *)password completion:(void (^)(BOOL, NSString *))completion {
    NSString *u = [username stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (u.length < 3) { if (completion) completion(NO, @"账号至少 3 位"); return; }
    if (password.length < 6) { if (completion) completion(NO, @"密码至少 6 位"); return; }
    [self postPath:@"/api/member/register" body:@{@"username": u, @"password": password} completion:^(NSInteger status, NSDictionary *json, NSString *setCookie, NSError *err) {
        if (err) { if (completion) completion(NO, @"网络错误，请检查网络后重试"); return; }
        if ([json[@"code"] integerValue] != 0) { if (completion) completion(NO, json[@"msg"] ?: @"注册失败"); return; }
        /* 注册成功 → 自动登录 */
        [self loginUser:u password:password completion:^(BOOL ok, NSString *msg) {
            if (completion) completion(ok, ok ? @"注册并登录成功" : msg);
        }];
    }];
}

- (void)loginUser:(NSString *)username password:(NSString *)password completion:(void (^)(BOOL, NSString *))completion {
    NSString *u = [username stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (u.length == 0 || password.length == 0) { if (completion) completion(NO, @"请输入账号和密码"); return; }
    [self postPath:@"/api/member/login" body:@{@"username": u, @"password": password} completion:^(NSInteger status, NSDictionary *json, NSString *setCookie, NSError *err) {
        if (err) { if (completion) completion(NO, @"网络错误，请检查网络后重试"); return; }
        if ([json[@"code"] integerValue] != 0) { if (completion) completion(NO, json[@"msg"] ?: @"登录失败"); return; }
        [self captureTokenFromSetCookie:setCookie];
        [self applyMemberJson:json[@"data"]];
        if (self.token.length == 0) {
            /* 个别环境拿不到 Set-Cookie 时，再走一次 me 兜底确认 */
            [self refreshProfile:^(BOOL ok, NSString *msg) { if (completion) completion(ok, ok ? @"登录成功" : msg); }];
            return;
        }
        if (completion) completion(YES, @"登录成功");
    }];
}

- (void)refreshProfile:(void (^)(BOOL, NSString *))completion {
    if (self.token.length == 0) {
        self.profile.loggedIn = NO;
        [[NSNotificationCenter defaultCenter] postNotificationName:kMemberDidChangeNotification object:nil];
        if (completion) completion(NO, @"尚未登录");
        return;
    }
    [self getPath:@"/api/member/me" completion:^(NSInteger status, NSDictionary *json, NSError *err) {
        if (err) { if (completion) completion(NO, @"网络错误，请检查网络后重试"); return; }
        if (status == 401 || [json[@"code"] integerValue] == 401) {
            [self logout];
            if (completion) completion(NO, @"登录已过期，请重新登录");
            return;
        }
        if ([json[@"code"] integerValue] != 0) { if (completion) completion(NO, json[@"msg"] ?: @"获取会员信息失败"); return; }
        [self applyMemberJson:json[@"data"]];
        if (completion) completion(YES, @"已同步会员信息");
    }];
}

- (void)fetchAppsWithCompletion:(void (^)(BOOL ok, NSArray *apps, NSDictionary *extra, NSString *msg))completion {
    if (self.token.length == 0) {
        if (completion) completion(NO, nil, nil, @"请先登录会员账号");
        return;
    }
    [self getPath:@"/api/plugin/apps" completion:^(NSInteger status, NSDictionary *json, NSError *err) {
        if (err) { if (completion) completion(NO, nil, nil, @"网络错误，请检查网络后重试"); return; }
        if (status == 401 || [json[@"code"] integerValue] == 401) {
            [self logout];
            if (completion) completion(NO, nil, nil, @"登录已过期，请重新登录");
            return;
        }
        if ([json[@"code"] integerValue] != 0) {
            if (completion) completion(NO, nil, nil, json[@"msg"] ?: @"获取应用列表失败");
            return;
        }
        NSDictionary *d = [json[@"data"] isKindOfClass:[NSDictionary class]] ? json[@"data"] : @{};
        NSArray *apps = [d[@"apps"] isKindOfClass:[NSArray class]] ? d[@"apps"] : @[];
        /* 服务端按账号套餐下发可用插件清单，会员本地直接用 */
        if ([d[@"allowed_plugins"] isKindOfClass:[NSArray class]] && [(NSArray *)d[@"allowed_plugins"] count] > 0) {
            self.profile.allowedPlugins = (NSArray<NSString *> *)d[@"allowed_plugins"];
        } else {
            self.profile.allowedPlugins = [MemberAPI allowedKeysForLevel:self.profile.level];
        }
        if ([d[@"level_name"] isKindOfClass:[NSString class]] && [(NSString *)d[@"level_name"] length] > 0) {
            self.profile.levelName = (NSString *)d[@"level_name"];
        }
        if (d[@"level"] != nil) self.profile.level = [d[@"level"] integerValue];
        [[NSNotificationCenter defaultCenter] postNotificationName:kMemberDidChangeNotification object:nil];
        if (completion) completion(YES, apps, d, nil);
    }];
}

- (void)verifyAdminPass:(NSString *)pass completion:(void (^)(BOOL ok, BOOL reachable))completion {
    NSString *p = [pass stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (p.length == 0) { if (completion) completion(NO, YES); return; }
    [self postPath:@"/api/plugin/adminkey/verify" body:@{@"pass": p} completion:^(NSInteger status, NSDictionary *json, NSString *setCookie, NSError *err) {
        if (err) { if (completion) completion(NO, NO); return; }   /* 网络不可达，交给调用方回退内置默认口令 */
        NSDictionary *d = [json isKindOfClass:[NSDictionary class]] && [json[@"data"] isKindOfClass:[NSDictionary class]] ? json[@"data"] : nil;
        if (!d || d[@"ok"] == nil) { if (completion) completion(NO, NO); return; }
        if (completion) completion([d[@"ok"] boolValue], YES);
    }];
}

- (void)logout {
    /* 通知服务端清 Cookie，本地立刻清状态 */
    if (self.token.length) {
        [self postPath:@"/api/member/logout" body:@{} completion:^(NSInteger s, NSDictionary *j, NSString *c, NSError *e) {}];
    }
    self.token = @"";
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [ud removeObjectForKey:kTokenKey];
    [ud synchronize];
    self.profile = [[MemberProfile alloc] init];
    [[NSNotificationCenter defaultCenter] postNotificationName:kMemberDidChangeNotification object:nil];
}

@end
