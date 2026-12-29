#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Table row showing an editable playlist item name, type and page count.
@interface PlaylistCellView : NSTableCellView <NSTextFieldDelegate>

@property (nonatomic, strong) NSTextField *nameField;
@property (nonatomic, strong) NSTextField *detailLabel;
/// YES for the item currently shown in the preview area.
@property (nonatomic, assign) BOOL active;
@property (nonatomic, copy, nullable) void (^onNameChanged)(NSString *name);

- (void)beginEditing;

@end

NS_ASSUME_NONNULL_END
