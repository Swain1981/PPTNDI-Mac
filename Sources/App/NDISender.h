#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Minimal NDI sender: loads libndi.dylib dynamically and publishes RGBA frames at fixed fps.
@interface NDISender : NSObject

@property (nonatomic, copy, readonly) NSString *sourceName;
@property (nonatomic, assign, readonly) BOOL isRunning;

- (instancetype)initWithName:(NSString *)name
                       width:(int)width
                      height:(int)height
                         fps:(int)fps
               frameProvider:(NSData * (^)(void))provider;

- (BOOL)startWithName:(NSString *)name error:(NSString * _Nullable * _Nullable)errorMessage;
- (void)stop;

@end

NS_ASSUME_NONNULL_END
