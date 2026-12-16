// Tarn for Mac: one window around the Tarn page. The page and fonts live inside the app; the internet is used only for the Update button.
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <MediaPlayer/MediaPlayer.h>

@interface Tarn : NSObject <NSApplicationDelegate, NSWindowDelegate, WKURLSchemeHandler, WKScriptMessageHandler, WKNavigationDelegate, WKUIDelegate>
@property (strong) NSWindow *window;
@property (strong) WKWebView *web;
@property (strong) id<NSObject> awake;
@property (strong) NSURL *updates;   // a newer copy of the page is kept here
@property (strong) NSData *fresh;    // that copy, when it is in use
@property int tries;
@end

@implementation Tarn

// The page calls these by name; each one is passed on as a message.
static NSString *const kBridge =
    @"(()=>{const s=(...a)=>window.webkit.messageHandlers.tarn.postMessage(a);"
     "window.TarnShell={shell:()=>%@,ready:b=>s('ready',b),open:u=>s('open',String(u)),install:(b,p)=>s('install',b,p)};"
     "window.TarnNative={state:(on,t,u)=>s('state',!!on,String(t),String(u)),full:on=>s('full',!!on),tint:c=>s('tint',String(c)),save:(n,d)=>{s('save',String(n),d);return true}}})()";

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    [self buildMenu];
    WKWebViewConfiguration *c = [[WKWebViewConfiguration alloc] init];
    [c setURLSchemeHandler:self forURLScheme:@"tarn"];
    c.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    if (@available(macOS 14.0, *)) c.preferences.inactiveSchedulingPolicy = WKInactiveSchedulingPolicyNone;
    [c.userContentController addScriptMessageHandler:self name:@"tarn"];
    [c.userContentController addUserScript:[[WKUserScript alloc] initWithSource:[NSString stringWithFormat:kBridge, [self note:@"shell.txt"]] injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:YES]];

    NSRect r = NSMakeRect(0, 0, 1360, 860);
    self.window = [[NSWindow alloc] initWithContentRect:r
                                              styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                                backing:NSBackingStoreBuffered defer:NO];
    self.window.title = @"Tarn";
    self.window.releasedWhenClosed = NO;
    self.window.delegate = self;
    self.window.contentMinSize = NSMakeSize(400, 560);
    self.window.titlebarAppearsTransparent = YES;
    self.window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    self.window.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    [self tint:@"#07353e"];

    self.web = [[WKWebView alloc] initWithFrame:r configuration:c];
    self.web.navigationDelegate = self;
    self.web.UIDelegate = self;
    [self.web setValue:@NO forKey:@"drawsBackground"];
    self.window.contentView = self.web;
    [self.window center];
    [self.window setFrameAutosaveName:@"Tarn"];
    [self.window makeKeyAndOrderFront:nil];
    [self.window makeFirstResponder:self.web];
    [self start];
    [self mediaKeys];
    [NSApp activateIgnoringOtherApps:YES];
}

// Closing the window keeps the sound going, like a music player. Clicking the Dock icon brings it back; Quit stops it.
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)app { return NO; }
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)any { [self.window makeKeyAndOrderFront:nil]; return YES; }
- (void)windowDidExitFullScreen:(NSNotification *)note { [self js:@"document.body.classList.contains('full')&&tarn.back()"]; }

- (void)js:(NSString *)s { [self.web evaluateJavaScript:[NSString stringWithFormat:@"window.tarn&&(%@,0)", s] completionHandler:nil]; }

- (void)tint:(NSString *)hex {
    unsigned v = 0;
    if (hex.length == 7) [[NSScanner scannerWithString:[hex substringFromIndex:1]] scanHexInt:&v];
    self.window.backgroundColor = [NSColor colorWithSRGBRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
}

// Messages from the page.
- (void)userContentController:(WKUserContentController *)u didReceiveScriptMessage:(WKScriptMessage *)m {
    if (![m.body isKindOfClass:[NSArray class]] || [m.body count] < 2) return;
    NSArray *a = m.body;
    NSString *what = a[0];
    if ([what isEqual:@"tint"]) [self tint:a[1]];
    else if ([what isEqual:@"full"]) {
        BOOL now = (self.window.styleMask & NSWindowStyleMaskFullScreen) != 0;
        if (now != [a[1] boolValue]) [self.window toggleFullScreen:nil];
    }
    else if ([what isEqual:@"ready"]) [self works:[a[1] intValue]];
    else if ([what isEqual:@"install"] && a.count > 2) [self install:[a[1] intValue] page:a[2]];
    else if ([what isEqual:@"open"] && [a[1] hasPrefix:@"https://github.com/"]) [[NSWorkspace sharedWorkspace] openURL:[NSURL URLWithString:a[1]]];
    else if ([what isEqual:@"save"] && a.count > 2) [self save:a[1] data:a[2]];
    else if ([what isEqual:@"state"] && a.count > 3) [self playing:[a[1] boolValue] title:a[2] sub:a[3]];
}

- (void)playing:(BOOL)on title:(NSString *)title sub:(NSString *)sub {
    if (on && !self.awake) // journeys keep time and the Mac stays awake while something plays; the screen may still sleep
        self.awake = [[NSProcessInfo processInfo] beginActivityWithOptions:NSActivityUserInitiated reason:@"Playing"];
    if (!on && self.awake) { [[NSProcessInfo processInfo] endActivity:self.awake]; self.awake = nil; }
    MPNowPlayingInfoCenter *n = [MPNowPlayingInfoCenter defaultCenter];
    n.nowPlayingInfo = @{ MPMediaItemPropertyTitle: title, MPMediaItemPropertyArtist: sub, MPNowPlayingInfoPropertyIsLiveStream: @YES, MPNowPlayingInfoPropertyPlaybackRate: on ? @1 : @0 };
    n.playbackState = on ? MPNowPlayingPlaybackStatePlaying : MPNowPlayingPlaybackStatePaused;
}

- (void)mediaKeys {
    MPRemoteCommandCenter *c = [MPRemoteCommandCenter sharedCommandCenter];
    __weak Tarn *me = self;
    [c.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) { [me js:@"tarn.play()"]; return MPRemoteCommandHandlerStatusSuccess; }];
    [c.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) { [me js:@"tarn.pause()"]; return MPRemoteCommandHandlerStatusSuccess; }];
    [c.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *e) { [me js:@"tarn.toggle()"]; return MPRemoteCommandHandlerStatusSuccess; }];
}

// Designs go to Downloads/Tarn. A name that is taken gets a number, so nothing is overwritten.
- (void)save:(NSString *)name data:(NSString *)b64 {
    NSData *d = [[NSData alloc] initWithBase64EncodedString:b64 options:0];
    NSFileManager *f = [NSFileManager defaultManager];
    NSURL *dir = [[f URLsForDirectory:NSDownloadsDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"Tarn" isDirectory:YES];
    [f createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    name = name.lastPathComponent;
    NSURL *to = [dir URLByAppendingPathComponent:name];
    for (int i = 2; [f fileExistsAtPath:to.path]; i++)
        to = [dir URLByAppendingPathComponent:[NSString stringWithFormat:@"%@ %d.%@", name.stringByDeletingPathExtension, i, name.pathExtension]];
    NSError *e = nil;
    if (!d || ![d writeToURL:to options:NSDataWritingAtomic error:&e]) {
        NSAlert *a = [[NSAlert alloc] init];
        a.messageText = @"Tarn could not save the file";
        a.informativeText = e.localizedDescription ?: @"Allow Tarn to use the Downloads folder in System Settings, Privacy and Security, Files and Folders.";
        [a runModal];
    }
}

// Updates. One that never finishes starting is thrown away and the last good page returns.
- (NSString *)note:(NSString *)name { // a small text file inside the app
    NSString *s = [NSString stringWithContentsOfURL:[[NSBundle mainBundle].resourceURL URLByAppendingPathComponent:name] encoding:NSUTF8StringEncoding error:nil];
    return [s stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] ?: @"0";
}
- (NSString *)read:(NSString *)name { return [NSString stringWithContentsOfURL:[self.updates URLByAppendingPathComponent:name] encoding:NSUTF8StringEncoding error:nil] ?: @""; }
- (BOOL)write:(NSString *)s to:(NSString *)name { return [s writeToURL:[self.updates URLByAppendingPathComponent:name] atomically:YES encoding:NSUTF8StringEncoding error:nil]; }
- (void)start {
    NSFileManager *f = [NSFileManager defaultManager];
    if (!self.updates) {
        self.updates = [[f URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"Tarn/update" isDirectory:YES];
        [f createDirectoryAtURL:self.updates withIntermediateDirectories:YES attributes:nil error:nil];
    }
    NSString *state = [self read:@"state"];
    self.fresh = nil;
    if ([self read:@"build"].intValue > [self note:@"build.txt"].intValue && ([state isEqual:@"new"] || [state isEqual:@"good"]))
        self.fresh = [NSData dataWithContentsOfURL:[self.updates URLByAppendingPathComponent:@"page.html"]];
    int mine = ++self.tries;
    if (!self.fresh) for (NSString *n in @[@"page.html", @"build", @"state"]) [f removeItemAtURL:[self.updates URLByAppendingPathComponent:n] error:nil];
    else if ([state isEqual:@"new"]) {
        [self write:@"trying" to:@"state"];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 25 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
            if (mine == self.tries && [[self read:@"state"] isEqual:@"trying"]) [self start];
        });
    }
    [self.web loadRequest:[NSURLRequest requestWithURL:[NSURL URLWithString:@"tarn://app/index.html"]]];
}
- (void)works:(int)build {
    if (self.fresh && [[self read:@"state"] isEqual:@"trying"] && [self read:@"build"].intValue == build) [self write:@"good" to:@"state"];
    [self write:[NSString stringWithFormat:@"%d", build] to:@"alive"];
}
- (void)install:(int)build page:(NSString *)page {
    if (build <= [self note:@"build.txt"].intValue || page.length < 1000) return;
    [[NSFileManager defaultManager] removeItemAtURL:[self.updates URLByAppendingPathComponent:@"state"] error:nil];
    if ([self write:page to:@"page.html"] && [self write:[NSString stringWithFormat:@"%d", build] to:@"build"] && [self write:@"new" to:@"state"]) [self start];
}

// Files inside the app, handed to the page.
- (void)webView:(WKWebView *)w startURLSchemeTask:(id<WKURLSchemeTask>)t {
    NSURL *u = t.request.URL;
    NSString *p = u.path.length > 1 ? [u.path substringFromIndex:1] : @"index.html";
    NSDictionary *types = @{ @"html": @"text/html; charset=utf-8", @"css": @"text/css", @"woff2": @"font/woff2" };
    NSString *type = types[p.pathExtension];
    NSData *d = type && ![p containsString:@".."] ? [NSData dataWithContentsOfURL:[[[NSBundle mainBundle].resourceURL URLByAppendingPathComponent:@"web"] URLByAppendingPathComponent:p]] : nil;
    if (self.fresh && [p isEqual:@"index.html"]) d = self.fresh;
    NSHTTPURLResponse *r = [[NSHTTPURLResponse alloc] initWithURL:u statusCode:d ? 200 : 404 HTTPVersion:@"HTTP/1.1"
                                                     headerFields:@{ @"Content-Type": type ?: @"text/plain", @"Cache-Control": @"no-store", @"Content-Length": [NSString stringWithFormat:@"%lu", (unsigned long)d.length] }];
    [t didReceiveResponse:r];
    [t didReceiveData:d ?: [NSData data]];
    [t didFinish];
}
- (void)webView:(WKWebView *)w stopURLSchemeTask:(id<WKURLSchemeTask>)t {}

// Only Tarn's own page opens in this window.
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))ok {
    NSString *s = a.request.URL.scheme;
    ok([s isEqual:@"tarn"] || [s isEqual:@"about"] || [s isEqual:@"blob"] ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w { [self playing:NO title:@"Tarn" sub:@""]; [w reload]; }

- (void)buildMenu {
    NSMenu *bar = [[NSMenu alloc] init];
    NSMenu *(^add)(NSString *) = ^(NSString *title) {
        NSMenuItem *i = [[NSMenuItem alloc] initWithTitle:title action:nil keyEquivalent:@""];
        NSMenu *m = [[NSMenu alloc] initWithTitle:title];
        i.submenu = m; [bar addItem:i];
        return m;
    };
    NSMenu *app = add(@"Tarn");
    [app addItemWithTitle:@"About Tarn" action:@selector(orderFrontStandardAboutPanel:) keyEquivalent:@""];
    [app addItem:[NSMenuItem separatorItem]];
    [app addItemWithTitle:@"Hide Tarn" action:@selector(hide:) keyEquivalent:@"h"];
    [app addItem:[NSMenuItem separatorItem]];
    [app addItemWithTitle:@"Quit Tarn" action:@selector(terminate:) keyEquivalent:@"q"];
    NSMenu *edit = add(@"Edit");
    [edit addItemWithTitle:@"Undo" action:@selector(undo:) keyEquivalent:@"z"];
    [edit addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"];
    [edit addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"];
    [edit addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"];
    [edit addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    NSMenu *win = add(@"Window");
    [win addItemWithTitle:@"Minimise" action:@selector(performMiniaturize:) keyEquivalent:@"m"];
    [win addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"];
    NSMenuItem *show = [win addItemWithTitle:@"Show Tarn" action:@selector(show:) keyEquivalent:@"0"];
    show.target = self;
    NSApp.mainMenu = bar;
    NSApp.windowsMenu = win;
}
- (void)show:(id)sender { [self.window makeKeyAndOrderFront:nil]; }
@end

int main(void) {
    @autoreleasepool {
        NSApplication *app = [NSApplication sharedApplication];
        Tarn *tarn = [[Tarn alloc] init];
        app.delegate = tarn;
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        [app run];
        (void)tarn;
    }
    return 0;
}
