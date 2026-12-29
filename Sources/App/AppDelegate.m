#import "AppDelegate.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "FrameTransition.h"
#import "NDISender.h"
#import "PlaylistCellView.h"
#import "PlaylistItem.h"
#import "PlaylistPage.h"
#import "PlaylistTableView.h"
#import "SlideRenderer.h"
#import "SlideTileView.h"

static NSColor *UIAccentBlue(void) {
    return [NSColor colorWithCalibratedRed:0.12 green:0.48 blue:1.0 alpha:1.0];
}

static NSArray<NSURL *> *URLsFromDraggingInfo(id<NSDraggingInfo> info) {
    NSPasteboard *pb = info.draggingPasteboard;
    NSArray<NSURL *> *urls = [pb readObjectsForClasses:@[NSURL.class]
                                               options:@{NSPasteboardURLReadingFileURLsOnlyKey: @YES}];
    return urls ?: @[];
}

@interface PPTNDIWindow : NSWindow <NSDraggingDestination>
@property (nonatomic, weak) AppDelegate *controller;
@property (nonatomic, assign) BOOL dragHighlight;
@end

@implementation PPTNDIWindow

- (void)keyDown:(NSEvent *)event {
    if (event.keyCode == 123) { [self.controller prevPage]; return; }      // ←
    if (event.keyCode == 124) { [self.controller nextPage]; return; }      // →
    if (event.keyCode == 125 || event.keyCode == 49) { [self.controller nextPage]; return; } // ↓ / Space
    if (event.keyCode == 126) { [self.controller prevPage]; return; }      // ↑
    if (event.keyCode == 51 || event.keyCode == 117) { [self.controller removeSelectedItem]; return; } // Delete
    [super keyDown:event];
}

- (void)setDragHighlight:(BOOL)dragHighlight {
    _dragHighlight = dragHighlight;
    CALayer *layer = self.contentView.layer;
    if (!layer) return;
    layer.borderWidth = dragHighlight ? 3.0 : 0.0;
    layer.borderColor = dragHighlight ? UIAccentBlue().CGColor : NULL;
}

- (NSDragOperation)draggingEntered:(id<NSDraggingInfo>)sender {
    if (URLsFromDraggingInfo(sender).count == 0) return NSDragOperationNone;
    self.dragHighlight = YES;
    return NSDragOperationCopy;
}

- (NSDragOperation)draggingUpdated:(id<NSDraggingInfo>)sender {
    return URLsFromDraggingInfo(sender).count > 0 ? NSDragOperationCopy : NSDragOperationNone;
}

- (void)draggingExited:(id<NSDraggingInfo>)sender {
    self.dragHighlight = NO;
}

- (void)draggingEnded:(id<NSDraggingInfo>)sender {
    self.dragHighlight = NO;
}

- (BOOL)performDragOperation:(id<NSDraggingInfo>)sender {
    self.dragHighlight = NO;
    NSArray<NSURL *> *urls = URLsFromDraggingInfo(sender);
    if (urls.count == 0) return NO;
    [self.controller handleDroppedURLs:urls];
    return YES;
}

@end

@interface AppDelegate () <NSTableViewDataSource, NSTableViewDelegate, NSWindowDelegate>
@property (nonatomic, strong) PPTNDIWindow *window;
@property (nonatomic, strong) NSView *contentArea;
@property (nonatomic, strong) PlaylistTableView *playlistTable;
@property (nonatomic, strong) NSTextField *playlistCountLabel;
@property (nonatomic, strong) NSTextField *emptyHint;
@property (nonatomic, strong) NSButton *removeButton;
@property (nonatomic, strong) NSMutableArray<PlaylistItem *> *playlist;
@property (nonatomic, assign) NSInteger selectedItemIndex;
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
@property (nonatomic, strong) NSPopUpButton *resolutionPopup;
@property (nonatomic, strong) NSPopUpButton *effectPopup;
@property (nonatomic, strong) NSPopUpButton *anglePopup;
@property (nonatomic, strong) NSTextField *durationField;
@property (nonatomic, strong) NSStepper *durationStepper;
@property (nonatomic, assign) int outputWidth;
@property (nonatomic, assign) int outputHeight;
@property (nonatomic, assign) TransitionEffect transitionEffect;
@property (nonatomic, assign) NSTimeInterval transitionDuration;
@property (nonatomic, assign) CGFloat transitionAngle;
@property (nonatomic, strong) FrameTransition *transition;
@property (nonatomic, strong, nullable) NSTimer *previewTransitionTimer;
@property (nonatomic, strong) NDISender *sender;
@property (nonatomic, strong) NSLock *frameLock;
@property (nonatomic, strong) NSData *currentFrame;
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

- (void)createSenderWithWidth:(int)width height:(int)height {
    __weak typeof(self) weakSelf = self;
    self.sender = [[NDISender alloc] initWithName:@"PPT-NDI Mac" width:width height:height fps:30
                                    frameProvider:^NSData * {
        __strong typeof(weakSelf) self = weakSelf;
        NSData *frame = [self.transition frameForTime:[NSDate timeIntervalSinceReferenceDate]];
        if (frame) return frame;
        [self.frameLock lock];
        NSData *current = self.currentFrame;
        [self.frameLock unlock];
        return current;
    }];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)sender {
    return YES;
}

- (BOOL)windowShouldClose:(id)sender {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"确定要退出 PPT-NDI Mac 吗？";
    alert.informativeText = @"退出后将停止 NDI 发送并关闭应用。";
    alert.alertStyle = NSAlertStyleWarning;
    [alert addButtonWithTitle:@"退出"];
    [alert addButtonWithTitle:@"取消"];
    __weak typeof(self) weakSelf = self;
    [alert beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse returnCode) {
        __strong typeof(weakSelf) self = weakSelf;
        if (returnCode == NSAlertFirstButtonReturn) {
            [NSApp terminate:nil];
        }
    }];
    return NO;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];

    self.outputWidth = 1280;
    self.outputHeight = 720;
    self.transition = [[FrameTransition alloc] initWithWidth:self.outputWidth height:self.outputHeight];
    self.transitionEffect = TransitionEffectDissolve;
    self.transitionDuration = 0.5;
    self.transitionAngle = 0.0;
    [self createSenderWithWidth:self.outputWidth height:self.outputHeight];

    self.frameLock = [[NSLock alloc] init];
    __weak typeof(self) weakSelf = self;
    self.playlist = [NSMutableArray array];
    self.selectedItemIndex = 0;
    self.thumbViews = [NSMutableArray array];
    self.backgroundMode = BackgroundModeTransparent;

    self.window = [[PPTNDIWindow alloc] initWithContentRect:NSMakeRect(0, 0, 1420, 760)
                                                  styleMask:(NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                             NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable)
                                                    backing:NSBackingStoreBuffered defer:NO];
    self.window.controller = self;
    self.window.delegate = self;
    [self.window registerForDraggedTypes:@[NSPasteboardTypeFileURL]];
    NSString *ver = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"0.5.0";
    self.window.title = [NSString stringWithFormat:@"PPT-NDI Mac  v%@", ver];
    self.window.minSize = NSMakeSize(1080, 620);
    self.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    [self.window center];

    NSView *root = self.window.contentView;
    root.wantsLayer = YES;
    root.layer.backgroundColor = [NSColor colorWithCalibratedRed:0.06 green:0.08 blue:0.12 alpha:1.0].CGColor;

#pragma mark - Left sidebar: file playlist
    NSView *sidebar = [[NSView alloc] initWithFrame:NSZeroRect];
    sidebar.translatesAutoresizingMaskIntoConstraints = NO;
    sidebar.wantsLayer = YES;
    sidebar.layer.backgroundColor = [NSColor colorWithCalibratedRed:0.09 green:0.11 blue:0.16 alpha:1.0].CGColor;

    NSTextField *sidebarTitle = [self labelWithText:@"文件列表" fontSize:13
                                              color:[NSColor colorWithCalibratedWhite:0.88 alpha:1.0]];
    [sidebarTitle setContentHuggingPriority:NSLayoutPriorityDefaultLow
                             forOrientation:NSLayoutConstraintOrientationHorizontal];

    NSButton *sidebarAdd = [NSButton buttonWithTitle:@"+" target:self action:@selector(addBlankItem)];
    sidebarAdd.toolTip = @"新建一个空白列表项";
    sidebarAdd.translatesAutoresizingMaskIntoConstraints = NO;
    [sidebarAdd.widthAnchor constraintEqualToConstant:30].active = YES;
    [sidebarAdd.heightAnchor constraintEqualToConstant:24].active = YES;

    self.removeButton = [NSButton buttonWithTitle:@"−" target:self action:@selector(removeSelectedItem)];
    self.removeButton.toolTip = @"删除选中的列表项（Delete）";
    self.removeButton.translatesAutoresizingMaskIntoConstraints = NO;
    [self.removeButton.widthAnchor constraintEqualToConstant:30].active = YES;
    [self.removeButton.heightAnchor constraintEqualToConstant:24].active = YES;

    NSStackView *sidebarHeader = [NSStackView stackViewWithViews:@[sidebarTitle, sidebarAdd, self.removeButton]];
    sidebarHeader.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    sidebarHeader.alignment = NSLayoutAttributeCenterY;
    sidebarHeader.spacing = 6;
    sidebarHeader.translatesAutoresizingMaskIntoConstraints = NO;

    NSTableColumn *fileColumn = [[NSTableColumn alloc] initWithIdentifier:@"File"];
    fileColumn.resizingMask = NSTableColumnAutoresizingMask;
    self.playlistTable = [[PlaylistTableView alloc] initWithFrame:NSZeroRect];
    [self.playlistTable addTableColumn:fileColumn];
    self.playlistTable.headerView = nil;
    self.playlistTable.rowHeight = 48;
    self.playlistTable.selectionHighlightStyle = NSTableViewSelectionHighlightStyleNone;
    self.playlistTable.dataSource = self;
    self.playlistTable.delegate = self;
    self.playlistTable.target = self;
    self.playlistTable.action = @selector(selectPlaylistRow:);
    self.playlistTable.doubleAction = @selector(renameSelectedItem:);
    self.playlistTable.translatesAutoresizingMaskIntoConstraints = NO;
    self.playlistTable.contextMenuForRow = ^NSMenu *(NSInteger row) {
        __strong typeof(weakSelf) self = weakSelf;
        return [self playlistMenuForRow:row];
    };

    NSScrollView *listScroll = [[NSScrollView alloc] initWithFrame:NSZeroRect];
    listScroll.documentView = self.playlistTable;
    listScroll.hasVerticalScroller = YES;
    listScroll.drawsBackground = NO;
    listScroll.borderType = NSNoBorder;
    listScroll.translatesAutoresizingMaskIntoConstraints = NO;

    self.emptyHint = [self labelWithText:@"列表为空\n点击「+」新建空白项\n或把文件/文件夹拖入窗口"
                                fontSize:12 color:[NSColor colorWithCalibratedWhite:0.42 alpha:1.0]];
    self.emptyHint.alignment = NSTextAlignmentCenter;
    self.emptyHint.translatesAutoresizingMaskIntoConstraints = NO;

    self.playlistCountLabel = [self labelWithText:@"0 个列表" fontSize:11
                                            color:[NSColor colorWithCalibratedWhite:0.50 alpha:1.0]];
    NSButton *clearBtn = [NSButton buttonWithTitle:@"清空全部" target:self action:@selector(clearPlaylist)];
    clearBtn.bezelStyle = NSBezelStyleRounded;
    clearBtn.translatesAutoresizingMaskIntoConstraints = NO;

    NSStackView *sidebarFooter = [NSStackView stackViewWithViews:@[self.playlistCountLabel, clearBtn]];
    sidebarFooter.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    sidebarFooter.alignment = NSLayoutAttributeCenterY;
    sidebarFooter.spacing = 8;
    sidebarFooter.translatesAutoresizingMaskIntoConstraints = NO;
    [self.playlistCountLabel setContentHuggingPriority:NSLayoutPriorityDefaultLow
                                        forOrientation:NSLayoutConstraintOrientationHorizontal];

    [sidebar addSubview:sidebarHeader];
    [sidebar addSubview:listScroll];
    [sidebar addSubview:self.emptyHint];
    [sidebar addSubview:sidebarFooter];

    NSView *contentArea = [[NSView alloc] initWithFrame:NSZeroRect];
    contentArea.translatesAutoresizingMaskIntoConstraints = NO;
    self.contentArea = contentArea;
    [root addSubview:sidebar];
    [root addSubview:contentArea];

#pragma mark - Top toolbar
    NSButton *addFilesBtn = [self buttonWithTitle:@"添加文件" action:@selector(addFilesFromPanel) primary:YES];
    addFilesBtn.toolTip = @"导入 PPTX 或图片到当前选中的列表项（也可直接拖入文件/文件夹）";

    NSTextField *bgLabel = [self labelWithText:@"输出背景" fontSize:12
                                         color:[NSColor colorWithCalibratedWhite:0.70 alpha:1.0]];
    self.bgPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.bgPopup addItemsWithTitles:@[@"透明", @"白色", @"黑色"]];
    self.bgPopup.target = self;
    self.bgPopup.action = @selector(changeBackground);
    self.bgPopup.translatesAutoresizingMaskIntoConstraints = NO;

    NSTextField *resLabel = [self labelWithText:@"输出分辨率" fontSize:12
                                          color:[NSColor colorWithCalibratedWhite:0.70 alpha:1.0]];
    self.resolutionPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.resolutionPopup addItemsWithTitles:@[@"640 × 360", @"960 × 540", @"1280 × 720",
                                               @"1600 × 900", @"1920 × 1080", @"2560 × 1440", @"3840 × 2160"]];
    [self.resolutionPopup selectItemWithTitle:@"1280 × 720"];
    self.resolutionPopup.target = self;
    self.resolutionPopup.action = @selector(changeResolution);
    self.resolutionPopup.translatesAutoresizingMaskIntoConstraints = NO;
    [self.resolutionPopup.widthAnchor constraintEqualToConstant:120].active = YES;

    self.nameField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.nameField.stringValue = @"PPT-NDI Mac";
    self.nameField.placeholderString = @"NDI 源名称";
    self.nameField.translatesAutoresizingMaskIntoConstraints = NO;

    self.startButton = [self buttonWithTitle:@"启动 NDI 发送" action:@selector(toggleSender) primary:NO];
    self.pageLabel = [self labelWithText:@"SLIDE 0 / 0" fontSize:13
                                   color:[NSColor colorWithCalibratedWhite:0.85 alpha:1.0]];

    NSStackView *toolbar = [NSStackView stackViewWithViews:@[
        addFilesBtn, bgLabel, self.bgPopup, resLabel, self.resolutionPopup,
        self.nameField, self.startButton, self.pageLabel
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

#pragma mark - Bottom center: transition effect controls
    NSTextField *effectLabel = [self labelWithText:@"过渡效果" fontSize:11
                                             color:[NSColor colorWithCalibratedWhite:0.70 alpha:1.0]];
    self.effectPopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.effectPopup addItemsWithTitles:[FrameTransition effectTitles]];
    [self.effectPopup selectItemAtIndex:self.transitionEffect];
    self.effectPopup.target = self;
    self.effectPopup.action = @selector(changeTransitionEffect);
    self.effectPopup.translatesAutoresizingMaskIntoConstraints = NO;
    [self.effectPopup.widthAnchor constraintEqualToConstant:120].active = YES;

    NSTextField *angleLabel = [self labelWithText:@"方向" fontSize:11
                                            color:[NSColor colorWithCalibratedWhite:0.70 alpha:1.0]];
    self.anglePopup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [self.anglePopup addItemsWithTitles:@[@"0°", @"90°", @"180°", @"270°"]];
    self.anglePopup.target = self;
    self.anglePopup.action = @selector(changeTransitionAngle);
    self.anglePopup.enabled = [FrameTransition effectSupportsAngle:self.transitionEffect];
    self.anglePopup.translatesAutoresizingMaskIntoConstraints = NO;
    [self.anglePopup.widthAnchor constraintEqualToConstant:62].active = YES;

    NSTextField *fadeLabel = [self labelWithText:@"淡入时间" fontSize:11
                                           color:[NSColor colorWithCalibratedWhite:0.70 alpha:1.0]];
    self.durationField = [[NSTextField alloc] initWithFrame:NSZeroRect];
    self.durationField.stringValue = [NSString stringWithFormat:@"%.1f", self.transitionDuration];
    self.durationField.alignment = NSTextAlignmentRight;
    self.durationField.target = self;
    self.durationField.action = @selector(changeTransitionDuration);
    self.durationField.translatesAutoresizingMaskIntoConstraints = NO;
    [self.durationField.widthAnchor constraintEqualToConstant:44].active = YES;

    self.durationStepper = [[NSStepper alloc] initWithFrame:NSZeroRect];
    self.durationStepper.minValue = 0.1;
    self.durationStepper.maxValue = 5.0;
    self.durationStepper.increment = 0.1;
    [self.durationStepper setDoubleValue:self.transitionDuration];
    self.durationStepper.target = self;
    self.durationStepper.action = @selector(changeTransitionDurationFromStepper:);
    self.durationStepper.translatesAutoresizingMaskIntoConstraints = NO;

    NSTextField *secondsLabel = [self labelWithText:@"秒" fontSize:11
                                              color:[NSColor colorWithCalibratedWhite:0.70 alpha:1.0]];

    NSStackView *transitionBar = [NSStackView stackViewWithViews:@[
        effectLabel, self.effectPopup, angleLabel, self.anglePopup,
        fadeLabel, self.durationField, self.durationStepper, secondsLabel
    ]];
    transitionBar.orientation = NSUserInterfaceLayoutOrientationHorizontal;
    transitionBar.alignment = NSLayoutAttributeCenterY;
    transitionBar.spacing = 8;
    transitionBar.translatesAutoresizingMaskIntoConstraints = NO;

    self.statusLabel = [self labelWithText:@"就绪 · 可拖入文件/文件夹；点「+」新建列表，右键可重命名"
                                  fontSize:11 color:[NSColor colorWithCalibratedWhite:0.55 alpha:1.0]];
    self.statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;

    [contentArea addSubview:toolbar];
    [contentArea addSubview:leftCol];
    [contentArea addSubview:rightCol];
    [leftCol addSubview:self.currentTile];
    [leftCol addSubview:currentBar];
    [rightCol addSubview:self.nextTile];
    [rightCol addSubview:nextBar];
    [contentArea addSubview:stripTitle];
    [contentArea addSubview:self.thumbScroll];
    [contentArea addSubview:transitionBar];
    [contentArea addSubview:self.statusLabel];

    [NSLayoutConstraint activateConstraints:@[
        [sidebar.leadingAnchor constraintEqualToAnchor:root.leadingAnchor],
        [sidebar.topAnchor constraintEqualToAnchor:root.topAnchor],
        [sidebar.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],
        [sidebar.widthAnchor constraintEqualToConstant:240],

        [contentArea.leadingAnchor constraintEqualToAnchor:sidebar.trailingAnchor],
        [contentArea.trailingAnchor constraintEqualToAnchor:root.trailingAnchor],
        [contentArea.topAnchor constraintEqualToAnchor:root.topAnchor],
        [contentArea.bottomAnchor constraintEqualToAnchor:root.bottomAnchor],

        [sidebarHeader.topAnchor constraintEqualToAnchor:sidebar.topAnchor constant:12],
        [sidebarHeader.leadingAnchor constraintEqualToAnchor:sidebar.leadingAnchor constant:12],
        [sidebarHeader.trailingAnchor constraintEqualToAnchor:sidebar.trailingAnchor constant:-12],

        [listScroll.topAnchor constraintEqualToAnchor:sidebarHeader.bottomAnchor constant:10],
        [listScroll.leadingAnchor constraintEqualToAnchor:sidebar.leadingAnchor],
        [listScroll.trailingAnchor constraintEqualToAnchor:sidebar.trailingAnchor],
        [listScroll.bottomAnchor constraintEqualToAnchor:sidebarFooter.topAnchor constant:-8],

        [self.playlistTable.topAnchor constraintEqualToAnchor:listScroll.contentView.topAnchor],
        [self.playlistTable.leadingAnchor constraintEqualToAnchor:listScroll.contentView.leadingAnchor],
        [self.playlistTable.trailingAnchor constraintEqualToAnchor:listScroll.contentView.trailingAnchor],
        [self.playlistTable.widthAnchor constraintEqualToAnchor:listScroll.contentView.widthAnchor],

        [self.emptyHint.centerXAnchor constraintEqualToAnchor:sidebar.centerXAnchor],
        [self.emptyHint.centerYAnchor constraintEqualToAnchor:listScroll.centerYAnchor],

        [sidebarFooter.leadingAnchor constraintEqualToAnchor:sidebar.leadingAnchor constant:12],
        [sidebarFooter.trailingAnchor constraintEqualToAnchor:sidebar.trailingAnchor constant:-12],
        [sidebarFooter.bottomAnchor constraintEqualToAnchor:sidebar.bottomAnchor constant:-10],

        [toolbar.topAnchor constraintEqualToAnchor:contentArea.topAnchor constant:12],
        [toolbar.leadingAnchor constraintEqualToAnchor:contentArea.leadingAnchor constant:14],
        [toolbar.trailingAnchor constraintEqualToAnchor:contentArea.trailingAnchor constant:-14],
        [self.nameField.widthAnchor constraintEqualToConstant:140],

        [leftCol.topAnchor constraintEqualToAnchor:toolbar.bottomAnchor constant:12],
        [leftCol.leadingAnchor constraintEqualToAnchor:contentArea.leadingAnchor constant:14],
        [leftCol.bottomAnchor constraintEqualToAnchor:stripTitle.topAnchor constant:-10],
        [rightCol.topAnchor constraintEqualToAnchor:toolbar.bottomAnchor constant:12],
        [rightCol.leadingAnchor constraintEqualToAnchor:leftCol.trailingAnchor constant:12],
        [rightCol.trailingAnchor constraintEqualToAnchor:contentArea.trailingAnchor constant:-14],
        [rightCol.bottomAnchor constraintEqualToAnchor:stripTitle.topAnchor constant:-10],
        [leftCol.widthAnchor constraintEqualToAnchor:rightCol.widthAnchor multiplier:1.15],
        [leftCol.heightAnchor constraintGreaterThanOrEqualToConstant:220],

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

        [stripTitle.leadingAnchor constraintEqualToAnchor:contentArea.leadingAnchor constant:16],

        [self.thumbScroll.topAnchor constraintEqualToAnchor:stripTitle.bottomAnchor constant:4],
        [self.thumbScroll.leadingAnchor constraintEqualToAnchor:contentArea.leadingAnchor constant:14],
        [self.thumbScroll.trailingAnchor constraintEqualToAnchor:contentArea.trailingAnchor constant:-14],
        [self.thumbScroll.heightAnchor constraintEqualToConstant:148],

        [self.thumbStack.leadingAnchor constraintEqualToAnchor:self.thumbScroll.contentView.leadingAnchor constant:10],
        [self.thumbStack.topAnchor constraintEqualToAnchor:self.thumbScroll.contentView.topAnchor constant:4],
        [self.thumbStack.bottomAnchor constraintEqualToAnchor:self.thumbScroll.contentView.bottomAnchor constant:-4],
        [self.thumbStack.widthAnchor constraintGreaterThanOrEqualToAnchor:self.thumbScroll.contentView.widthAnchor constant:20],

        [transitionBar.topAnchor constraintEqualToAnchor:self.thumbScroll.bottomAnchor constant:8],
        [transitionBar.centerXAnchor constraintEqualToAnchor:contentArea.centerXAnchor],

        [self.statusLabel.topAnchor constraintEqualToAnchor:transitionBar.bottomAnchor constant:8],
        [self.statusLabel.leadingAnchor constraintEqualToAnchor:contentArea.leadingAnchor constant:16],
        [self.statusLabel.trailingAnchor constraintEqualToAnchor:contentArea.trailingAnchor constant:-16],
        [self.statusLabel.bottomAnchor constraintEqualToAnchor:contentArea.bottomAnchor constant:-8]
    ]];

    [self.window makeKeyAndOrderFront:nil];
    [NSApp activateIgnoringOtherApps:YES];
    [self refreshPlaylistUI];
    [self renderCurrent];

    // Auto-load the sample deck into a named entry so the layout is immediately visible.
    NSString *demo = [@"~/Downloads/PPTNDI_Test_10Slides.pptx" stringByExpandingTildeInPath];
    if ([[NSFileManager defaultManager] fileExistsAtPath:demo]) {
        [self importFiles:@[[NSURL fileURLWithPath:demo]]];
        PlaylistItem *item = [self currentItem];
        item.name = @"演示文稿";
        [self refreshPlaylistUI];
        [self setStatus:@"已自动加载 10 页测试文稿 · 可拖入文件或文件夹，点「+」新建空白列表"];
    }

    if (getenv("PPTNDI_DEBUG_LAYOUT")) {
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            NSLog(@"layout window=%@ sidebar=%@ current=%@ next=%@ scroll=%@ doc=%@ thumbs=%lu files=%lu",
                  NSStringFromRect(self.window.frame), NSStringFromRect(sidebar.frame),
                  NSStringFromRect(self.currentTile.frame), NSStringFromRect(self.nextTile.frame),
                  NSStringFromRect(self.thumbScroll.frame), NSStringFromRect(self.thumbStack.frame),
                  (unsigned long)self.thumbViews.count, (unsigned long)self.playlist.count);
        });
    }
}

#pragma mark - Playlist data source & delegate

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)self.playlist.count;
}

- (NSView *)tableView:(NSTableView *)tableView viewForTableColumn:(NSTableColumn *)tableColumn row:(NSInteger)row {
    PlaylistCellView *cell = [tableView makeViewWithIdentifier:@"PlaylistCell" owner:nil];
    if (!cell) {
        cell = [[PlaylistCellView alloc] initWithFrame:NSZeroRect];
        cell.identifier = @"PlaylistCell";
    }
    PlaylistItem *item = self.playlist[row];
    BOOL active = (row == self.selectedItemIndex);
    cell.nameField.stringValue = item.name;
    cell.detailLabel.stringValue = [NSString stringWithFormat:@"%@%@",
                                    active ? @"▶ " : @"", item.detailText];
    cell.active = active;
    __weak typeof(self) weakSelf = self;
    cell.onNameChanged = ^(NSString *name) {
        __strong typeof(weakSelf) self = weakSelf;
        item.name = name;
        [self setStatus:[NSString stringWithFormat:@"已重命名为「%@」", name]];
    };
    cell.toolTip = @"双击或右键重命名";
    return cell;
}

- (NSMenu *)playlistMenuForRow:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)self.playlist.count) return nil;
    if (row != self.selectedItemIndex) {
        self.selectedItemIndex = row;
        [self refreshPlaylistUI];
        [self rebuildThumbnails];
        [self renderCurrent];
    }
    NSMenu *menu = [[NSMenu alloc] init];
    [menu addItemWithTitle:@"重命名" action:@selector(renameSelectedItem:) keyEquivalent:@""];
    NSMenuItem *up = [menu addItemWithTitle:@"上移" action:@selector(moveItemUp:) keyEquivalent:@""];
    NSMenuItem *down = [menu addItemWithTitle:@"下移" action:@selector(moveItemDown:) keyEquivalent:@""];
    up.enabled = (row > 0);
    down.enabled = (row < (NSInteger)self.playlist.count - 1);
    [menu addItem:[NSMenuItem separatorItem]];
    [menu addItemWithTitle:@"清空此列表内容" action:@selector(clearSelectedItemPages:) keyEquivalent:@""];
    [menu addItemWithTitle:@"删除列表项" action:@selector(removeSelectedItem) keyEquivalent:@""];
    for (NSMenuItem *item in menu.itemArray) item.target = self;
    return menu;
}

- (void)selectPlaylistRow:(id)sender {
    NSInteger row = self.playlistTable.selectedRow;
    if (row < 0 || row >= (NSInteger)self.playlist.count) return;
    if (row == self.selectedItemIndex) return;
    self.selectedItemIndex = row;
    [self refreshPlaylistUI];
    [self rebuildThumbnails];
    [self renderCurrent];
    PlaylistItem *item = self.playlist[row];
    [self setStatus:[NSString stringWithFormat:@"当前列表：%@（%@）", item.name, item.detailText]];
}

- (void)refreshPlaylistUI {
    [self.playlistTable reloadData];
    if (self.selectedItemIndex >= 0 && self.selectedItemIndex < (NSInteger)self.playlist.count) {
        [self.playlistTable selectRowIndexes:[NSIndexSet indexSetWithIndex:self.selectedItemIndex]
                        byExtendingSelection:NO];
        [self.playlistTable scrollRowToVisible:self.selectedItemIndex];
    } else {
        [self.playlistTable deselectAll:nil];
    }
    self.playlistCountLabel.stringValue = [NSString stringWithFormat:@"%lu 个列表", (unsigned long)self.playlist.count];
    self.emptyHint.hidden = self.playlist.count > 0;
    self.removeButton.enabled = self.playlist.count > 0;
}

#pragma mark - Playlist actions

- (NSString *)uniqueItemName {
    NSMutableSet<NSString *> *names = [NSMutableSet set];
    for (PlaylistItem *item in self.playlist) [names addObject:item.name];
    NSInteger n = 1;
    while ([names containsObject:[NSString stringWithFormat:@"页面 %ld", (long)n]]) n++;
    return [NSString stringWithFormat:@"页面 %ld", (long)n];
}

- (void)addBlankItem {
    NSString *name = [self uniqueItemName];
    PlaylistItem *item = [[PlaylistItem alloc] initWithName:name];
    [self.playlist addObject:item];
    self.selectedItemIndex = (NSInteger)self.playlist.count - 1;
    [self refreshPlaylistUI];
    [self rebuildThumbnails];
    [self renderCurrent];
    [self setStatus:[NSString stringWithFormat:@"已新建空白列表「%@」· 点「添加文件」或直接拖入文件/文件夹", name]];
}

- (void)addFilesFromPanel {
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    NSArray<NSString *> *extensions = @[@"pptx", @"png", @"jpg", @"jpeg", @"tif", @"tiff", @"gif", @"bmp", @"webp", @"heic"];
    NSMutableArray<UTType *> *types = [NSMutableArray array];
    for (NSString *ext in extensions) {
        UTType *type = [UTType typeWithFilenameExtension:ext];
        if (type) [types addObject:type];
    }
    panel.allowedContentTypes = types;
    panel.allowsMultipleSelection = YES;
    panel.canChooseFiles = YES;
    panel.canChooseDirectories = NO;
    panel.prompt = @"添加";
    __weak typeof(self) weakSelf = self;
    [panel beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse result) {
        if (result != NSModalResponseOK) return;
        [weakSelf importFiles:panel.URLs];
    }];
}

- (BOOL)isSupportedFileURL:(NSURL *)url {
    static NSSet<NSString *> *extensions = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        extensions = [NSSet setWithArray:@[@"pptx", @"png", @"jpg", @"jpeg", @"tif", @"tiff", @"gif", @"bmp", @"webp", @"heic"]];
    });
    return [extensions containsObject:url.pathExtension.lowercaseString];
}

- (NSArray<NSURL *> *)supportedFilesInDirectory:(NSURL *)directory {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray<NSURL *> *result = [NSMutableArray array];
    NSDirectoryEnumerator *enumerator = [fm enumeratorAtURL:directory
                                includingPropertiesForKeys:@[NSURLIsDirectoryKey]
                                                   options:NSDirectoryEnumerationSkipsHiddenFiles
                                              errorHandler:nil];
    for (NSURL *url in enumerator) {
        NSNumber *isDir = nil;
        [url getResourceValue:&isDir forKey:NSURLIsDirectoryKey error:nil];
        if (isDir.boolValue) continue;
        if ([self isSupportedFileURL:url]) [result addObject:url];
    }
    [result sortUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];
    }];
    return result;
}

/// Imports files as pages into `item`; collects human-readable failures. Returns page count added.
- (NSInteger)importFiles:(NSArray<NSURL *> *)urls
                intoItem:(PlaylistItem *)item
                failures:(NSMutableArray<NSString *> *)failures {
    NSInteger startIndex = item.pages.count;
    NSInteger importedPages = 0;
    for (NSURL *url in urls) {
        if ([url.pathExtension.lowercaseString isEqualToString:@"pptx"]) {
            NSString *err = nil;
            NSDictionary *loaded = [SlideRenderer loadPPTXAtURL:url error:&err];
            if (!loaded) {
                [failures addObject:[NSString stringWithFormat:@"%@（%@）", url.lastPathComponent, err ?: @"解析失败"]];
                continue;
            }
            double cw = [loaded[@"canvasWidth"] doubleValue];
            double ch = [loaded[@"canvasHeight"] doubleValue];
            NSArray<NSArray<NSDictionary *> *> *slideDecks = loaded[@"slides"];
            for (NSArray<NSDictionary *> *slide in slideDecks) {
                [item.pages addObject:[PlaylistPage pageWithSlide:slide
                                                      canvasWidth:cw
                                                     canvasHeight:ch
                                                            source:url]];
                importedPages++;
            }
        } else {
            // renderPNGAtURL accepts any image format supported by NSImage.
            NSData *frame = [SlideRenderer renderPNGAtURL:url
                                               background:self.backgroundMode
                                                    width:self.outputWidth
                                                   height:self.outputHeight];
            if (!frame) {
                [failures addObject:[NSString stringWithFormat:@"%@（无法读取图片）", url.lastPathComponent]];
                continue;
            }
            [item.pages addObject:[PlaylistPage pageWithImageURL:url frame:frame]];
            importedPages++;
        }
    }
    if (importedPages > 0) item.pageIndex = startIndex;
    return importedPages;
}

/// Imports files into the currently selected playlist item (creates one if empty).
- (void)importFiles:(NSArray<NSURL *> *)urls {
    if (urls.count == 0) return;
    if (self.playlist.count == 0) {
        PlaylistItem *item = [[PlaylistItem alloc] initWithName:[self uniqueItemName]];
        [self.playlist addObject:item];
        self.selectedItemIndex = 0;
    }
    PlaylistItem *item = [self currentItem];
    NSMutableArray<NSString *> *failures = [NSMutableArray array];
    NSInteger importedPages = [self importFiles:urls intoItem:item failures:failures];
    [self refreshPlaylistUI];
    [self rebuildThumbnails];
    [self renderCurrent];

    if (importedPages == 0) {
        [self setStatus:[NSString stringWithFormat:@"导入失败：%@",
                         failures.count > 0 ? failures.firstObject : @"不支持的文件格式"]];
        return;
    }
    NSString *msg = [NSString stringWithFormat:@"已向「%@」导入 %ld 页（现共 %ld 页）",
                     item.name, (long)importedPages, (long)item.pages.count];
    if (failures.count > 0) {
        msg = [msg stringByAppendingFormat:@" · 跳过 %lu 个失败文件：%@",
               (unsigned long)failures.count, failures.firstObject];
    }
    [self setStatus:msg];
}

/// Handles files or folders dropped onto the window. A folder becomes a new
/// playlist item named after the folder, with its supported files expanded into pages.
- (void)handleDroppedURLs:(NSArray<NSURL *> *)urls {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableArray<NSString *> *notes = [NSMutableArray array];
    NSMutableArray<NSString *> *allFailures = [NSMutableArray array];

    for (NSURL *url in urls) {
        BOOL isDir = NO;
        if (![fm fileExistsAtPath:url.path isDirectory:&isDir]) continue;
        if (isDir) {
            PlaylistItem *item = [[PlaylistItem alloc] initWithName:url.lastPathComponent ?: @"文件夹"];
            [self.playlist addObject:item];
            self.selectedItemIndex = (NSInteger)self.playlist.count - 1;
            NSArray<NSURL *> *children = [self supportedFilesInDirectory:url];
            NSInteger pages = [self importFiles:children intoItem:item failures:allFailures];
            [notes addObject:[NSString stringWithFormat:@"「%@」展开 %ld 页", item.name, (long)pages]];
        } else {
            if (self.playlist.count == 0) {
                PlaylistItem *item = [[PlaylistItem alloc] initWithName:[self uniqueItemName]];
                [self.playlist addObject:item];
                self.selectedItemIndex = 0;
            }
            PlaylistItem *item = [self currentItem];
            NSInteger pages = [self importFiles:@[url] intoItem:item failures:allFailures];
            if (pages > 0) [notes addObject:[NSString stringWithFormat:@"%@（%ld 页）", url.lastPathComponent, (long)pages]];
        }
    }
    [self refreshPlaylistUI];
    [self rebuildThumbnails];
    [self renderCurrent];

    if (notes.count == 0) {
        [self setStatus:[NSString stringWithFormat:@"拖入内容无可用文件：%@",
                         allFailures.firstObject ?: @"仅支持 PPTX 与图片"]];
    } else {
        NSString *msg = [NSString stringWithFormat:@"已拖入：%@", [notes componentsJoinedByString:@"、"]];
        if (allFailures.count > 0) {
            msg = [msg stringByAppendingFormat:@" · 跳过 %lu 个失败文件：%@",
                   (unsigned long)allFailures.count, allFailures.firstObject];
        }
        [self setStatus:msg];
    }
}

- (void)renameSelectedItem:(id)sender {
    NSInteger row = self.selectedItemIndex;
    if (row < 0 || row >= (NSInteger)self.playlist.count) return;
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        [self.playlistTable scrollRowToVisible:row];
        PlaylistCellView *cell = (PlaylistCellView *)[self.playlistTable viewAtColumn:0 row:row makeIfNecessary:YES];
        [cell beginEditing];
    });
}

- (void)moveSelectedItemBy:(NSInteger)delta {
    NSInteger row = self.selectedItemIndex;
    NSInteger target = row + delta;
    if (row < 0 || target < 0 || target >= (NSInteger)self.playlist.count) return;
    PlaylistItem *item = self.playlist[row];
    [self.playlist removeObjectAtIndex:row];
    [self.playlist insertObject:item atIndex:target];
    self.selectedItemIndex = target;
    [self refreshPlaylistUI];
    [self rebuildThumbnails];
    [self renderCurrent];
}

- (void)moveItemUp:(id)sender { [self moveSelectedItemBy:-1]; }
- (void)moveItemDown:(id)sender { [self moveSelectedItemBy:1]; }

- (void)clearSelectedItemPages:(id)sender {
    PlaylistItem *item = [self currentItem];
    if (!item || item.pages.count == 0) return;
    [item.pages removeAllObjects];
    item.pageIndex = 0;
    [self refreshPlaylistUI];
    [self rebuildThumbnails];
    [self renderCurrent];
    [self setStatus:[NSString stringWithFormat:@"已清空「%@」的内容", item.name]];
}

- (void)removeSelectedItem {
    NSInteger row = self.playlistTable.selectedRow;
    if (row < 0 || row >= (NSInteger)self.playlist.count) return;
    NSString *name = self.playlist[row].name;
    [self.playlist removeObjectAtIndex:row];
    if (self.selectedItemIndex >= (NSInteger)self.playlist.count) {
        self.selectedItemIndex = (NSInteger)self.playlist.count - 1;
    }
    if (self.selectedItemIndex < 0) self.selectedItemIndex = 0;
    [self refreshPlaylistUI];
    [self rebuildThumbnails];
    [self renderCurrent];
    [self setStatus:[NSString stringWithFormat:@"已删除列表项：%@", name]];
}

- (void)clearPlaylist {
    if (self.playlist.count == 0) return;
    [self.playlist removeAllObjects];
    self.selectedItemIndex = 0;
    [self refreshPlaylistUI];
    [self rebuildThumbnails];
    [self renderCurrent];
    [self setStatus:@"已清空全部列表"];
}

#pragma mark - Transition controls

- (void)changeTransitionEffect {
    self.transitionEffect = (TransitionEffect)self.effectPopup.indexOfSelectedItem;
    self.anglePopup.enabled = [FrameTransition effectSupportsAngle:self.transitionEffect];
    [self.transition finishImmediately];
    [self setStatus:[NSString stringWithFormat:@"过渡效果：%@", self.effectPopup.titleOfSelectedItem]];
}

- (void)changeTransitionAngle {
    self.transitionAngle = (CGFloat)self.anglePopup.indexOfSelectedItem * (CGFloat)M_PI / 2.0;
    [self setStatus:[NSString stringWithFormat:@"过渡方向：%@", self.anglePopup.titleOfSelectedItem]];
}

- (void)changeResolution {
    NSArray<NSString *> *parts = [self.resolutionPopup.titleOfSelectedItem componentsSeparatedByString:@" × "];
    if (parts.count != 2) return;
    int w = parts[0].intValue;
    int h = parts[1].intValue;
    if (w <= 0 || h <= 0 || (w == self.outputWidth && h == self.outputHeight)) return;

    BOOL wasRunning = self.sender.isRunning;
    if (wasRunning) [self.sender stop];
    self.outputWidth = w;
    self.outputHeight = h;
    self.transition = [[FrameTransition alloc] initWithWidth:w height:h];
    [self createSenderWithWidth:w height:h];

    if (wasRunning) {
        NSString *name = [self.nameField.stringValue stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSString *err = nil;
        if ([self.sender startWithName:(name.length > 0 ? name : @"PPT-NDI Mac") error:&err]) {
            self.startButton.title = @"停止 NDI 发送";
        } else {
            wasRunning = NO;
            self.startButton.title = @"启动 NDI 发送";
            [self setStatus:[NSString stringWithFormat:@"切换分辨率后重启发送失败：%@", err]];
            return;
        }
    }
    for (PlaylistItem *item in self.playlist) {
        for (PlaylistPage *page in item.pages) {
            if (!page.isPPTXPage) {
                NSData *frame = [SlideRenderer renderPNGAtURL:page.sourceURL
                                                   background:self.backgroundMode
                                                        width:w height:h];
                if (frame) page.imageFrame = frame;
            }
        }
    }
    [self rebuildThumbnails];
    [self renderCurrent];
    [self setStatus:[NSString stringWithFormat:@"NDI 输出分辨率：%d × %d%@", w, h,
                     wasRunning ? @"（发送中已切换）" : @""]];
}

- (void)changeTransitionDurationFromStepper:(NSStepper *)stepper {
    self.durationField.stringValue = [NSString stringWithFormat:@"%.1f", [stepper doubleValue]];
    [self commitTransitionDuration];
}

- (void)changeTransitionDuration {
    [self commitTransitionDuration];
}

- (void)commitTransitionDuration {
    double v = self.durationField.stringValue.doubleValue;
    if (v < 0.1) v = 0.1;
    if (v > 5.0) v = 5.0;
    self.transitionDuration = v;
    self.durationField.stringValue = [NSString stringWithFormat:@"%.1f", v];
    [self.durationStepper setDoubleValue:v];
    [self setStatus:[NSString stringWithFormat:@"淡入时间：%.1f 秒", v]];
}

- (void)startPreviewTransitionTimer {
    if (self.previewTransitionTimer.valid) return;
    self.previewTransitionTimer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30.0
                                                                  target:self
                                                                selector:@selector(updatePreviewTransition:)
                                                                userInfo:nil repeats:YES];
}

- (void)updatePreviewTransition:(NSTimer *)timer {
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSData *frame = [self.transition frameForTime:now];
    if (!self.transition.active) {
        [timer invalidate];
        self.previewTransitionTimer = nil;
        [self.frameLock lock];
        frame = self.currentFrame;
        [self.frameLock unlock];
    }
    self.currentTile.image = [SlideRenderer previewImageFromRGBA:frame
                                                           width:self.outputWidth
                                                          height:self.outputHeight];
    [self.currentTile setNeedsDisplay:YES];
}

#pragma mark - Preview & rendering

- (nullable PlaylistItem *)currentItem {
    if (self.selectedItemIndex < 0 || self.selectedItemIndex >= (NSInteger)self.playlist.count) return nil;
    return self.playlist[self.selectedItemIndex];
}

- (NSInteger)pageCount {
    return [self currentItem].pageCount;
}

- (NSInteger)currentIndex {
    return [self currentItem].pageIndex;
}

- (void)setCurrentIndex:(NSInteger)index {
    PlaylistItem *item = [self currentItem];
    if (!item) return;
    NSInteger count = item.pageCount;
    item.pageIndex = count == 0 ? 0 : MIN(MAX(0, index), count - 1);
}

- (nullable NSData *)frameAtIndex:(NSInteger)index width:(int)width height:(int)height {
    PlaylistItem *item = [self currentItem];
    if (!item || index < 0 || index >= (NSInteger)item.pages.count) return nil;
    PlaylistPage *page = item.pages[index];
    if (page.isPPTXPage) {
        return [SlideRenderer renderSlide:page.slideItems
                             canvasWidth:page.canvasWidthEMU
                            canvasHeight:page.canvasHeightEMU
                               background:self.backgroundMode
                                    width:width height:height];
    }
    if (page.imageFrame && width == self.outputWidth && height == self.outputHeight) {
        return page.imageFrame;
    }
    return [SlideRenderer renderPNGAtURL:page.sourceURL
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

    NSData *frame = [self frameAtIndex:self.currentIndex
                                 width:self.outputWidth
                                height:self.outputHeight];
    if (!frame) {
        frame = [SlideRenderer renderSlide:nil
                              canvasWidth:12192000.0
                             canvasHeight:6858000.0
                                background:self.backgroundMode
                                     width:self.outputWidth
                                    height:self.outputHeight];
    }
    [self.frameLock lock];
    NSData *previousFrame = self.currentFrame;
    self.currentFrame = frame;
    [self.frameLock unlock];
    [self.transition startFromFrame:previousFrame
                           toFrame:frame
                          duration:self.transitionDuration
                            effect:self.transitionEffect
                        background:self.backgroundMode
                             angle:self.transitionAngle];

    self.currentTile.image = [SlideRenderer previewImageFromRGBA:frame
                                                           width:self.outputWidth
                                                          height:self.outputHeight];
    if (self.transition.active) [self startPreviewTransitionTimer];
    if (self.currentIndex + 1 < count) {
        NSData *nextFrame = [self frameAtIndex:self.currentIndex + 1
                                         width:self.outputWidth
                                        height:self.outputHeight];
        self.nextTile.image = [SlideRenderer previewImageFromRGBA:nextFrame
                                                            width:self.outputWidth
                                                           height:self.outputHeight];
    } else {
        self.nextTile.image = nil;
    }
    [self.currentTile setNeedsDisplay:YES];
    [self.nextTile setNeedsDisplay:YES];

    self.pageLabel.stringValue = [NSString stringWithFormat:@"SLIDE %ld / %ld",
                                  (long)(count == 0 ? 0 : self.currentIndex + 1), (long)count];
    [self updateThumbnailSelection];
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
    for (PlaylistItem *item in self.playlist) {
        for (PlaylistPage *page in item.pages) {
            if (!page.isPPTXPage) {
                NSData *frame = [SlideRenderer renderPNGAtURL:page.sourceURL
                                                   background:self.backgroundMode
                                                        width:self.outputWidth
                                                       height:self.outputHeight];
                if (frame) page.imageFrame = frame;
            }
        }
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
                         self.sender.sourceName, self.outputWidth, self.outputHeight]];
    } else {
        [self setStatus:[NSString stringWithFormat:@"启动失败：%@", err]];
    }
}

- (void)setStatus:(NSString *)text {
    self.statusLabel.stringValue = text;
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [self.previewTransitionTimer invalidate];
    self.previewTransitionTimer = nil;
    [self.sender stop];
}

@end
