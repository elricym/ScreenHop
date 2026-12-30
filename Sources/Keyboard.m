#import "Hop.h"

#define ctrl kCGEventFlagMaskControl
#define alt kCGEventFlagMaskAlternate
#define cmd kCGEventFlagMaskCommand
static const Shortcut factory[ActionCount]={
    {kVK_Tab,alt},{kVK_ANSI_Grave,alt},{kVK_Tab,ctrl|alt},
    {kVK_LeftArrow,ctrl|alt},{kVK_RightArrow,ctrl|alt},
    {kVK_LeftArrow,ctrl|alt|shiftMask},{kVK_RightArrow,ctrl|alt|shiftMask},
    {-1,0},{-1,0}
};
static Shortcut keys[ActionCount];
static NSString *bindingKey(int i) { return [NSString stringWithFormat:@"shortcut.%d",i]; }
void registerDefaults(void) {
    [prefs registerDefaults:@{@"size":@1,@"previews":@YES,@"hover":@YES,@"follow":@YES,
        @"numbers":@YES,@"minimized":@YES,@"hidden":@YES,@"delay":@YES}];
    for(int i=0;i<ActionCount;i++) {
        NSArray *v=[prefs arrayForKey:bindingKey(i)];
        keys[i]=v.count==2 ? (Shortcut){[v[0] intValue],[v[1] unsignedLongLongValue]} : factory[i];
    }
}
Shortcut binding(int i) { return keys[i]; }
NSString *actionName(int i) {
    return @[@"所有窗口",@"当前应用的窗口",@"按应用分组",@"聚焦上一台显示器",@"聚焦下一台显示器",
             @"移动窗口到上一屏",@"移动窗口到下一屏",@"上一个桌面空间",@"下一个桌面空间"][i];
}
NSString *shortcutText(int i) {
    Shortcut s=keys[i];
    if(s.key<0) return @"未设置";
    NSString *name=@{@48:@"Tab",@49:@"空格",@36:@"↩",@123:@"←",@124:@"→",@125:@"↓",@126:@"↑",
        @50:@"`",@51:@"⌫",@117:@"⌦",@122:@"F1",@120:@"F2",@99:@"F3",@118:@"F4",
        @96:@"F5",@97:@"F6",@98:@"F7",@100:@"F8",@101:@"F9",@109:@"F10",@103:@"F11",@111:@"F12"}[@(s.key)];
    if(!name) {
        TISInputSourceRef input=TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
        CFDataRef data=input ? TISGetInputSourceProperty(input,kTISPropertyUnicodeKeyLayoutData) : NULL;
        UniChar chars[8]; UniCharCount n=0; UInt32 dead=0;
        if(data && UCKeyTranslate((const UCKeyboardLayout *)CFDataGetBytePtr(data),s.key,
            kUCKeyActionDisplay,0,LMGetKbdType(),kUCKeyTranslateNoDeadKeysMask,
            &dead,8,&n,chars)==noErr && n) name=[NSString stringWithCharacters:chars length:n].uppercaseString;
        if(input) CFRelease(input);
    }
    return [NSString stringWithFormat:@"%@%@%@%@%@",s.mods&ctrl?@"⌃":@"",s.mods&alt?@"⌥":@"",
            s.mods&shiftMask?@"⇧":@"",s.mods&cmd?@"⌘":@"",name?:[NSString stringWithFormat:@"键 %d",s.key]];
}
BOOL setBinding(int i,Shortcut s) {
    if(s.key>=0) {
        if(!(s.mods&(ctrl|alt|cmd)) || (i<=Grouped && (s.mods&shiftMask))) return NO;
        if(opt("numbers") && numberKey(s.key)>=0 && s.mods==(ctrl|alt)) return NO;
        for(int j=0;j<ActionCount;j++) if(j!=i && conflict(s,i,keys[j],j,shiftMask)) return NO;
    }
    keys[i]=s;
    [prefs setObject:@[@(s.key),@(s.mods)] forKey:bindingKey(i)];
    return YES;
}
void resetBindings(void) {
    for(int i=0;i<ActionCount;i++) { keys[i]=factory[i]; [prefs removeObjectForKey:bindingKey(i)]; }
}

static CFMachPortRef tap;
static BOOL stopped;
static BOOL swallowed[256];
static Board *board;
static int mode=-1;
static NSInteger generation;
static NSProgress *scan;
static NSArray<Item *> *windows;
static Item *current;
static NSScreen *screen;
static BOOL zoom,shown;
static pid_t owner;

static void refresh(void) {
    if(shown && current) [board present:windows selected:current grouped:mode==Grouped screen:screen zoom:zoom];
}
void cancelBoard(void) {
    generation++;
    [scan cancel]; scan=nil;
    mode=-1; current=nil; windows=nil; screen=nil;
    shown=NO; zoom=NO;
    [board dismiss];
}
void clearPreviews(void) {
    cancelBoard();
    [board clearPreviews];
}
static void finish(Item *it,int key) {
    cancelBoard();
    perform(it,key);
}
static NSArray<Item *> *choices(BOOL inside) {
    if(mode!=Grouped) return windows;
    NSMutableArray *list=[NSMutableArray array];
    NSMutableSet *pids=[NSMutableSet set];
    for(Item *it in windows) {
        NSNumber *pid=@(it.app.processIdentifier);
        if(inside ? [current.app isEqual:it.app] : ![pids containsObject:pid]) [list addObject:it];
        [pids addObject:pid];
    }
    return list;
}
static void step(int delta,BOOL inside) {
    NSArray<Item *> *list=choices(inside);
    if(!list.count) return;
    int i=0;
    for(Item *w in list) {
        if(w==current || (!inside && mode==Grouped && [w.app isEqual:current.app])) break;
        i++;
    }
    current=list[cycle(i,delta,(int)list.count)];
    refresh();
}
static NSArray<Item *> *filtered(NSArray<Item *> *items) {
    NSMutableArray *out=[NSMutableArray array];
    NSArray *list=screens();
    for(Item *w in items) {
        if(mode==SameApp && w.app.processIdentifier!=owner) continue;
        if(opt("local") && list.count && list[screenIndex(w.frame,list)]!=screen) continue;
        [out addObject:w];
    }
    return out;
}
// Keep apps without a visible window reachable in the app switcher.
static void addApplications(void) {
    if(mode!=Grouped || opt("local")) return;
    NSMutableSet *seen=[NSMutableSet set];
    NSMutableArray *expanded=windows.mutableCopy;
    for(Item *it in windows) [seen addObject:@(it.app.processIdentifier)];
    for(NSRunningApplication *app in NSWorkspace.sharedWorkspace.runningApplications) {
        // Finder stays running to manage the desktop. Only its real windows belong here.
        if(isFinder(app) || app.activationPolicy!=NSApplicationActivationPolicyRegular ||
           app.processIdentifier==getpid() || [seen containsObject:@(app.processIdentifier)] ||
           (app.hidden && !opt("hidden"))) continue;
        Item *entry=[Item new];
        entry.app=app; entry.appOnly=YES; entry.hidden=app.hidden; entry.title=app.localizedName;
        [expanded addObject:entry];
    }
    windows=expanded;
}
static void begin(int action,int delta) {
    if(!board) {
        board=[[Board alloc] initWithFrame:NSZeroRect];
        board.onPick=^(Item *w){ finish(w,kVK_Return); };
        board.onClose=^(Item *w){ finish(w,kVK_ANSI_W); };
        board.onHover=^(Item *w){ current=w; refresh(); };
    }
    mode=action;
    NSInteger token=++generation;
    NSArray *list=screens();
    if(!list.count) { cancelBoard(); return; }
    screen=list[pointerScreen(list)];
    owner=NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier;
    windows=filtered(visibleItems());
    current=windows.firstObject;
    NSArray *initial=choices(NO);
    int index=initialChoice((int)initial.count,delta,current.app.processIdentifier==owner);
    if(index>=0) current=initial[index];
    // Warm the first frame during the existing shortcut delay. Never defer selection.
    if(current && opt("delay")) [board prepare:windows selected:current grouped:mode==Grouped screen:screen];
    if(opt("hidden") || opt("minimized") || opt("allSpaces") || !CGPreflightScreenCaptureAccess()) {
        scan=fetchExtras(windows,^(NSArray<Item *> *extras){
            if(generation!=token) return;
            windows=[windows arrayByAddingObjectsFromArray:filtered(extras)];
            addApplications();
            if(!current) current=windows.firstObject;
            if(!current) { toast(@"没有可切换的窗口",screen); cancelBoard(); }
            else refresh();
        });
    } else {
        addApplications();
        if(!current) current=windows.firstObject;
        if(!current) { toast(@"没有可切换的窗口",screen); cancelBoard(); return; }
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,opt("delay") ? 90*NSEC_PER_MSEC : 0),dispatch_get_main_queue(),^{
        if(generation==token) { shown=YES; refresh(); }
    });
}
static void desktop(int key) {
    // Use the built-in Mission Control shortcut. Mark events to prevent recursive bindings.
    for(int i=0;i<2;i++) {
        CGEventRef e=CGEventCreateKeyboardEvent(NULL,key,i==0);
        if(!e) continue;
        CGEventSetFlags(e,ctrl);
        CGEventSetIntegerValueField(e,kCGEventSourceUserData,0x53484f50);
        CGEventPost(kCGSessionEventTap,e);
        CFRelease(e);
    }
}
static BOOL handleKey(int key,uint64_t mods,BOOL repeat) {
    if(mode>=0) {
        if(key==kVK_Escape) { cancelBoard(); return YES; }
        if(key==kVK_Return || key==kVK_ANSI_KeypadEnter) { finish(current,kVK_Return); return YES; }
        if(key==keys[mode].key || key==kVK_Tab) { step(mods&shiftMask?-1:1,NO); return YES; }
        if(shown && current && (key==kVK_UpArrow || key==kVK_DownArrow)) {
            current=[board verticalNeighbor:key==kVK_UpArrow ? -1 : 1] ?: current;
            refresh();
            return YES;
        }
        if(key==kVK_LeftArrow || key==kVK_RightArrow || key==kVK_UpArrow || key==kVK_DownArrow ||
           key==kVK_ANSI_Grave) {
            step(key==kVK_LeftArrow || key==kVK_UpArrow || (key==kVK_ANSI_Grave && (mods&shiftMask)) ? -1 : 1,
                 mode==Grouped && key!=kVK_LeftArrow && key!=kVK_RightArrow);
            return YES;
        }
        if(key==kVK_Space) { if(!repeat) { zoom=!zoom; refresh(); } return YES; }
        if(key==kVK_ANSI_W || key==kVK_ANSI_M || key==kVK_ANSI_Q || key==kVK_ANSI_H || key==kVK_ANSI_F) {
            if(!repeat) finish(current,key);
            return YES;
        }
        int n=numberKey(key);
        if(n>=0) {
            NSArray *list=choices(YES);
            if(n<(int)list.count) { current=list[n]; refresh(); }
            return YES;
        }
        cancelBoard();
        return NO;
    }
    if(repeat) return NO;
    for(int i=0;i<ActionCount;i++) {
        if(!matches(keys[i],key,mods,i,shiftMask)) continue;
        if(i<=Grouped) begin(i,mods&shiftMask ? -1 : 1);
        else if(i>=PrevSpace) desktop(i==PrevSpace ? kVK_LeftArrow : kVK_RightArrow);
        else changeDisplay((i==PrevScreen || i==MovePrev)?-1:1,-1,i>=MovePrev);
        return YES;
    }
    if(mods==(ctrl|alt) && numberKey(key)>=0 && opt("numbers")) {
        changeDisplay(0,numberKey(key),NO);
        return YES;
    }
    return NO;
}

static CGEventRef callback(CGEventTapProxy proxy __unused,CGEventType type,CGEventRef event,void *info __unused) {
    @autoreleasepool {
        if(type==kCGEventTapDisabledByTimeout || type==kCGEventTapDisabledByUserInput) {
            cancelBoard(); memset(swallowed,0,sizeof swallowed);
            if(tap) CGEventTapEnable(tap,true);
            return event;
        }
        if(CGEventGetIntegerValueField(event,kCGEventSourceUserData)==0x53484f50) return event;
        if(type==kCGEventLeftMouseDown || type==kCGEventRightMouseDown) {
            if(mode>=0 && (!shown || !board.window.visible ||
               !CGRectContainsPoint(quartz(board.window.frame),CGEventGetLocation(event)))) cancelBoard();
            return event;
        }
        int key=(int)CGEventGetIntegerValueField(event,kCGKeyboardEventKeycode);
        if(key<0 || key>=256) return event;
        if(type==kCGEventKeyUp && swallowed[key]) { swallowed[key]=NO; return NULL; }
        if(isRecording()) {
            if(type==kCGEventKeyDown) {
                recordKey(key,CGEventGetFlags(event)&keyMask);
                swallowed[key]=YES; return NULL;
            }
            return event;
        }
        if(stopped) return event;
        uint64_t mods=CGEventGetFlags(event)&keyMask;
        if(type==kCGEventFlagsChanged && mode>=0 && (mods&keys[mode].mods)!=keys[mode].mods) {
            finish(current,kVK_Return);
        } else if(type==kCGEventKeyDown) {
            BOOL repeat=CGEventGetIntegerValueField(event,kCGKeyboardEventAutorepeat)!=0;
            if(repeat && swallowed[key] && mode<0) return NULL;
            if(handleKey(key,mods,repeat)) { swallowed[key]=YES; return NULL; }
        }
        return event;
    }
}
BOOL paused(void) { return stopped; }
void setPaused(BOOL value) { stopped=value; clearPreviews(); }
BOOL keyboardReady(void) { return tap && CGEventTapIsEnabled(tap); }
void checkKeyboard(void) {
    if(!AXIsProcessTrusted()) {
        if(tap) { clearPreviews(); CFMachPortInvalidate(tap); CFRelease(tap); tap=NULL; }
        return;
    }
    if(tap) {
        // Cancel stale overlays after secure input or a lost modifier-up event.
        if(mode>=0 && (CGEventSourceFlagsState(kCGEventSourceStateCombinedSessionState)&keys[mode].mods)!=keys[mode].mods)
            cancelBoard();
        if(!keyboardReady()) CGEventTapEnable(tap,true);
        return;
    }
    CGEventMask mask=CGEventMaskBit(kCGEventKeyDown)|CGEventMaskBit(kCGEventKeyUp)|CGEventMaskBit(kCGEventFlagsChanged)|
        CGEventMaskBit(kCGEventLeftMouseDown)|CGEventMaskBit(kCGEventRightMouseDown);
    tap=CGEventTapCreate(kCGSessionEventTap,kCGHeadInsertEventTap,kCGEventTapOptionDefault,mask,callback,NULL);
    if(!tap) return;
    CFRunLoopSourceRef source=CFMachPortCreateRunLoopSource(NULL,tap,0);
    CFRunLoopAddSource(CFRunLoopGetMain(),source,kCFRunLoopCommonModes);
    CFRelease(source);
    CGEventTapEnable(tap,true);
}
