#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
/// Runs a piece of work that may raise an Objective-C exception, which Swift cannot catch and which would close the app.
@interface Guarded : NSObject
/// Nil when it went well, otherwise what went wrong.
+ (nullable NSString *)run:(void (NS_NOESCAPE ^)(void))work;
@end
NS_ASSUME_NONNULL_END
