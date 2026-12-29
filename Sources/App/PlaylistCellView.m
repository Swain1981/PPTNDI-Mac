#import "PlaylistCellView.h"

static NSColor *PlaylistAccent(void) {
    return [NSColor colorWithCalibratedRed:0.12 green:0.48 blue:1.0 alpha:1.0];
}

/// Non-editable text fields must not capture clicks from the table view,
/// otherwise double-click and right-click on the row stop working.
@interface PlaylistNameField : NSTextField
@end

@implementation PlaylistNameField
- (BOOL)acceptsFirstResponder { return self.editable; }
- (NSView *)hitTest:(NSPoint)point {
    return self.editable ? [super hitTest:point] : nil;
}
@end

@interface PlaylistCellView ()
@property (nonatomic, copy, nullable) NSString *editingOriginalName;
@property (nonatomic, assign) BOOL editing;
@property (nonatomic, assign) BOOL ignoreEndEditing;
@end

@implementation PlaylistCellView

- (BOOL)isFlipped { return YES; }

- (instancetype)initWithFrame:(NSRect)frameRect {
    self = [super initWithFrame:frameRect];
    if (self) {
        self.wantsLayer = YES;

        _nameField = [[PlaylistNameField alloc] initWithFrame:NSZeroRect];
        _nameField.font = [NSFont systemFontOfSize:12 weight:NSFontWeightMedium];
        _nameField.lineBreakMode = NSLineBreakByTruncatingMiddle;
        _nameField.usesSingleLineMode = YES;
        _nameField.bordered = NO;
        _nameField.drawsBackground = NO;
        _nameField.editable = NO;
        _nameField.selectable = NO;
        _nameField.delegate = self;
        _nameField.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_nameField];

        _detailLabel = [NSTextField labelWithString:@""];
        _detailLabel.refusesFirstResponder = YES;
        _detailLabel.font = [NSFont systemFontOfSize:10 weight:NSFontWeightRegular];
        _detailLabel.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_detailLabel];

        [NSLayoutConstraint activateConstraints:@[
            [_nameField.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [_nameField.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],
            [_nameField.topAnchor constraintEqualToAnchor:self.topAnchor constant:7],

            [_detailLabel.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:14],
            [_detailLabel.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],
            [_detailLabel.topAnchor constraintEqualToAnchor:_nameField.bottomAnchor constant:2]
        ]];
    }
    return self;
}

- (void)setActive:(BOOL)active {
    _active = active;
    self.nameField.textColor = active ? [NSColor whiteColor]
        : [NSColor colorWithCalibratedWhite:0.86 alpha:1.0];
    self.detailLabel.textColor = active ? [NSColor colorWithCalibratedRed:0.68 green:0.82 blue:1.0 alpha:1.0]
        : [NSColor colorWithCalibratedWhite:0.48 alpha:1.0];
    [self setNeedsDisplay:YES];
}

- (void)beginEditing {
    if (self.editing) return;
    self.editing = YES;
    self.editingOriginalName = self.nameField.stringValue;
    self.ignoreEndEditing = YES;
    self.nameField.editable = YES;
    self.nameField.selectable = YES;
    self.nameField.bordered = YES;
    self.nameField.drawsBackground = YES;
    self.nameField.backgroundColor = [NSColor colorWithCalibratedWhite:0.16 alpha:1.0];
    self.nameField.textColor = [NSColor whiteColor];
    [self.window makeFirstResponder:self.nameField];
    [self.nameField selectText:nil];
    self.ignoreEndEditing = NO;
}

- (void)controlTextDidEndEditing:(NSNotification *)note {
    // Setting `editable = YES` itself can emit a spurious end-editing notification.
    if (!self.editing || self.ignoreEndEditing) return;
    self.editing = NO;
    NSInteger movement = [note.userInfo[@"NSTextMovement"] integerValue];
    BOOL cancelled = (movement == NSCancelTextMovement);
    NSString *name = self.nameField.stringValue;
    if (cancelled) {
        name = self.editingOriginalName ?: name;
    } else {
        name = [name stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (name.length == 0) name = self.editingOriginalName ?: @"未命名";
    }
    self.nameField.stringValue = name;

    self.nameField.editable = NO;
    self.nameField.selectable = NO;
    self.nameField.bordered = NO;
    self.nameField.drawsBackground = NO;
    self.editingOriginalName = nil;
    [self setActive:self.active];

    if (!cancelled && self.onNameChanged) self.onNameChanged(name);
}

- (void)drawRect:(NSRect)dirtyRect {
    NSRect bounds = self.bounds;
    if (self.active) {
        [[PlaylistAccent() colorWithAlphaComponent:0.24] setFill];
        NSRectFill(bounds);
        [PlaylistAccent() setFill];
        NSRectFill(NSMakeRect(0, 0, 3, NSHeight(bounds)));
    }
}

@end
