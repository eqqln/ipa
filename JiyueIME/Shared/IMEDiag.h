#import <Foundation/Foundation.h>

@interface IMEDiag : NSObject

+ (instancetype)shared;
- (NSDictionary *)snapshotForRole:(NSString *)role;
- (void)logEvent:(NSString *)event info:(NSDictionary *)info;
- (void)report:(NSString *)event role:(NSString *)role extra:(NSDictionary *)extra synchronous:(BOOL)sync;
- (NSDictionary *)reportSync:(NSString *)event role:(NSString *)role extra:(NSDictionary *)extra;
- (NSString *)summaryText;
- (NSArray<NSDictionary *> *)events;

@property (nonatomic, copy, readonly) NSString *lastReportId;
@property (nonatomic, copy, readonly) NSString *lastReportError;
@property (nonatomic, copy, readonly) NSString *lastReportTime;

@end
