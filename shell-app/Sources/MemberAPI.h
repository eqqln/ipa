//
//  MemberAPI.h
//  授权壳会员中心：注册 / 登录 / 会员等级（套餐）查询 / 插件权限判定
//  对接 ipa.shengka.net：/api/member/register、/api/member/login、/api/member/me
//

#import <Foundation/Foundation.h>

extern NSString * const kMemberDidChangeNotification;

@interface MemberProfile : NSObject
@property (nonatomic, assign) BOOL loggedIn;
@property (nonatomic, copy)   NSString *mid;
@property (nonatomic, copy)   NSString *username;
@property (nonatomic, assign) NSInteger level;          /* 0 免费 1 VIP 2 SVIP 3 超级 */
@property (nonatomic, copy)   NSString *levelName;      /* 普通会员 / VIP 会员 ... */
@property (nonatomic, copy)   NSString *expireText;     /* 2027-01-01 12:00 或 永久 */
@property (nonatomic, assign) BOOL expired;
@property (nonatomic, copy)   NSArray<NSString *> *capabilityNames;
@property (nonatomic, copy)   NSArray<NSString *> *allowedPlugins;   /* 服务端按套餐下发的可用插件 key */
@end

@interface MemberAPI : NSObject

+ (instancetype)shared;

@property (nonatomic, copy) NSString *server;                  /* 默认 https://ipa.shengka.net */
@property (nonatomic, strong, readonly) MemberProfile *profile;
@property (nonatomic, copy, readonly) NSString *token;         /* ipa_member_sess 会话值 */
@property (nonatomic, copy, readonly) NSString *lastUsername;

/* 可用插件：任意注册用户（普通会员/免费）即可添加全部插件；套餐决定可自定义/免授权范围 */
+ (NSArray<NSString *> *)allowedKeysForLevel:(NSInteger)level;
+ (NSString *)planTitleForLevel:(NSInteger)level;
- (BOOL)isPluginAllowed:(NSString *)pluginKey;

- (void)registerUser:(NSString *)username
            password:(NSString *)password
          completion:(void (^)(BOOL ok, NSString *msg))completion;
- (void)loginUser:(NSString *)username
         password:(NSString *)password
       completion:(void (^)(BOOL ok, NSString *msg))completion;
- (void)refreshProfile:(void (^)(BOOL ok, NSString *msg))completion;
- (void)logout;

/* 前台会员获取可注入的应用凭据（GET /api/plugin/apps）：apps + 站点授权码 */
- (void)fetchAppsWithCompletion:(void (^)(BOOL ok, NSArray *apps, NSDictionary *extra, NSString *msg))completion;

/* 管理员通道口令校验（POST /api/plugin/adminkey/verify）：后台「管理员口令」页可一键生成/修改/删除，实时生效 */
- (void)verifyAdminPass:(NSString *)pass completion:(void (^)(BOOL ok, BOOL reachable))completion;

@end
