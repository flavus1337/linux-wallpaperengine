// Turns a GLFW window into a macOS desktop-level wallpaper window:
// it sits behind the desktop icons, spans all Spaces and ignores the mouse.
// WPE_MACOS_SCREEN (a CGDirectDisplayID) selects the target screen; the
// window is sized to that screen's full frame.
#import <Cocoa/Cocoa.h>

#define GLFW_EXPOSE_NATIVE_COCOA
#include <GLFW/glfw3.h>
#include <GLFW/glfw3native.h>

static NSScreen* wpe_target_screen (void) {
    const char* env = getenv ("WPE_MACOS_SCREEN");
    if (env != nullptr) {
        CGDirectDisplayID want = (CGDirectDisplayID) strtoul (env, nullptr, 10);
        for (NSScreen* screen in NSScreen.screens) {
            NSNumber* num = screen.deviceDescription[@"NSScreenNumber"];
            if (num.unsignedIntValue == want)
                return screen;
        }
    }
    return NSScreen.mainScreen;
}

// Scenes with zoom/pulse animations breathe past their edges, exposing the
// engine's clear color as a strip along the screen border. Render 8% larger
// than the screen so that edge always stays offscreen.
static NSRect wpe_target_frame (void) {
    NSRect frame = wpe_target_screen ().frame;
    return NSInsetRect (frame, -frame.size.width * 0.04, -frame.size.height * 0.04);
}

extern "C" void wpe_macos_make_desktop_window (GLFWwindow* window) {
    // background process: no Dock icon, no app switcher entry
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];

    NSWindow* nswindow = glfwGetCocoaWindow (window);

    [nswindow setStyleMask:NSWindowStyleMaskBorderless];
    // +1 keeps it above other desktop-level windows (e.g. the Swift app's own
    // wallpaper window) while still rendering behind the desktop icons
    [nswindow setLevel:kCGDesktopWindowLevel + 1];
    [nswindow setCollectionBehavior:(NSWindowCollectionBehaviorCanJoinAllSpaces |
                                     NSWindowCollectionBehaviorStationary |
                                     NSWindowCollectionBehaviorIgnoresCycle)];
    [nswindow setIgnoresMouseEvents:YES];
    [nswindow setHasShadow:NO];
    [nswindow setFrame:wpe_target_frame () display:YES];
    [nswindow orderBack:nil];

    // The wallpaper window must always cover the target screen exactly. The
    // engine repositions it from CLI geometry after this runs (offset by the
    // menu bar), and other events can nudge it later — snap it back whenever
    // its frame deviates.
    void (^pin) (NSNotification*) = ^(NSNotification* note) {
        NSRect want = wpe_target_frame ();
        if (!NSEqualRects (nswindow.frame, want))
            [nswindow setFrame:want display:YES];
    };
    NSNotificationCenter* center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:NSWindowDidMoveNotification object:nswindow queue:nil usingBlock:pin];
    [center addObserverForName:NSWindowDidResizeNotification object:nswindow queue:nil usingBlock:pin];
    [center addObserverForName:NSApplicationDidChangeScreenParametersNotification
                        object:nil queue:nil usingBlock:pin];
}
