#import "Guarded.h"
@implementation Guarded
+ (nullable NSString *)run:(void (NS_NOESCAPE ^)(void))work {
    @try { work(); return nil; }
    @catch (NSException *e) { return e.reason ?: e.name; }
}
@end
