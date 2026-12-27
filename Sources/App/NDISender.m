#import "NDISender.h"
#import "../CNDI/include/ndi_min.h"

@interface NDISender ()
@property (nonatomic, assign) void *handle;
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong, nullable) dispatch_source_t timer;
@property (nonatomic, copy) NSData * (^frameProvider)(void);
@property (nonatomic, assign) int width;
@property (nonatomic, assign) int height;
@property (nonatomic, assign) int fps;
@property (nonatomic, assign, readwrite) BOOL isRunning;
@property (nonatomic, copy, readwrite) NSString *sourceName;
@end

@implementation NDISender

- (instancetype)initWithName:(NSString *)name
                       width:(int)width
                      height:(int)height
                         fps:(int)fps
               frameProvider:(NSData * (^)(void))provider {
    self = [super init];
    if (self) {
        _sourceName = [name copy];
        _width = width;
        _height = height;
        _fps = fps;
        _frameProvider = [provider copy];
        _queue = dispatch_queue_create("local.pptndi.sender", DISPATCH_QUEUE_SERIAL);
        _handle = NULL;
        _isRunning = NO;
    }
    return self;
}

- (NSArray<NSString *> *)candidateLibraryPaths {
    NSMutableArray *paths = [NSMutableArray array];
    NSBundle *bundle = [NSBundle mainBundle];
    if (bundle.privateFrameworksPath) {
        [paths addObject:[bundle.privateFrameworksPath stringByAppendingPathComponent:@"libndi.dylib"]];
    }
    [paths addObject:[bundle.bundlePath stringByAppendingPathComponent:@"libndi.dylib"]];
    [paths addObject:[[bundle.bundlePath stringByDeletingLastPathComponent]
                      stringByAppendingPathComponent:@"Frameworks/libndi.dylib"]];

    NSString *execDir = [[[NSProcessInfo processInfo] arguments][0] stringByDeletingLastPathComponent];
    [paths addObject:[execDir stringByAppendingPathComponent:@"libndi.dylib"]];
    [paths addObject:[execDir stringByAppendingPathComponent:@"../Frameworks/libndi.dylib"]];

    [paths addObject:@"/Library/NDI SDK for macOS/lib/macOS/libndi.dylib"];
    [paths addObject:@"/usr/local/lib/libndi.dylib"];
    return paths;
}

- (BOOL)loadLibrary:(NSString **)errorMessage {
    for (NSString *path in [self candidateLibraryPaths]) {
        if (pptndi_load(path.fileSystemRepresentation) == 0) {
            return YES;
        }
    }
    if (errorMessage) {
        *errorMessage = [NSString stringWithFormat:@"无法加载 libndi.dylib: %s", pptndi_last_error()];
    }
    return NO;
}

- (BOOL)startWithName:(NSString *)name error:(NSString **)errorMessage {
    if (name.length > 0) self.sourceName = name;
    if (self.isRunning) return YES;

    NSString *loadError = nil;
    if (![self loadLibrary:&loadError]) {
        if (errorMessage) *errorMessage = loadError;
        return NO;
    }

    void *handle = pptndi_create_sender(self.sourceName.UTF8String, 1);
    if (!handle) {
        if (errorMessage) {
            *errorMessage = [NSString stringWithFormat:@"NDIlib_send_create 失败: %s", pptndi_last_error()];
        }
        return NO;
    }
    self.handle = handle;
    self.isRunning = YES;

    int width = self.width;
    int height = self.height;
    int fps = self.fps;
    __weak typeof(self) weakSelf = self;

    dispatch_source_t timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, self.queue);
    dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 0),
                              (uint64_t)(1.0 / fps * NSEC_PER_SEC), 2 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(timer, ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !self.isRunning || !self.handle) return;
        NSData *frame = self.frameProvider();
        if (!frame || frame.length != (NSUInteger)(width * height * 4)) return;
        pptndi_send_rgba(self.handle, width, height, frame.bytes, fps, 1);
    });
    dispatch_resume(timer);
    self.timer = timer;
    return YES;
}

- (void)stop {
    self.isRunning = NO;
    if (self.timer) {
        dispatch_source_cancel(self.timer);
        self.timer = nil;
    }
    if (self.handle) {
        pptndi_destroy_sender(self.handle);
        self.handle = NULL;
    }
}

- (void)dealloc {
    [self stop];
}

@end
