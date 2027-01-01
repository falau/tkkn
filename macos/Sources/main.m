#include "game.m"

@interface GameView : NSView <NSWindowDelegate>
@end

@implementation GameView {
    NSTimer *_timer;
    double _lastTick;
}

- (BOOL)acceptsFirstResponder {
    return YES;
}
- (BOOL)isOpaque {
    return YES;
}

- (void)drawRect:(NSRect)rect {
    CGContextRef ctx = NSGraphicsContext.currentContext.CGContext;
    CGContextSetRGBFillColor(ctx, 0, 0, 0, 1);
    CGContextFillRect(ctx, self.bounds);
    CGFloat scale = MIN(self.bounds.size.width / Width, self.bounds.size.height / Height);
    CGRect dest =
        CGRectMake((self.bounds.size.width - scale * Width) / 2,
                   (self.bounds.size.height - scale * Height) / 2, scale * Width, scale * Height);
    CGContextSetInterpolationQuality(ctx, kCGInterpolationNone);
    CGImageRef image = screenImage();
    CGContextDrawImage(ctx, dest, image);
    CGImageRelease(image);
}

- (void)refresh {
    if (dirty) {
        self.needsDisplay = YES;
        dirty = false;
    }
    if (state == 1 && !paused) {
        if (!_timer) {
            _lastTick = NSProcessInfo.processInfo.systemUptime * 1000;
            _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 120
                                                      target:self
                                                    selector:@selector(tick:)
                                                    userInfo:nil
                                                     repeats:YES];
        }
    } else {
        [_timer invalidate];
        _timer = nil;
    }
}

- (void)tick:(NSTimer *)timer {
    double time = NSProcessInfo.processInfo.systemUptime * 1000;
    unsigned ms = (unsigned)(time - _lastTick);
    _lastTick += ms;
    advance(MIN(ms, 100u));
    [self refresh];
}

static unsigned virtualKey(NSEvent *event) {
    switch (event.keyCode) {
    case 36:
    case 76:
        return 13;
    case 49:
        return 32;
    case 53:
        return 27;
    case 123:
        return 37;
    case 126:
        return 38;
    case 124:
        return 39;
    case 125:
        return 40;
    }
    NSString *s = event.charactersIgnoringModifiers.uppercaseString;
    if (s.length == 1) {
        unichar c = [s characterAtIndex:0];
        if ((c >= 'A' && c <= 'Z') || c == '?')
            return c;
    }
    return 0;
}

- (void)keyDown:(NSEvent *)event {
    if (event.isARepeat || (event.modifierFlags & NSEventModifierFlagCommand))
        return;
    unsigned vk = virtualKey(event);
    if (vk)
        key(vk, true);
    [self refresh];
}

- (void)keyUp:(NSEvent *)event {
    unsigned vk = virtualKey(event);
    if (vk)
        key(vk, false);
    [self refresh];
}

- (void)windowDidResignKey:(NSNotification *)notification {
    for (unsigned vk = 0; vk < 256; vk++)
        if (keys[vk])
            key(vk, false);
    if (state == 1 && !paused)
        message(6, 0);
    [self refresh];
}
- (void)windowWillClose:(NSNotification *)notification {
    [NSApp terminate:nil];
}
@end

static void makeMenu(void) {
    NSMenu *bar = [NSMenu new];
    NSMenu *app = [NSMenu new];
    [bar addItemWithTitle:@"" action:nil keyEquivalent:@""].submenu = app;
    [app addItemWithTitle:@"About TKKN"
                   action:@selector(orderFrontStandardAboutPanel:)
            keyEquivalent:@""];
    [app addItem:NSMenuItem.separatorItem];
    [app addItemWithTitle:@"Hide TKKN" action:@selector(hide:) keyEquivalent:@"h"];
    [app addItemWithTitle:@"Quit TKKN" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *view = [[NSMenu alloc] initWithTitle:@"Window"];
    [bar addItemWithTitle:@"" action:nil keyEquivalent:@""].submenu = view;
    [view addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [view addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
    NSMenuItem *full = [view addItemWithTitle:@"Enter Full Screen"
                                       action:@selector(toggleFullScreen:)
                                keyEquivalent:@"f"];
    full.keyEquivalentModifierMask = NSEventModifierFlagCommand | NSEventModifierFlagControl;
    NSApp.mainMenu = bar;
}

static NSRect initialGameFrame(void) {
    return NSMakeRect(0, 0, Width, Height);
}

#include "test.m"

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc == 2 && !strcmp(argv[1], "--test")) {
            testGame();
            return 0;
        }
        [NSApplication sharedApplication];
        [NSApp setActivationPolicy:NSApplicationActivationPolicyRegular];
        makeMenu();
        now = 1 + arc4random_uniform(10000000);
        startGame();
        NSRect frame = initialGameFrame();
        NSWindow *window = [[NSWindow alloc]
            initWithContentRect:frame
                      styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                        backing:NSBackingStoreBuffered
                          defer:NO];
        window.releasedWhenClosed = NO;
        window.title = @"特訓  ·  TKKN";
        window.contentAspectRatio = NSMakeSize(4, 3);
        window.contentMinSize = NSMakeSize(Width, Height);
        window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
        GameView *view = [[GameView alloc] initWithFrame:frame];
        window.contentView = view;
        window.delegate = view;
        [window makeFirstResponder:view];
        [window center];
        [window makeKeyAndOrderFront:nil];
        [NSApp activate];
        [NSApp run];
    }
    return 0;
}
