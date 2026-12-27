#import "AppDelegate.h"
#import "NDISender.h"
#import "SlideRenderer.h"
#import "SlideTileView.h"

static NSColor *UIAccentBlue(void) {
    return [NSColor colorWithCalibratedRed:0.12 green:0.48 blue:1.0 alpha:1.0];
}

@interface PPTNDIWindow : NSWindow
@property (nonatomic, weak) AppDelegate *controller;
@end

@implementation PPTNDIWindow
- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 123) { [self.controller prevPage]; return; }      // ←
    if (event.keyCode == 124) { [self.controller nextPage]; return; }      // →
    if (event.keyCode == 125 || event.keyCode == 49) { [self.controller nextPage]; return; } // ↓ / Space
    if (event.keyCode == 126) { [self.controller prevPage]; return; }      // ↑
    [super keyDown:event];
}
@end

@interface AppDelegate ()
@property (nonatomic, strong) PPTNDIWindow *window;
@property (nonatomic, strong) SlideTileView *currentTile;
@property (nonatomic, strong) SlideTileView *nextTile;
@property (nonatomic, strong) NSScrollView *thumbScroll;
@property (nonatomic, strong) NSStackView *thumbStack;
@property (nonatomic, strong) NSMutableArray<SlideTileView *> *thumbViews;
@property (nonatomic, strong) NSTextField *statusLabel;
@property (nonatomic, strong) NSTextField *nameField;
@property (nonatomic, strong) NSTextField *pageLabel;
@property (nonatomic, strong) NSButton *startButton;
@property (nonatomic, strong) NSPopUpButton *bgPopup;
@property (nonatomic, strong) NDISender *sender;
@property (nonatomic, strong) NSLock *frameLock;
@property (nonatomic, strong) NSData *currentFrame;
@property (nonatomic, strong) NSArray<NSArray<NSDictionary *> *> *slides;
@property (nonatomic, strong) NSArray<NSURL *> *pngURLs;
@property (nonatomic, strong) NSArray<NSData *> *pngFrames;
@property (nonatomic, assign) double canvasWidthEMU;
@property (nonatomic, assign) double canvasHeightEMU;
@property (nonatomic, assign) NSInteger currentIndex;
@property (nonatomic, assign) BackgroundMode backgroundMode;
@end

@implementation AppDelegate

- (NSButton *)buttonWithTitle:(NSString *)title action:(SEL)action primary:(BOOL)primary {
    NSButton *b = [NSButton buttonWithTitle:title target:self action:action];
    b.bezelStyle = NSBezelStyleRounded;
    b.translatesAutoresizingMaskIntoConstraints = NO;
    if (primary) {
        b.wantsLayer = YES;
        b.layer.cornerRadius = 5;
        b.layer.backgroundColor = UIAccentBlue().CGColor;
        b.contentTintColor = [NSColor whiteColor];
        b.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{
            NSFontAttributeName: [NSFont systemFontOfSize:13 weight:NSFontWeightSemibold],
            NSForegroundColorAttributeName: [NSColor whiteColor]
        }];
    }
    return b;
}

- (NSTextField *)labelWithText:(NSString *)text fontSize:(CGFloat)size color:(NSColor *)color {
    NSTextField *l = [NSTextField labelWithString:text];
    l.font = [NSFont systemFontOfSize:size weight:NSFontWeightMedium];
    l.textColor = color;
    l.translatesAutoresizingMaskIntoConstraints = NO;
    return l;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];

    int w = [SlideRenderer defaultWidth];
    int h = [SlideRenderer defaultHeight];
    __weak typeof(self) weakSelf = self;
    self.sender = [[NDISender alloc] initWithName:@"PPT-NDI Mac" width:w height:h fps:30
                                    frameProvider:^NSData * {
        __strong typeof(weakSelf) self = weakSelf;
        [self.frameLock lock];
        NSData *frame = self.currentFrame;
        [self.frameLock unlock];
        return frame;
    }];

    self.frameLock = [[NSLock alloc] init];
    self.slides = @[];
    self.pngURLs = @[];
    self.pngFrames = @[];
    self.thumbViews = [NSMutableArray array];
    self.canvasWidthEMU = 12192000.0;
    self.canvasHeightEMU = 6858000.0;
    self.currentIndex = 0;
    self.backgroundMode = BackgroundModeTransparent;

    self.window = [[PPTNDIWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1180, 760)
                                                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                             NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
                                                    backing:NSBackingStoreBuffered defer:NO];
    self.window.controller = self;
    NSString *ver = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"0.2.0";
    self.window.title = [NSString stringWithFormat:@"PPT-NDI Mac  v%@", ver];
    self.window.minSize = NSMakeSize(860, 600);
    self.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    [self.window center];

    NSView *root = self.window.contentView;
    root.wantsLayer = YES;
    root.layer.backgroundColor = [NSColor colorWithCalibratedRed:0.06 green:0.08 blue:0.12 alpha:1.0].CGColor;

#pragma mark - Top toolbar
    NSButton *openPPTX = [self buttonWithTitle:@"打开 PPTX" action:@selector(openPPTX) primary:YES];
    NSButton *openPNG = [self buttonWithTitle:@"打开 PNG" action:@selector(openPNG) primary:NO];

    NSTextField *bgLabel = [self labelWithText:@"输出背景" fontSize:12
                                         color:[NSColor colorWithCalibratedWhite:0.70 alpha:1.0]];
    self.bgPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.bgPopup addItemsWithTitles:@[@"透明", @"白色", @"黑色"]];
    self.bgPopup.target = self;
    self.bgPopup.action = @selector(changeBackground);
    self.bgPopup.translatesAutoresizingMaskIntoConstraints = NO;

    self.nameField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.nameField.stringValue = @"PPT-NDI Mac";
    self.nameField.placeholderString = @"NDI 源名称";
    self.nameField.translatesAutoresizingMaskIntoConstraints = NO;

    self.startButton = [self buttonWithTitle:@"启动 NDI 发送" action:@selector(toggleSender) primary:NO];
    self.pageLabel = [self labelWithText:@"SLIDE 0 / 0" fontSize:13
                                   color:[NSColor colorWithCalibratedWhite:0.85 alpha:1.0]];

    NSStackView *toolbar = [NSStackView stackViewWithViews:@[
        openPPTX, openPNG, bgLabel, self.bgPopup, self.nameField, self.startButton, self.pageLabel
    ]];
    toolbar.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    toolbar.alignment = NSLayoutAttributeCenterY;
    toolbar.spacing = 10;
    toolbar.translatesAutoresizingMaskIntoConstraints = NO;

#pragma mark - Upper row: current + next previews with Chinese labels & arrows below
    NSView *leftCol = [[NSView alloc] initWithFrame:NSZeroRect];
    NSView *rightCol = [[NSView alloc] initWithFrame:NSZeroRect];
    leftCol.translatesAutoresizingMaskIntoConstraints = NO;
    rightCol.translatesAutoresizingMaskIntoConstraints = NO;

    self.currentTile = [[SlideTileView alloc] initWithFrame:NSZeroRect];
    self.currentTile.translatesAutoresizingMaskIntoConstraints = NO;
    self.nextTile = [[SlideTileView alloc] initWithFrame:NSZeroRect];
    self.nextTile.translatesAutoresizingMaskIntoConstraints = NO;

    NSButton *prevBtn = [self buttonWithTitle:@"◀" action:@selector(prevPage) primary:YES];
    NSButton *nextBtn = [self buttonWithTitle:@"▶" action:@selector(nextPage) primary:YES];
    prevBtn.toolTip = @"上一页";
    nextBtn.toolTip = @"下一页";
    [prevBtn.widthAnchor constraintEqualToConstant:36].active = YES;
    [nextBtn.widthAnchor constraintEqualToConstant:36].active = YES;
    [prevBtn.heightAnchor constraintEqualToConstant:24].active = YES;
    [nextBtn.heightAnchor constraintEqualToConstant:24].active = YES;

    NSTextField *currentLabel = [self labelWithText:@"当前页" fontSize:13 color:UIAccentBlue()];
    NSTextField *nextLabel = [self labelWithText:@"下一页" fontSize:13 color:UIAccentBlue()];

    NSStackView *currentBar = [NSStackView stackViewWithViews:@[prevBtn, currentLabel, nextBtn]];
    currentBar.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    currentBar.alignment = NSLayoutAttributeCenterY;
    currentBar.spacing = 16;
    currentBar.translatesAutoresizingMaskIntoConstraints = NO;

    NSStackView *nextBar = [NSStackView stackViewWithViews:@[nextLabel]];
    nextBar.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    nextBar.alignment = NSLayoutAttributeCenterY;
    nextBar.translatesAutoresizingMaskIntoConstraints = NO;

#pragma mark - Lower row: thumbnail strip
    NSTextField *stripTitle = [self labelWithText:@"Slides" fontSize:11
                                            color:[NSColor colorWithCalibratedWhite:0.55 alpha:1.0]];

    self.thumbScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    self.thumbScroll.hasHorizontalScroller = YES;
    self.thumbScroll.hasVerticalScroller = NO;
    self.thumbScroll.borderType = NSNoBorder;
    self.thumbScroll.drawsBackground = NO;
    self.thumbScroll.translatesAutoresizingMaskIntoConstraints = NO;

    self.thumbStack = [[NSStackView alloc] initWithFrame:NSZeroRect];
    self.thumbStack.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    self.thumbStack.alignment = NSLayoutAttributeCenterY;
    self.thumbStack.spacing = 10;
    self.thumbStack.translatesAutoresizingMaskIntoConstraints = NO;
    self.thumbScroll.documentView = self.thumbStack;

    self.statusLabel = [self labelWithText:@"就绪 · 打开 PPTX 或 PNG，点击「启动 NDI 发送」后在 OBS/vMix 中查找"
                                  fontSize:11 color:[NSColor colorWithCalibratedWhite:0.55 alpha:1.0]];
    self.statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    [root addSubview:toolbar];
    [root addSubview:leftCol];
    [root addSubview:rightCol];
    [leftCol addSubview:self.currentTile];
    [leftCol addSubview:currentBar];
    [rightCol addSubview:self.nextTile];
    [rightCol addSubview:nextBar];
    [root addSubview:stripTitle];
    [root addSubview:self.thumbScroll];
    [root addSubview:self.statusLabel];

    [NSLayoutConstraint activateConstraints:@[
        [toolbar.topAnchor constraintEqualToAnchor:root.topAnchor constant:12],
        [toolbar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:14],
        [toolbar.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-14],
        [self.nameField.widthAnchor constraintEqualToConstant:180],

        [leftCol.topAnchor constraintEqualToAnchor:toolbar.bottomAnchor constant:12],
        [leftCol.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:14],
        [leftCol.bottomAnchor constraintEqualToAnchor:stripTitle.topAnchor constant:-10],
        [rightCol.topAnchor constraintEqualToAnchor:toolbar.bottomAnchor constant:12],
        [rightCol.leadingAnchor constraintEqualToAnchor:leftCol.trailingAnchor constant:12],
        [rightCol.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-14],
        [rightCol.bottomAnchor constraintEqualToAnchor:stripTitle.topAnchor constant:-10],
        [leftCol.widthAnchor constraintEqualToAnchor:rightCol.widthAnchor multiplier:1.15],
        [leftCol.heightAnchor constraintGreaterThanOrEqualToConstant:232],

        [self.currentTile.topAnchor constraintEqualToAnchor:leftCol.topAnchor],
        [self.currentTile.leadingAnchor constraintEqualToAnchor:leftCol.leadingAnchor],
        [self.currentTile.trailingAnchor constraintEqualToAnchor:leftCol.trailingAnchor],
        [self.currentTile.bottomAnchor constraintEqualToAnchor:currentBar.topAnchor],
        [currentBar.centerXAnchor constraintEqualToAnchor:leftCol.centerXAnchor],
        [currentBar.bottomAnchor constraintEqualToAnchor:leftCol.bottomAnchor],
        [currentBar.heightAnchor constraintEqualToConstant:30],

        [self.nextTile.topAnchor constraintEqualToAnchor:rightCol.topAnchor],
        [self.nextTile.leadingAnchor constraintEqualToAnchor:rightCol.leadingAnchor],
        [self.nextTile.trailingAnchor constraintEqualToAnchor:rightCol.trailingAnchor],
        [self.nextTile.bottomAnchor constraintEqualToAnchor:nextBar.topAnchor],
        [nextBar.centerXAnchor constraintEqualToAnchor:rightCol.centerXAnchor],
        [nextBar.bottomAnchor constraintEqualToAnchor:rightCol.bottomAnchor],
        [nextBar.heightAnchor constraintEqualToConstant:30],

        [stripTitle.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:16],

        [self.thumbScroll.topAnchor constraintEqualToAnchor:stripTitle.bottomAnchor constant:4],
        [self.thumbScroll.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:14],
        [self.thumbScroll.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-14],
        [self.thumbScroll.heightAnchor constraintEqualToConstant:162],

        [self.thumbStack.leadingAnchor constraintEqualToAnchor:self.thumbScroll.contentView.leadingAnchor constant:10],
        [self.thumbStack.topAnchor constraintEqualToAnchor:self.thumbScroll.contentView.topAnchor constant:4],
        [self.thumbStack.bottomAnchor constraintEqualToAnchor:self.thumbScroll.contentView.bottomAnchor constant:-4],
        [self.thumbStack.widthAnchor constraintGreaterThanOrEqualToAnchor:self.thumbScroll.contentView.widthAnchor constant:20],

        [self.statusLabel.topAnchor constraintEqualToAnchor:self.thumbScroll.bottomAnchor constant:6],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:root.leadingAnchor constant:16],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:root.trailingAnchor constant:-16],
        [self.statusLabel.bottomAnchor constraintEqualToAnchor:root.bottomAnchor constant:-8]
    ]];

    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [self renderCurrent];

    // Auto-load the sample deck on launch so the two-row layout is immediately visible.
    NSString *demo = [@"~/Downloads/PPTNDI_Test_10Slides.pptx" stringByExpandingTildeInPath];
    if ([[NSFileManager defaultManager] fileExistsAtPath:demo]) {
        NSDictionary *loaded = [SlideRenderer loadPPTXAtURL:[NSURL fileURLWithPath:demo] error:nil];
        if (loaded) {
            self.slides = loaded[@"slides"];
            self.canvasWidthEMU = [loaded[@"canvasWidth"] doubleValue];
            self.canvasHeightEMU = [loaded[@"canvasHeight"] doubleValue];
            self.currentIndex = 0;
            [self rebuildThumbnails];
            [self renderCurrent];
            [self setStatus:@"已自动加载 10 页测试文稿 · 点击缩略图或用方向键翻页"];
        }
    }

    if (getenv("PPTNDI_DEBUG_LAYOUT")) {
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            NSLog(@"layout window=%@ current=%@ next=%@ scroll=%@ doc=%@ thumbs=%lu",
                  NSStringFromRect(self.window.frame), NSStringFromRect(self.currentTile.frame),
                  NSStringFromRect(self.nextTile.frame), NSStringFromRect(self.thumbScroll.frame),
                  NSStringFromRect(self.thumbStack.frame), (unsigned long)self.thumbViews.count);
        });
    }
}

- (void)setStatus:(NSString *)text {
    self.statusLabel.stringValue = text;
}

- (NSInteger)pageCount {
    return MAX(self.slides.count, self.pngFrames.count);
}

- (nullable NSData *)frameAtIndex:(NSInteger)index width:(int)width height:(int)height {
    if (self.pngURLs.count > 0) {
        if (index >= (NSInteger)self.pngURLs.count) return nil;
        return [SlideRenderer renderPNGAtURL:self.pngURLs[index]
                                 background:self.backgroundMode
                                      width:width height:height];
    }
    if (index >= (NSInteger)self.slides.count) return nil;
    return [SlideRenderer renderSlide:self.slides[index]
                         canvasWidth:self.canvasWidthEMU
                        canvasHeight:self.canvasHeightEMU
                           background:self.backgroundMode
                                width:width height:height];
}

- (void)rebuildThumbnails {
    for (SlideTileView *v in self.thumbViews) {
        [self.thumbStack removeArrangedSubview:v];
        [v removeFromSuperview];
    }
    [self.thumbViews removeAllObjects];

    NSInteger count = [self pageCount];
    __weak typeof(self) weakSelf = self;
    for (NSInteger i = 0; i < count; i++) {
        NSData *rgba = [self frameAtIndex:i width:320 height:180];
        NSImage *img = [SlideRenderer previewImageFromRGBA:rgba width:320 height:180];
        SlideTileView *tile = [[SlideTileView alloc] initWithFrame:NSMakeRect(0, 0, 196, 132)];
        tile.image = img;
        tile.pageNumber = i + 1;
        tile.index = i;
        tile.translatesAutoresizingMaskIntoConstraints = NO;
        [tile.widthAnchor constraintEqualToConstant:196].active = YES;
        [tile.heightAnchor constraintEqualToConstant:132].active = YES;
        tile.onClick = ^(NSInteger idx) {
            __strong typeof(weakSelf) self = weakSelf;
            self.currentIndex = idx;
            [self renderCurrent];
        };
        [self.thumbStack addArrangedSubview:tile];
        [self.thumbViews addObject:tile];
    }
    [self updateThumbnailSelection];
}

- (void)updateThumbnailSelection {
    for (NSInteger i = 0; i < (NSInteger)self.thumbViews.count; i++) {
        self.thumbViews[i].selected = (i == self.currentIndex);
        [self.thumbViews[i] setNeedsDisplay:YES];
    }
    if (self.currentIndex >= 0 && self.currentIndex < (NSInteger)self.thumbViews.count) {
        NSRect tileFrame = self.thumbViews[self.currentIndex].frame;
        NSRect clipBounds = self.thumbScroll.contentView.bounds;
        if (NSMinX(tileFrame) < NSMinX(clipBounds)) {
            clipBounds.origin.x = NSMinX(tileFrame) - 10;
            self.thumbScroll.contentView.bounds = clipBounds;
        } else if (NSMaxX(tileFrame) > NSMaxX(clipBounds)) {
            clipBounds.origin.x = NSMaxX(tileFrame) - NSWidth(clipBounds) + 10;
            self.thumbScroll.contentView.bounds = clipBounds;
        }
    }
}

- (void)renderCurrent {
    NSInteger count = [self pageCount];
    if (count == 0) self.currentIndex = 0;
    else self.currentIndex = MIN(MAX(0, self.currentIndex), count - 1);

    NSData *frame = nil;
    if (self.pngFrames.count > 0 && self.currentIndex < (NSInteger)self.pngFrames.count) {
        frame = self.pngFrames[self.currentIndex];
    } else {
        frame = [self frameAtIndex:self.currentIndex
                             width:[SlideRenderer defaultWidth]
                            height:[SlideRenderer defaultHeight]];
    }
    if (!frame) {
        frame = [NSMutableData dataWithLength:(NSUInteger)([SlideRenderer defaultWidth] * [SlideRenderer defaultHeight] * 4)];
    }
    [self.frameLock lock];
    self.currentFrame = frame;
    [self.frameLock unlock];

    self.currentTile.image = [SlideRenderer previewImageFromRGBA:frame
                                                           width:[SlideRenderer defaultWidth]
                                                          height:[SlideRenderer defaultHeight]];
    if (self.currentIndex + 1 < count) {
        NSData *nextFrame = [self frameAtIndex:self.currentIndex + 1
                                         width:[SlideRenderer defaultWidth]
                                        height:[SlideRenderer defaultHeight]];
        self.nextTile.image = [SlideRenderer previewImageFromRGBA:nextFrame
                                                            width:[SlideRenderer defaultWidth]
                                                           height:[SlideRenderer defaultHeight]];
    } else {
        self.nextTile.image = nil;
    }
    [self.currentTile setNeedsDisplay:YES];
    [self.nextTile setNeedsDisplay:YES];

    self.pageLabel.stringValue = [NSString stringWithFormat:@"SLIDE %ld / %ld",
                                  (long)(count == 0 ? 0 : self.currentIndex + 1), (long)count];
    [self updateThumbnailSelection];
}

- (void)openPPTX {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedFileTypes = @[@"pptx"];
    panel.allowsMultipleSelection = NO;
    __weak typeof(self) weakSelf = self;
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        __strong typeof(weakSelf) self = weakSelf;
        NSString *err = nil;
        NSDictionary *loaded = [SlideRenderer loadPPTXAtURL:panel.URL error:&err];
        if (!loaded) {
            [self setStatus:[NSString stringWithFormat:@"加载失败：%@", err ?: @"未知错误"]];
            return;
        }
        self.slides = loaded[@"slides"];
        self.pngURLs = @[];
        self.pngFrames = @[];
        self.canvasWidthEMU = [loaded[@"canvasWidth"] doubleValue];
        self.canvasHeightEMU = [loaded[@"canvasHeight"] doubleValue];
        self.currentIndex = 0;
        [self rebuildThumbnails];
        [self renderCurrent];
        [self setStatus:[NSString stringWithFormat:@"已加载 %@：%lu 页（简易文本/形状渲染）",
                         panel.URL.lastPathComponent, (unsigned long)self.slides.count]];
    }];
}

- (void)openPNG {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.allowedFileTypes = @[@"png"];
    panel.allowsMultipleSelection = YES;
    __weak typeof(self) weakSelf = self;
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        __strong typeof(weakSelf) self = weakSelf;
        NSMutableArray *frames = [NSMutableArray array];
        for (NSURL *url in panel.URLs) {
            NSData *d = [SlideRenderer renderPNGAtURL:url background:self.backgroundMode
                                                width:[SlideRenderer defaultWidth]
                                               height:[SlideRenderer defaultHeight]];
            if (d) [frames addObject:d];
        }
        if (frames.count == 0) {
            [self setStatus:@"PNG 读取失败"];
            return;
        }
        self.pngURLs = panel.URLs;
        self.pngFrames = frames;
        self.slides = @[];
        self.currentIndex = 0;
        [self rebuildThumbnails];
        [self renderCurrent];
        [self setStatus:[NSString stringWithFormat:@"已加载 %lu 张 PNG（支持透明通道）", (unsigned long)frames.count]];
    }];
}

- (void)prevPage {
    if ([self pageCount] == 0) return;
    self.currentIndex = MAX(0, self.currentIndex - 1);
    [self renderCurrent];
}

- (void)nextPage {
    if ([self pageCount] == 0) return;
    self.currentIndex = MIN([self pageCount] - 1, self.currentIndex + 1);
    [self renderCurrent];
}

- (void)changeBackground {
    self.backgroundMode = (BackgroundMode)self.bgPopup.indexOfSelectedItem;
    if (self.pngURLs.count > 0) {
        NSMutableArray *frames = [NSMutableArray array];
        for (NSURL *url in self.pngURLs) {
            NSData *d = [SlideRenderer renderPNGAtURL:url background:self.backgroundMode
                                                width:[SlideRenderer defaultWidth]
                                               height:[SlideRenderer defaultHeight]];
            if (d) [frames addObject:d];
        }
        self.pngFrames = frames;
    }
    [self rebuildThumbnails];
    [self renderCurrent];
}

- (void)toggleSender {
    if (self.sender.isRunning) {
        [self.sender stop];
        self.startButton.title = @"启动 NDI 发送";
        [self setStatus:@"已停止 NDI 发送"];
        return;
    }
    NSString *name = [self.nameField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *err = nil;
    if ([self.sender startWithName:(name.length > 0 ? name : @"PPT-NDI Mac") error:&err]) {
        self.startButton.title = @"停止 NDI 发送";
        [self setStatus:[NSString stringWithFormat:@"NDI 发送中：%@ · %dx%d @30fps · RGBA",
                         self.sender.sourceName, [SlideRenderer defaultWidth], [SlideRenderer defaultHeight]]];
    } else {
        [self setStatus:[NSString stringWithFormat:@"启动失败：%@", err]];
    }
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [self.sender stop];
}

@end
