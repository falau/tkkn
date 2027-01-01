// Exercise the same native message and frame handlers as the Mac window.
static void capture(NSString *name) {
    CGImageRef image = screenImage();
    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc] initWithCGImage:image];
    CGImageRelease(image);
    NSData *png = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    assert([png writeToFile:[name stringByAppendingPathExtension:@"png"] atomically:YES]);
}

// These checksums come from the original x86 frame routine for this seed.
static uint32_t checksum(void) {
    uint32_t value = 0;
    for (unsigned i = 0; i < Width * Height; i++)
        value = 31 * value + ptr(Pixels)[i];
    return value;
}

static void testView(void) {
    GameView *view = [[GameView alloc] initWithFrame:initialGameFrame()];
    assert(NSEqualSizes(view.bounds.size, NSMakeSize(320, 240)));
    NSEvent *event = [NSEvent keyEventWithType:NSEventTypeKeyDown
                                      location:NSZeroPoint
                                 modifierFlags:0
                                     timestamp:0
                                  windowNumber:0
                                       context:nil
                                    characters:@"\r"
                   charactersIgnoringModifiers:@"\r"
                                     isARepeat:NO
                                       keyCode:36];
    [view keyDown:event];
    assert(state == 1);
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    assert(M32(0x40a704) > 0);
    [view windowDidResignKey:[NSNotification notificationWithName:NSWindowDidResignKeyNotification
                                                           object:nil]];
    assert(paused);
    NSBitmapImageRep *bitmap =
        [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                pixelsWide:view.bounds.size.width
                                                pixelsHigh:view.bounds.size.height
                                             bitsPerSample:8
                                           samplesPerPixel:4
                                                  hasAlpha:YES
                                                  isPlanar:NO
                                            colorSpaceName:NSDeviceRGBColorSpace
                                               bytesPerRow:0
                                              bitsPerPixel:0];
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:bitmap];
    [view drawRect:view.bounds];
    [NSGraphicsContext restoreGraphicsState];
    assert([[bitmap representationUsingType:NSBitmapImageFileTypePNG
                                 properties:@{}] writeToFile:@"view.png" atomically:YES]);
}

// Draw each expected glyph on its own, so a shift in the combined strip is visible.
static void expectLabel(NSString *label, int x) {
    for (NSUInteger i = 0; i < label.length; i++) {
        NSString *glyph = [label substringWithRange:NSMakeRange(i, 1)];
        NSData *bytes = [glyph dataUsingEncoding:NSShiftJISStringEncoding];
        memcpy(ptr(Scratch), bytes.bytes, bytes.length);
        int width = (int)bytes.length * 8;
        memset(back, 0, sizeof(back));
        drawText(Back, Scratch, (int)bytes.length, 0, 0, 0, 0, 0);
        unsigned ink = 0;
        for (int j = 0; j < 16; j++) {
            for (int k = 0; k < width; k++) {
                uint32_t bg = palette[M8(Pixels + (Height - 1 - j) * Width + x + k)];
                uint32_t expected = back[j][k] & 0xffffff;
                ink |= expected;
                assert((screen[j][x + k] & 0xffffff) == (expected | bg));
            }
        }
        assert(ink);
        x += width;
    }
}

static void testBanners(void) {
    NSArray<NSString *> *warnings = @[
        @"精密射撃開始", @"誘導弾投下", @"誘導弾投下", @"誘導弾投下", @"誘導弾投下", @"高速弾",
        @"低速弾", @"加速誘導弾投下", @"暴走", @"上から来るぞ"
    ];
    NSMutableString *graze = [@"絶妙" mutableCopy];
    for (int i = 0; i < 10; i++) {
        M32(0x40a4f4) = i + 1; // Bullet type
        M32(0x40a4d0) = 100;   // Graze display time
        M32(0x40a4dc) = i + 1; // Graze count
        advance(16);
        [graze appendString:@"!"];
        expectLabel(graze, 0);
        NSString *warning = warnings[i];
        expectLabel(warning, Width - (int)warning.length * 16);
    }
    capture(@"banners");
}

static void testGame(void) {
    now = 12345;
    startGame();
    assert(state == 0);
    capture(@"title");
    key(13, true);
    key(13, false);
    assert(state == 1);
    int left = M32(0x40a558);
    key(39, true);
    advance(0);
    assert(checksum() == 0xed54526c);
    for (int i = 0; i < 29; i++)
        advance(16);
    key(39, false);
    assert(M32(0x40a558) > left);
    advance(16);
    assert(checksum() == 0xcf8f706e);
    capture(@"play");
    key(32, true);
    key(32, false);
    assert(paused);
    capture(@"pause");
    unsigned frame = M32(0x40a704);
    advance(500);
    assert(M32(0x40a704) == frame);
    key(13, true);
    key(13, false);
    assert(!paused);
    for (int i = 0; i < 10000 && state == 1; i++)
        advance(16);
    assert(state == 2);
    capture(@"score");
    key(13, true);
    key(13, false);
    assert(state == 3);
    capture(@"rank");
    key(13, true);
    key(13, false);
    assert(state == 0);
    testView();
    key(13, true);
    key(13, false);
    testBanners();
    puts("Passed original frames, input, pause, results, AppKit view and both in-game labels.");
}
