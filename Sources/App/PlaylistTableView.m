#import "PlaylistTableView.h"

@implementation PlaylistTableView

- (NSMenu *)menuForEvent:(NSEvent *)event {
    NSPoint point = [self convertPoint:event.locationInWindow fromView:nil];
    NSInteger row = [self rowAtPoint:point];
    if (row < 0 || row >= (NSInteger)self.numberOfRows) return nil;
    if (row != self.selectedRow) {
        [self selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
    }
    return self.contextMenuForRow ? self.contextMenuForRow(row) : nil;
}

- (void)rightMouseDown:(NSEvent *)event {
    NSMenu *menu = [self menuForEvent:event];
    if (menu) {
        [NSMenu popUpContextMenu:menu withEvent:event forView:self];
        return;
    }
    [super rightMouseDown:event];
}

@end
