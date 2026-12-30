#import "Hop.h"
#import <ServiceManagement/ServiceManagement.h>

static NSWindow *panel;
static NSView *page;
static NSSegmentedControl *tabs;
static NSTextField *hint,*accessLabel,*capture,*state;
static NSButton *askAccess,*askCapture;
static int recording=-1;
static NSMutableArray<NSButton *> *editors;
static NSArray *options;
static void drawPage(void);

@interface SettingsController : NSObject <NSWindowDelegate>
@end
static SettingsController *controller;

static NSTextField *text(NSView *parent,NSString *string,int x,int y,int width,int size,BOOL bold) {
    NSTextField *t=[NSTextField labelWithString:string];
    t.font=[NSFont systemFontOfSize:size weight:bold?NSFontWeightSemibold:NSFontWeightRegular];
    t.frame=NSMakeRect(x,y,width,size+8);
    if(!bold) t.textColor=NSColor.secondaryLabelColor;
    t.lineBreakMode=NSLineBreakByTruncatingTail;
    [parent addSubview:t];
    return t;
}
static void box(int y,int height) {
    NSBox *group=[[NSBox alloc] initWithFrame:NSMakeRect(0,y,570,height)];
    group.boxType=NSBoxCustom;
    group.borderColor=NSColor.separatorColor;
    group.fillColor=[NSColor.controlBackgroundColor colorWithAlphaComponent:0.48];
    group.cornerRadius=12;
    group.borderWidth=1;
    [page addSubview:group];
}
static NSButton *button(NSString *title,int x,int y,int width,SEL selector,int tag) {
    NSButton *b=[NSButton buttonWithTitle:title target:controller action:selector];
    b.frame=NSMakeRect(x,y,width,31);
    b.tag=tag;
    [page addSubview:b];
    return b;
}
static void toggle(int tag,NSString *title,int y,int x) {
    NSButton *b=[NSButton checkboxWithTitle:title target:controller action:@selector(toggle:)];
    b.tag=tag;
    b.state=tag<0 ? SMAppService.mainAppService.status==SMAppServiceStatusEnabled :
            [prefs boolForKey:options[tag]];
    b.frame=NSMakeRect(x,y,262,24);
    [page addSubview:b];
}
static void updateStatus(void) {
    BOOL trusted=AXIsProcessTrusted(),ready=keyboardReady();
    state.stringValue=paused()?@"已暂停":ready?@"快捷键已启用":@"等待授权";
    state.textColor=ready&&!paused()?NSColor.systemGreenColor:NSColor.systemOrangeColor;
    if(tabs.selectedSegment!=0) return;
    BOOL approved=CGPreflightScreenCaptureAccess();
    accessLabel.stringValue=ready?@"已授权，可以使用全局快捷键和控制窗口":
        trusted?@"快捷键未连接，请检查输入监控并重新启动":@"必需，用于全局快捷键和窗口控制";
    capture.stringValue=approved?@"已授权，可显示窗口缩略图":@"可选，未授权时显示应用图标和标题";
    askAccess.title=ready?@"已开启":trusted?@"输入监控…":@"去授权…";
    askAccess.enabled=!ready;
    askCapture.title=approved?@"已开启":@"去授权…";
    askCapture.enabled=!approved;
}
static void drawPage(void) {
    recording=-1;
    page.subviews=@[];
    hint=nil; editors=nil; askAccess=nil; askCapture=nil; accessLabel=nil; capture=nil;
    if(tabs.selectedSegment==0) {
        text(page,@"系统权限",2,402,520,14,YES);
        box(260,133);
        text(page,@"辅助功能",18,355,300,14,YES);
        accessLabel=text(page,@"",18,333,405,12,NO);
        askAccess=button(@"",438,337,120,@selector(allow:),0);
        text(page,@"屏幕录制",18,295,300,14,YES);
        capture=text(page,@"",18,273,405,12,NO);
        askCapture=button(@"",438,277,120,@selector(allow:),1);
        text(page,@"窗口切换",2,219,540,14,YES);
        box(40,170);
        toggle(-1,@"登录时启动",172,18);
        toggle(0,@"显示窗口缩略图",172,290);
        toggle(1,@"包括最小化窗口",140,18);
        toggle(2,@"包括隐藏的应用",140,290);
        toggle(3,@"包括其他桌面的可访问窗口",108,18);
        toggle(4,@"鼠标悬停选中窗口",108,290);
        toggle(5,@"快速切换时不显示面板",76,18);
        text(page,@"预览上限",294,77,80,13,YES);
        NSSegmentedControl *size=[NSSegmentedControl segmentedControlWithLabels:@[@"小",@"中",@"大"]
            trackingMode:NSSegmentSwitchTrackingSelectOne target:controller action:@selector(resize:)];
        size.frame=NSMakeRect(367,74,176,26);
        size.selectedSegment=[prefs integerForKey:@"size"];
        [page addSubview:size];
        text(page,@"缩略图仅缓存在本机内存中。关闭预览可立即清空缓存。",18,49,550,11,NO);
        text(page,@"按住 ⌥ 并轻按 Tab 浏览窗口，松开确认。加按 ⇧ 反向，Esc 取消。",2,6,560,12,NO);
    } else if(tabs.selectedSegment==1) {
        editors=[NSMutableArray array];
        box(83,341);
        for(int i=0;i<ActionCount;i++) {
            int y=388-i*37;
            text(page,actionName(i),19,y+5,285,13,YES);
            [editors addObject:button(shortcutText(i),360,y,192,@selector(record:),i)];
        }
        hint=text(page,@"点按快捷键后输入新组合。按 Esc 取消，按 Delete 清除。",2,51,565,12,NO);
        text(page,@"前三项使用 ⇧ 反向切换。桌面空间需启用系统的 ⌃← / →。",2,14,436,12,NO);
        button(@"恢复默认",449,8,118,@selector(reset:),0);
    } else {
        text(page,@"多显示器",2,402,555,14,YES);
        box(260,132);
        toggle(6,@"仅列出指针所在屏幕的窗口",356,18);
        toggle(7,@"移动窗口后指针跟随",322,18);
        toggle(8,@"用 ⌃⌥ 1–9 直接聚焦显示器",288,18);
        text(page,@"显示器按从左到右、从上到下编号。",290,357,272,12,NO);
        text(page,@"聚焦时指针会移到目标屏幕中央。",290,323,272,12,NO);
        text(page,@"也可以从菜单栏直接选择显示器。",290,289,272,12,NO);
        text(page,@"按住切换键时",2,218,550,14,YES);
        box(26,184);
        NSArray *lines=@[@[@"←  →   /   Tab",@"浏览窗口或应用"],@[@"↑  ↓   /   `",@"上下换行  /  依次选择组内窗口"],
            @[@"空格   /   1–9",@"放大预览  /  选择列表中的第 1–9 项"],
            @[@"W   /   M   /   F",@"关闭窗口  /  最小化或恢复  /  切换全屏"],
            @[@"H   /   Q",@"隐藏或显示应用  /  退出应用"],@[@"Return   /   Esc",@"确认选择  /  取消切换"]];
        for(int i=0;i<(int)lines.count;i++) {
            text(page,lines[i][0],19,180-i*28,181,13,YES);
            text(page,lines[i][1],220,180-i*28,338,13,NO);
        }
    }
    updateStatus();
}

BOOL isRecording(void) { return recording>=0 && panel.isKeyWindow; }
void recordKey(int key,uint64_t mods) {
    if(!isRecording()) return;
    if(key==kVK_Escape) { drawPage(); return; }
    Shortcut newKey={key,mods};
    if(key==kVK_Delete && !mods) newKey=(Shortcut){-1,0};
    if(!setBinding(recording,newKey)) {
        hint.stringValue=@"组合冲突或无效。请使用 ⌃、⌥ 或 ⌘，前三项需保留 ⇧ 用于反向切换。";
        hint.textColor=NSColor.systemOrangeColor;
        return;
    }
    drawPage();
}
@implementation SettingsController
- (void)windowDidResignKey:(NSNotification *)notification {
    if(recording>=0) drawPage();
}
- (void)tab:(id)sender { drawPage(); }
- (void)allow:(NSButton *)sender {
    NSString *pane;
    if(sender.tag==0) {
        if(AXIsProcessTrusted()) pane=@"ListenEvent";
        else {
            AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)@{(__bridge NSString *)kAXTrustedCheckOptionPrompt:@YES});
            pane=@"Accessibility";
        }
    } else {
        CGRequestScreenCaptureAccess();
        pane=@"ScreenCapture";
    }
    NSURL *url=[NSURL URLWithString:[@"x-apple.systempreferences:com.apple.preference.security?Privacy_" stringByAppendingString:pane]];
    [NSWorkspace.sharedWorkspace openURL:url];
}
- (void)resize:(NSSegmentedControl *)sender { [prefs setInteger:sender.selectedSegment forKey:@"size"]; }
- (void)toggle:(NSButton *)sender {
    if(sender.tag==-1) {
        NSError *error=nil;
        SMAppService *service=SMAppService.mainAppService;
        if(sender.state) [service registerAndReturnError:&error];
        else [service unregisterAndReturnError:&error];
        if(error) { [[NSAlert alertWithError:error] runModal]; }
        if(service.status==SMAppServiceStatusRequiresApproval) [SMAppService openSystemSettingsLoginItems];
        sender.state=service.status==SMAppServiceStatusEnabled;
        return;
    }
    if(sender.tag==8 && sender.state) {
        for(int i=0;i<ActionCount;i++) {
            Shortcut s=binding(i);
            if(numberKey(s.key)>=0 && s.mods==(kCGEventFlagMaskControl|kCGEventFlagMaskAlternate)) {
                toast(@"请先解除冲突的数字快捷键",panel.screen);
                sender.state=NO; return;
            }
        }
    }
    [prefs setBool:sender.state forKey:options[sender.tag]];
    if(sender.tag==0 && !sender.state) clearPreviews();
}
- (void)reset:(id)sender { resetBindings(); drawPage(); }
- (void)record:(NSButton *)sender {
    if(recording>=0) editors[recording].title=shortcutText(recording);
    recording=(int)sender.tag;
    sender.title=@"按下新快捷键…";
    hint.stringValue=@"使用 ⌃、⌥ 或 ⌘ 搭配按键。按 Esc 取消，按 Delete 清除。";
    hint.textColor=NSColor.secondaryLabelColor;
}
@end

void settings(void) {
    if(!panel) {
        controller=[SettingsController new];
        options=@[@"previews",@"minimized",@"hidden",@"allSpaces",@"hover",@"delay",@"local",@"follow",@"numbers"];
        panel=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,622,550)
            styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable
            backing:NSBackingStoreBuffered defer:NO];
        panel.delegate=controller; panel.releasedWhenClosed=NO;
        panel.title=@"ScreenHop 设置";
        NSView *v=panel.contentView;
        NSImageView *icon=[NSImageView imageViewWithImage:NSApp.applicationIconImage];
        icon.frame=NSMakeRect(21,478,55,55);
        [v addSubview:icon];
        text(v,@"ScreenHop",85,503,220,19,YES);
        state=text(v,@"",86,483,228,12,NO);
        tabs=[NSSegmentedControl segmentedControlWithLabels:@[@"通用",@"快捷键",@"多屏与操作"]
            trackingMode:NSSegmentSwitchTrackingSelectOne target:controller action:@selector(tab:)];
        tabs.frame=NSMakeRect(319,488,279,32);
        tabs.selectedSegment=0;
        [v addSubview:tabs];
        page=[[NSView alloc] initWithFrame:NSMakeRect(26,27,570,430)];
        [v addSubview:page];
        [panel center];
        [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown handler:^NSEvent *(NSEvent *e){
            if(isRecording()) { recordKey(e.keyCode,e.modifierFlags&keyMask); return nil; }
            return e;
        }];
        [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer * __unused timer){
            if(panel.visible) updateStatus();
        }];
    }
    drawPage();
    [NSApp activateIgnoringOtherApps:YES];
    [panel makeKeyAndOrderFront:nil];
}
