#import <Cocoa/Cocoa.h>
#import <CoreText/CoreText.h>

static int formatScore(char *out, const char *format, unsigned a, unsigned b) {
    return snprintf(out, 256, format, a, b);
}

#include "game.h"

static CGContextRef context(unsigned dc) {
    bool strip = dc == Banner;
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    int width = strip ? 544 : Width;
    CGContextRef ctx = CGBitmapContextCreate(
        strip ? (void *)banner : (void *)back, width, strip ? 16 : Height, 8, width * 4, rgb,
        kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(rgb);
    return ctx;
}

static CGImageRef screenImage(void) {
    CGDataProviderRef data = CGDataProviderCreateWithData(NULL, screen, sizeof(screen), NULL);
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    CGImageRef image = CGImageCreate(Width, Height, 8, 32, Width * 4, rgb,
                                     kCGImageAlphaNoneSkipFirst | kCGBitmapByteOrder32Little, data,
                                     NULL, false, kCGRenderingIntentDefault);
    CGColorSpaceRelease(rgb);
    CGDataProviderRelease(data);
    return image;
}

static void paintText(unsigned dc, uint8_t *bytes, int len, int x, int y, int size, int width) {
    NSString *s = [[NSString alloc] initWithBytes:bytes
                                           length:len
                                         encoding:NSShiftJISStringEncoding];
    if (!s)
        return;
    CTFontRef font = CTFontCreateWithName(CFSTR("HiraginoSans-W5"), size * 0.94, NULL);
    NSDictionary *attrs = @{
        (__bridge id)kCTFontAttributeName : (__bridge id)font,
        (__bridge id)kCTForegroundColorFromContextAttributeName : @YES
    };
    NSAttributedString *text = [[NSAttributedString alloc] initWithString:s attributes:attrs];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)text);
    CGFloat advance = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
    CGContextRef ctx = context(dc);
    if (dc == Banner)
        CGContextClipToRect(ctx, CGRectMake(x, 0, width, 16));
    CGContextSetRGBFillColor(ctx, 1, 1, 1, 1);
    CGContextTranslateCTM(ctx, x, (dc == Banner ? 16 : Height) - y - size * 0.83);
    if (advance > 0)
        CGContextScaleCTM(ctx, width / advance, 1);
    CGContextSetTextPosition(ctx, 0, 0);
    CTLineDraw(line, ctx);
    CGContextRelease(ctx);
    CFRelease(line);
    CFRelease(font);
}
