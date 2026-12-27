#import "SlideRenderer.h"

static NSString *LocalName(NSString *name) {
    NSRange r = [name rangeOfString:@":"];
    return r.location == NSNotFound ? name : [name substringFromIndex:r.location + 1];
}

#pragma mark - Lightweight XML parser helpers

@interface AttrXMLParser : NSObject <NSXMLParserDelegate>
@property (nonatomic, copy) void (^onStart)(NSString *name, NSDictionary<NSString *, NSString *> *attrs);
@end

@implementation AttrXMLParser
- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName
  namespaceURI:(nullable NSString *)namespaceURI qualifiedName:(nullable NSString *)qName
    attributes:(NSDictionary<NSString *, NSString *> *)attributeDict {
    if (self.onStart) self.onStart(LocalName(elementName), attributeDict);
}
@end

@interface SlideXMLParser : NSObject <NSXMLParserDelegate>
@property (nonatomic, strong) NSMutableArray<NSDictionary *> *items;
@property (nonatomic, strong, nullable) NSMutableDictionary *current;
@property (nonatomic, assign) BOOL inText;
@property (nonatomic, strong) NSMutableString *textBuffer;
@end

@implementation SlideXMLParser
- (instancetype)init {
    self = [super init];
    if (self) {
        _items = [NSMutableArray array];
        _textBuffer = [NSMutableString string];
    }
    return self;
}

- (void)parser:(NSXMLParser *)parser didStartElement:(NSString *)elementName
  namespaceURI:(nullable NSString *)namespaceURI qualifiedName:(nullable NSString *)qName
    attributes:(NSDictionary<NSString *, NSString *> *)attributeDict {
    NSString *local = LocalName(elementName);
    if ([local isEqualToString:@"sp"]) {
        self.current = [NSMutableDictionary dictionaryWithDictionary:@{
            @"x": @0.0, @"y": @0.0, @"w": @0.0, @"h": @0.0,
            @"text": @"", @"fontSize": @24.0
        }];
    } else if (self.current) {
        if ([local isEqualToString:@"off"]) {
            self.current[@"x"] = @([attributeDict[@"x"] doubleValue]);
            self.current[@"y"] = @([attributeDict[@"y"] doubleValue]);
        } else if ([local isEqualToString:@"ext"]) {
            self.current[@"w"] = @([attributeDict[@"cx"] doubleValue]);
            self.current[@"h"] = @([attributeDict[@"cy"] doubleValue]);
        } else if ([local isEqualToString:@"srgbClr"] && attributeDict[@"val"]) {
            self.current[@"fill"] = attributeDict[@"val"];
        } else if (([local isEqualToString:@"rPr"] || [local isEqualToString:@"defRPr"]) &&
                   attributeDict[@"sz"]) {
            self.current[@"fontSize"] = @([attributeDict[@"sz"] doubleValue] / 100.0);
        } else if ([local isEqualToString:@"t"]) {
            self.inText = YES;
            [self.textBuffer setString:@""];
        }
    }
}

- (void)parser:(NSXMLParser *)parser foundCharacters:(NSString *)string {
    if (self.inText) [self.textBuffer appendString:string];
}

- (void)parser:(NSXMLParser *)parser didEndElement:(NSString *)elementName
  namespaceURI:(nullable NSString *)namespaceURI qualifiedName:(nullable NSString *)qName {
    NSString *local = LocalName(elementName);
    if ([local isEqualToString:@"t"] && self.current) {
        NSString *old = self.current[@"text"];
        self.current[@"text"] = [old stringByAppendingString:self.textBuffer];
        self.inText = NO;
    }
    if ([local isEqualToString:@"sp"] && self.current) {
        if ([self.current[@"text"] length] > 0 || [self.current[@"w"] doubleValue] > 0) {
            [self.items addObject:[self.current copy]];
        }
        self.current = nil;
    }
}
@end

#pragma mark - Drawing helpers

static BOOL IsDarkHex(NSString *hex) {
    if (hex.length != 6) return NO;
    unsigned int rgb = 0;
    [[NSScanner scannerWithString:hex] scanHexInt:&rgb];
    double r = ((rgb >> 16) & 0xFF) / 255.0;
    double g = ((rgb >> 8) & 0xFF) / 255.0;
    double b = (rgb & 0xFF) / 255.0;
    return (0.2126 * r + 0.7152 * g + 0.0722 * b) < 0.55;
}

// AppKit's -drawInRect: needs an active NSGraphicsContext, otherwise nothing
// is drawn into a bare CGContextRef. The rect is in the CGContext coordinate
// space (bottom-left origin), matching CGContextFillRect.
static void DrawTextInCGRect(CGContextRef ctx, NSString *text, CGRect rect,
                             CGFloat fontPx, NSColor *color) {
    if (!ctx || text.length == 0 || rect.size.width < 4 || rect.size.height < 4 || fontPx < 4) return;
    NSGraphicsContext *gctx = [NSGraphicsContext graphicsContextWithCGContext:ctx flipped:NO];
    [NSGraphicsContext saveGraphicsState];
    [NSGraphicsContext setCurrentContext:gctx];
    NSAttributedString *str = [[NSAttributedString alloc] initWithString:text attributes:@{
        NSFontAttributeName: [NSFont systemFontOfSize:fontPx weight:NSFontWeightMedium],
        NSForegroundColorAttributeName: color
    }];
    [str drawInRect:NSInsetRect(rect, 2, 2)];
    [NSGraphicsContext restoreGraphicsState];
}

#pragma mark - SlideRenderer

@implementation SlideRenderer

+ (int)defaultWidth { return 1280; }
+ (int)defaultHeight { return 720; }

+ (nullable NSDictionary *)loadPPTXAtURL:(NSURL *)url error:(NSString * _Nullable * _Nullable)errorMessage {
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                     [NSString stringWithFormat:@"pptndi-%@", [[NSUUID UUID] UUIDString]]];
    [[NSFileManager defaultManager] createDirectoryAtPath:tmp
                              withIntermediateDirectories:YES attributes:nil error:nil];

    NSTask *ditto = [[NSTask alloc] init];
    ditto.launchPath = @"/usr/bin/ditto";
    ditto.arguments = @[@"-x", @"-k", url.path, tmp];
    @try {
        [ditto launch];
        [ditto waitUntilExit];
    } @catch (NSException *e) {
        if (errorMessage) *errorMessage = [NSString stringWithFormat:@"解压失败: %@", e.reason];
        return nil;
    }
    if (ditto.terminationStatus != 0) {
        if (errorMessage) *errorMessage = @"ditto 解压 PPTX 失败";
        return nil;
    }

    NSString *root = [tmp stringByAppendingPathComponent:@"ppt"];
    NSString *presPath = [root stringByAppendingPathComponent:@"presentation.xml"];
    if (![[NSFileManager defaultManager] fileExistsAtPath:presPath]) {
        if (errorMessage) *errorMessage = @"不是有效的 PPTX：缺少 ppt/presentation.xml";
        return nil;
    }

    NSMutableArray<NSString *> *relIds = [NSMutableArray array];
    __block double canvasW = 12192000.0, canvasH = 6858000.0;
    AttrXMLParser *presParser = [[AttrXMLParser alloc] init];
    presParser.onStart = ^(NSString *name, NSDictionary *attrs) {
        if ([name isEqualToString:@"sldId"] && attrs[@"r:id"]) [relIds addObject:attrs[@"r:id"]];
        if ([name isEqualToString:@"sldSz"] && attrs[@"cx"] && attrs[@"cy"]) {
            canvasW = [attrs[@"cx"] doubleValue];
            canvasH = [attrs[@"cy"] doubleValue];
        }
    };
    NSXMLParser *xml = [[NSXMLParser alloc] initWithContentsOfURL:[NSURL fileURLWithPath:presPath]];
    xml.delegate = presParser;
    [xml parse];

    NSMutableDictionary<NSString *, NSString *> *relMap = [NSMutableDictionary dictionary];
    NSString *relsPath = [root stringByAppendingPathComponent:@"_rels/presentation.xml.rels"];
    if ([[NSFileManager defaultManager] fileExistsAtPath:relsPath]) {
        AttrXMLParser *relsParser = [[AttrXMLParser alloc] init];
        relsParser.onStart = ^(NSString *name, NSDictionary *attrs) {
            if ([name isEqualToString:@"Relationship"] && attrs[@"Id"] && attrs[@"Target"]) {
                relMap[attrs[@"Id"]] = attrs[@"Target"];
            }
        };
        NSXMLParser *rxml = [[NSXMLParser alloc] initWithContentsOfURL:[NSURL fileURLWithPath:relsPath]];
        rxml.delegate = relsParser;
        [rxml parse];
    }

    NSMutableArray<NSArray<NSDictionary *> *> *slides = [NSMutableArray array];
    for (NSString *relId in relIds) {
        NSString *target = relMap[relId];
        if (!target) continue;
        NSString *relPath = [target hasPrefix:@"/"] ? [target substringFromIndex:1] : target;
        if (![relPath hasPrefix:@"ppt/"]) relPath = [@"ppt/" stringByAppendingString:relPath];
        NSString *slidePath = [tmp stringByAppendingPathComponent:relPath];
        if (![[NSFileManager defaultManager] fileExistsAtPath:slidePath]) continue;

        SlideXMLParser *sp = [[SlideXMLParser alloc] init];
        NSXMLParser *sxml = [[NSXMLParser alloc] initWithContentsOfURL:[NSURL fileURLWithPath:slidePath]];
        sxml.delegate = sp;
        [sxml parse];
        [slides addObject:[sp.items copy]];
    }

    return @{ @"slides": slides, @"canvasWidth": @(canvasW), @"canvasHeight": @(canvasH) };
}

+ (void)fillBackground:(BackgroundMode)mode inContext:(CGContextRef)ctx width:(int)width height:(int)height {
    if (mode == BackgroundModeTransparent) return;
    CGContextSetFillColorWithColor(ctx, (mode == BackgroundModeWhite ? [NSColor whiteColor] : [NSColor blackColor]).CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, width, height));
}

+ (NSData *)renderSlide:(nullable NSArray<NSDictionary *> *)items
           canvasWidth:(double)canvasWidth
          canvasHeight:(double)canvasHeight
             background:(BackgroundMode)mode
                  width:(int)width
                 height:(int)height {
    CGContextRef ctx = CGBitmapContextCreate(NULL, width, height, 8, (NSUInteger)(width * 4),
                                             CGColorSpaceCreateDeviceRGB(), (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (!ctx) return [NSMutableData dataWithLength:(NSUInteger)(width * height * 4)];
    CGContextSetAllowsAntialiasing(ctx, true);
    [self fillBackground:mode inContext:ctx width:width height:height];

    double s = MIN(width / canvasWidth, height / canvasHeight);

    for (NSDictionary *item in items) {
        double x = [item[@"x"] doubleValue] * s;
        double w = [item[@"w"] doubleValue] * s;
        double h = [item[@"h"] doubleValue] * s;
        double y = height - ([item[@"y"] doubleValue] * s + h);
        CGRect rect = CGRectMake(x, y, MAX(w, 1), MAX(h, 1));

        NSString *hex = item[@"fill"];
        // Background mode only fills the output canvas underneath the slide;
        // slide text color depends solely on its own shape fill (dark fill -> white text).
        NSColor *textColor = [NSColor blackColor];
        if (hex.length == 6) {
            unsigned int rgb = 0;
            [[NSScanner scannerWithString:hex] scanHexInt:&rgb];
            NSColor *fill = [NSColor colorWithCalibratedRed:((rgb >> 16) & 0xFF) / 255.0
                                                     green:((rgb >> 8) & 0xFF) / 255.0
                                                      blue:(rgb & 0xFF) / 255.0
                                                     alpha:1.0];
            CGContextSetFillColorWithColor(ctx, fill.CGColor);
            CGContextFillRect(ctx, rect);
            textColor = IsDarkHex(hex) ? [NSColor whiteColor] : [NSColor blackColor];
        }

        NSString *text = item[@"text"];
        if (text.length > 0) {
            // PPTX sz is in hundredths of a point; 1 pt = 12700 EMU.
            CGFloat fontPx = [item[@"fontSize"] doubleValue] * 12700.0 * s * 0.85;
            fontPx = MAX(9.0, MIN(fontPx, rect.size.height * 0.9));
            DrawTextInCGRect(ctx, text, rect, fontPx, textColor);
        }
    }

    NSData *out = [NSData dataWithBytes:CGBitmapContextGetData(ctx) length:(NSUInteger)(width * height * 4)];
    CGContextRelease(ctx);
    return out;
}

+ (nullable NSData *)renderPNGAtURL:(NSURL *)url
                         background:(BackgroundMode)mode
                              width:(int)width
                             height:(int)height {
    NSImage *image = [[NSImage alloc] initWithContentsOfURL:url];
    if (!image) return nil;
    CGImageRef cg = [image CGImageForProposedRect:NULL context:nil hints:nil];
    if (!cg) return nil;

    CGContextRef ctx = CGBitmapContextCreate(NULL, width, height, 8, (NSUInteger)(width * 4),
                                             CGColorSpaceCreateDeviceRGB(), (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (!ctx) return nil;
    [self fillBackground:mode inContext:ctx width:width height:height];
    double scale = MIN((double)width / CGImageGetWidth(cg), (double)height / CGImageGetHeight(cg));
    double dw = CGImageGetWidth(cg) * scale;
    double dh = CGImageGetHeight(cg) * scale;
    CGContextDrawImage(ctx, CGRectMake((width - dw) / 2, (height - dh) / 2, dw, dh), cg);
    NSData *out = [NSData dataWithBytes:CGBitmapContextGetData(ctx) length:(NSUInteger)(width * height * 4)];
    CGContextRelease(ctx);
    return out;
}

+ (NSData *)demoFrameWithBackground:(BackgroundMode)mode width:(int)width height:(int)height {
    CGContextRef ctx = CGBitmapContextCreate(NULL, width, height, 8, (NSUInteger)(width * 4),
                                             CGColorSpaceCreateDeviceRGB(), (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    if (!ctx) return [NSMutableData dataWithLength:(NSUInteger)(width * height * 4)];
    [self fillBackground:mode inContext:ctx width:width height:height];

    CGContextSetFillColorWithColor(ctx, [NSColor colorWithCalibratedRed:0.06 green:0.35 blue:0.75 alpha:0.85].CGColor);
    CGContextFillRect(ctx, CGRectMake(80, 80, 760, 140));

    // Blue bar occupies top y=80..220 -> CG y=500..640.
    DrawTextInCGRect(ctx, @"PPT-NDI Mac  原型骨架", CGRectMake(110, 537, 700, 55),
                     38.0, [NSColor whiteColor]);
    DrawTextInCGRect(ctx, @"透明背景 RGBA · 30 fps · NDI 自动发现", CGRectMake(110, 596, 700, 30),
                     20.0, [NSColor colorWithCalibratedWhite:1.0 alpha:0.9]);

    NSData *out = [NSData dataWithBytes:CGBitmapContextGetData(ctx) length:(NSUInteger)(width * height * 4)];
    CGContextRelease(ctx);
    return out;
}

+ (nullable NSImage *)previewImageFromRGBA:(NSData *)rgba width:(int)width height:(int)height {
    if (rgba.length != (NSUInteger)(width * height * 4)) return nil;
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)rgba);
    CGImageRef cg = CGImageCreate(width, height, 8, 32, (NSUInteger)(width * 4),
                                  CGColorSpaceCreateDeviceRGB(), (CGBitmapInfo)kCGImageAlphaPremultipliedLast,
                                  provider, NULL, true, kCGRenderingIntentDefault);
    CGDataProviderRelease(provider);
    if (!cg) return nil;
    NSImage *img = [[NSImage alloc] initWithCGImage:cg size:NSMakeSize(width, height)];
    CGImageRelease(cg);
    return img;
}

@end
