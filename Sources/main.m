#import "Hop.h"

@interface App : NSObject <NSApplicationDelegate,NSMenuDelegate>
@property(strong) NSStatusItem *status;
@end

@implementation App
- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    registerDefaults();
    self.status=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
    self.status.button.image=[NSImage imageWithSystemSymbolName:@"macwindow.on.rectangle"
                                     accessibilityDescription:@"ScreenHop"] ?:
        [NSImage imageWithSystemSymbolName:@"rectangle.on.rectangle" accessibilityDescription:@"ScreenHop"];
    self.status.button.toolTip=@"ScreenHop";
    NSMenu *menu=[[NSMenu alloc] initWithTitle:@"ScreenHop"];
    menu.delegate=self;
    self.status.menu=menu;
    checkKeyboard();
    [NSTimer scheduledTimerWithTimeInterval:2.0 repeats:YES block:^(NSTimer * __unused timer){ checkKeyboard(); }];
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification * __unused n){ cancelBoard(); }];
    for(NSString *name in @[NSWorkspaceWillSleepNotification,NSWorkspaceScreensDidSleepNotification,
                             NSWorkspaceSessionDidResignActiveNotification]) {
        [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:name
            object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification * __unused n){ clearPreviews(); }];
    }
    if(!keyboardReady() || !opt("welcomed")) { settings(); [prefs setBool:YES forKey:@"welcomed"]; }
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)visible {
    settings(); return YES;
}
- (void)menuNeedsUpdate:(NSMenu *)menu {
    [menu removeAllItems];
    [menu addItemWithTitle:paused()?@"ScreenHop  ·  已暂停":keyboardReady()?@"ScreenHop  ·  运行中":@"ScreenHop  ·  需要授权"
        action:NULL keyEquivalent:@""];
    [menu addItem:NSMenuItem.separatorItem];
    NSArray<NSScreen *> *list=screens();
    NSInteger i=0;
    for(NSScreen *s in list) {
        NSString *name=[NSString stringWithFormat:@"聚焦  %ld   %@%@",(long)i+1,s.localizedName,
            (opt("numbers") && i<9) ? [NSString stringWithFormat:@"     ⌃⌥%ld",(long)i+1] : @""];
        NSMenuItem *item=[menu addItemWithTitle:name action:@selector(focus:) keyEquivalent:@""];
        item.target=self; item.tag=i++;
    }
    [menu addItem:NSMenuItem.separatorItem];
    [menu addItemWithTitle:paused()?@"恢复快捷键":@"暂停快捷键" action:@selector(pauseKeys:) keyEquivalent:@""].target=self;
    [menu addItemWithTitle:@"设置…" action:@selector(show:) keyEquivalent:@","].target=self;
    [menu addItemWithTitle:@"退出 ScreenHop" action:@selector(terminate:) keyEquivalent:@"q"].target=NSApp;
}
- (void)focus:(NSMenuItem *)item {
    if(!AXIsProcessTrusted()) settings();
    else changeDisplay(0,(int)item.tag,NO);
}
- (void)pauseKeys:(id)sender { setPaused(!paused()); self.status.button.appearsDisabled=paused(); }
- (void)show:(id)sender { settings(); }
@end

int main(void) {
    @autoreleasepool {
        NSApplication *application=NSApplication.sharedApplication;
        [application setActivationPolicy:NSApplicationActivationPolicyAccessory];
        static App *delegate;
        delegate=[App new];
        application.delegate=delegate;
        [application run];
    }
    return 0;
}
