#import "Hop.h"
#import "FinderPolicy.h"
#import <dlfcn.h>

@implementation Item
@end

NSArray<NSScreen *> *screens(void) {
    return [NSScreen.screens sortedArrayUsingComparator:^NSComparisonResult(NSScreen *a,NSScreen *b){
        CGFloat d=NSMinX(a.frame)-NSMinX(b.frame);
        if(!d) d=NSMaxY(b.frame)-NSMaxY(a.frame);
        return d<0 ? NSOrderedAscending : d>0 ? NSOrderedDescending : NSOrderedSame;
    }];
}
// AppKit uses bottom-left, Accessibility and Core Graphics use top-left.
CGRect quartz(NSRect frame) {
    frame.origin.y=NSMaxY(NSScreen.screens.firstObject.frame)-NSMaxY(frame);
    return frame;
}
static Box box(CGRect r) {
    return (Box){r.origin.x,r.origin.y,r.size.width,r.size.height};
}
NSInteger screenIndex(CGRect frame,NSArray<NSScreen *> *list) {
    NSInteger index=0;
    double best=0;
    for(NSUInteger i=0;i<list.count;i++) {
        double score=overlap(box(frame),box(quartz(list[i].frame)));
        if(score>best) { index=i; best=score; }
    }
    return index;
}
NSInteger pointerScreen(NSArray<NSScreen *> *list) {
    NSPoint p=NSEvent.mouseLocation;
    for(NSUInteger i=0;i<list.count;i++) if(NSPointInRect(p,list[i].frame)) return i;
    return 0;
}

static id getAX(id obj,NSString *attr) {
    if(!obj) return nil;
    CFTypeRef value=NULL;
    AXUIElementCopyAttributeValue((__bridge AXUIElementRef)obj,(__bridge CFStringRef)attr,&value);
    return CFBridgingRelease(value);
}
static BOOL setAX(id obj,NSString *attr,id value) {
    return obj && AXUIElementSetAttributeValue((__bridge AXUIElementRef)obj,
        (__bridge CFStringRef)attr,(__bridge CFTypeRef)value)==kAXErrorSuccess;
}
static id applicationAX(NSRunningApplication *app) {
    if(!app || app.terminated) return nil;
    AXUIElementRef ref=AXUIElementCreateApplication(app.processIdentifier);
    if(ref) AXUIElementSetMessagingTimeout(ref,0.12);
    return CFBridgingRelease(ref);
}
static CGRect geometry(id window) {
    CGRect frame=CGRectZero;
    id p=getAX(window,@"AXPosition"),s=getAX(window,@"AXSize");
    if(p && s) {
        AXValueGetValue((__bridge AXValueRef)p,kAXValueCGPointType,&frame.origin);
        AXValueGetValue((__bridge AXValueRef)s,kAXValueCGSizeType,&frame.size);
    }
    return frame;
}
// Optional window number bridge. If unavailable, match AX geometry and title.
static CGWindowID number(id window) {
    static AXError (*getID)(AXUIElementRef,CGWindowID *);
    static dispatch_once_t once;
    dispatch_once(&once,^{ getID=dlsym(RTLD_DEFAULT,"_AXUIElementGetWindow"); });
    CGWindowID result=0;
    if(window && getID) getID((__bridge AXUIElementRef)window,&result);
    return result;
}
static BOOL sameRect(CGRect a,CGRect b) {
    return fabs(a.origin.x-b.origin.x)<2 && fabs(a.origin.y-b.origin.y)<2 &&
           fabs(a.size.width-b.size.width)<2 && fabs(a.size.height-b.size.height)<2;
}
// Finder exposes the icon surface as an AX window on some macOS versions.
// Consult the layer when available, then fall back to AX evidence for windows
// not listed by the window server (including minimized and off-Space windows).
static BOOL finderWindow(id element,CGWindowID wid,BOOL minimized) {
    BOOL backgroundLayer=NO;
    if(wid) {
        NSArray *rows=CFBridgingRelease(CGWindowListCopyWindowInfo(kCGWindowListOptionIncludingWindow,wid));
        for(NSDictionary *row in rows) {
            if([row[@"kCGWindowNumber"] unsignedIntValue]==wid && [row[@"kCGWindowLayer"] intValue]<0)
                backgroundLayer=YES;
        }
    }
    NSString *subrole=getAX(element,@"AXSubrole");
    BOOL controls=NO;
    for(NSString *attribute in @[@"AXCloseButton",@"AXMinimizeButton",@"AXZoomButton"]) {
        id button=getAX(element,attribute);
        if(button && CFGetTypeID((__bridge CFTypeRef)button)==AXUIElementGetTypeID()) {
            controls=YES;
            break;
        }
    }
    return finderWindowSelectable((FinderWindowTraits){
        .backgroundLayer=backgroundLayer,
        .hasWindowControls=controls,
        .dialog=[subrole isEqual:@"AXDialog"] || [subrole isEqual:@"AXSystemDialog"],
        .standard=[subrole isEqual:@"AXStandardWindow"],
        .minimized=minimized,
        .fullScreen=!controls && !minimized && [getAX(element,@"AXFullScreen") boolValue]
    });
}
static id resolve(Item *item) {
    if(item.element) return item.element;
    id app=applicationAX(item.app),candidate=nil;
    for(id w in getAX(app,@"AXWindows")) {
        CGWindowID wid=number(w);
        if(wid && wid==item.wid) return w;
        if(!wid && sameRect(geometry(w),item.frame)) {
            if(isFinder(item.app) && !finderWindow(w,0,NO)) continue;
            if([getAX(w,@"AXTitle") isEqual:item.title]) return w;
            if(!candidate) candidate=w;
        }
    }
    return candidate;
}

NSArray<Item *> *visibleItems(void) {
    NSArray *rows=CFBridgingRelease(CGWindowListCopyWindowInfo(
        kCGWindowListOptionOnScreenOnly|kCGWindowListExcludeDesktopElements,kCGNullWindowID));
    NSMutableArray *items=[NSMutableArray array];
    for(NSDictionary *row in rows) {
        pid_t pid=[row[@"kCGWindowOwnerPID"] intValue];
        if(pid==getpid() || [row[@"kCGWindowLayer"] intValue]!=0 ||
           [row[@"kCGWindowAlpha"] doubleValue]<0.01) continue;
        CGRect bounds;
        if(!CGRectMakeWithDictionaryRepresentation((__bridge CFDictionaryRef)row[@"kCGWindowBounds"],&bounds) ||
           bounds.size.width<48 || bounds.size.height<36) continue;
        NSRunningApplication *app=[NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if(!app || app.activationPolicy!=NSApplicationActivationPolicyRegular) continue;
        Item *w=[Item new];
        w.app=app;
        w.frame=bounds;
        w.wid=[row[@"kCGWindowNumber"] unsignedIntValue];
        w.title=row[@"kCGWindowName"];
        [items addObject:w];
    }
    return items;
}

NSProgress *fetchExtras(NSArray<Item *> *visible,void (^done)(NSArray<Item *> *)) {
    NSProgress *progress=[NSProgress progressWithTotalUnitCount:1];
    BOOL includeMin=opt("minimized"),includeHidden=opt("hidden"),all=opt("allSpaces");
    NSArray *apps=NSWorkspace.sharedWorkspace.runningApplications;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        NSMutableArray *extras=[NSMutableArray array];
        NSMutableDictionary *titles=[NSMutableDictionary dictionary];
        for(NSRunningApplication *app in apps) {
            if(progress.cancelled) return;
            if(app.processIdentifier==getpid() || app.activationPolicy!=NSApplicationActivationPolicyRegular) continue;
            if(app.hidden && !includeHidden) continue;
            for(id element in getAX(applicationAX(app),@"AXWindows")) {
                if(progress.cancelled) return;
                CGWindowID wid=number(element);
                CGRect frame=wid ? CGRectZero : geometry(element);
                Item *found=nil;
                for(Item *v in visible) {
                    if(v.app.processIdentifier==app.processIdentifier &&
                       (wid ? wid==v.wid : sameRect(frame,v.frame))) { found=v; break; }
                }
                if(found) {
                    if(!found.title.length) titles[@(found.wid)]=getAX(element,@"AXTitle") ?: @"";
                    continue;
                }
                BOOL mini=[getAX(element,@"AXMinimized") boolValue];
                if(mini ? !includeMin : !app.hidden && !all) continue;
                if(isFinder(app) && !finderWindow(element,wid,mini)) continue;
                if(wid) frame=geometry(element);
                if(frame.size.width<48 || frame.size.height<36) continue;
                Item *it=[Item new];
                it.element=element; it.wid=wid; it.app=app; it.frame=frame;
                it.minimized=mini; it.hidden=app.hidden; it.otherSpace=!mini&&!app.hidden;
                it.title=getAX(element,@"AXTitle");
                [extras addObject:it];
            }
        }
        dispatch_async(dispatch_get_main_queue(),^{
            for(Item *it in visible) if(titles[@(it.wid)]) it.title=titles[@(it.wid)];
            done(extras);
        });
    });
    return progress;
}

static void failure(NSString *message) {
    dispatch_async(dispatch_get_main_queue(),^{ toast(message,NSScreen.mainScreen); });
}
static dispatch_queue_t actions(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once,^{ queue=dispatch_queue_create("app.screenhop.windows",DISPATCH_QUEUE_SERIAL); });
    return queue;
}
void perform(Item *item,int key) {
    if(!item || item.app.terminated) return;
    if(key==kVK_ANSI_Q) { [item.app terminate]; return; }
    if(key==kVK_ANSI_H && !item.app.hidden) { [item.app hide]; return; }
    if(key==kVK_ANSI_H) key=kVK_Return;
    if(item.appOnly) {
        if(key==kVK_Return) {
            [item.app unhide];
            [item.app activateWithOptions:NSApplicationActivateIgnoringOtherApps];
        } else failure(@"该应用在列表中没有可操作的窗口");
        return;
    }
    dispatch_async(actions(),^{
        id w=resolve(item);
        if(!w && key!=kVK_Return) { failure(@"无法访问这个窗口"); return; }
        if(key==kVK_ANSI_W) {
            id button=getAX(w,@"AXCloseButton");
            if(!button || AXUIElementPerformAction((__bridge AXUIElementRef)button,CFSTR("AXPress"))!=kAXErrorSuccess)
                failure(@"此窗口不支持关闭");
            return;
        }
        BOOL mini=[getAX(w,@"AXMinimized") boolValue];
        if(key==kVK_ANSI_M && !mini) {
            if(!setAX(w,@"AXMinimized",@YES)) failure(@"此窗口无法最小化");
            return;
        }
        if(item.app.hidden) [item.app unhide];
        if(mini) setAX(w,@"AXMinimized",@NO);
        if(w) {
            setAX(w,@"AXMain",@YES);
            AXUIElementPerformAction((__bridge AXUIElementRef)w,CFSTR("AXRaise"));
        }
        [item.app activateWithOptions:NSApplicationActivateIgnoringOtherApps];
        if(w) {
            AXUIElementPerformAction((__bridge AXUIElementRef)w,CFSTR("AXRaise"));
            if(key==kVK_ANSI_F && !setAX(w,@"AXFullScreen",@(![getAX(w,@"AXFullScreen") boolValue])))
                failure(@"此窗口不支持全屏");
        } else failure(@"仅激活了应用，未找到目标窗口");
    });
}

static void focusScreen(NSScreen *dest,NSArray *list,NSInteger index) {
    CGRect frame=quartz(dest.visibleFrame);
    CGWarpMouseCursorPosition(CGPointMake(CGRectGetMidX(frame),CGRectGetMidY(frame)));
    for(Item *it in visibleItems()) {
        if(screenIndex(it.frame,list)==index) { perform(it,kVK_Return); break; }
    }
}
void changeDisplay(int delta,int absolute,BOOL move) {
    NSArray<NSScreen *> *list=screens();
    if(!list.count) return;
    NSInteger source=pointerScreen(list);
    if(list.count<2 && absolute<0) { toast(@"仅连接了一台显示器",list[source]); return; }
    if(absolute>=(NSInteger)list.count) { toast(@"未找到对应显示器",list[source]); return; }
    if(!move) {
        NSInteger i=absolute<0 ? cycle((int)source,delta,(int)list.count) : absolute;
        focusScreen(list[i],list,i);
        toast([NSString stringWithFormat:@"%ld   %@",(long)i+1,list[i].localizedName],list[i]);
        return;
    }
    NSRunningApplication *front=NSWorkspace.sharedWorkspace.frontmostApplication;
    NSMutableArray *frames=[NSMutableArray array],*areas=[NSMutableArray array];
    for(NSScreen *s in list) {
        [frames addObject:[NSValue valueWithRect:quartz(s.frame)]];
        [areas addObject:[NSValue valueWithRect:quartz(s.visibleFrame)]];
    }
    dispatch_async(actions(),^{
        id w=getAX(applicationAX(front),@"AXFocusedWindow");
        CGRect old=geometry(w);
        if(!w || CGRectIsEmpty(old)) { failure(@"请先选择一个窗口"); return; }
        if([getAX(w,@"AXFullScreen") boolValue]) { failure(@"请先退出全屏模式"); return; }
        NSInteger origin=0;
        double best=0;
        for(int j=0;j<(int)frames.count;j++) {
            double score=overlap(box(old),box([frames[j] rectValue]));
            if(score>best) { origin=j; best=score; }
        }
        NSInteger target=absolute<0 ? cycle((int)origin,delta,(int)list.count) : absolute;
        if(target==origin) return;
        Box next=transfer(box(old),box([areas[origin] rectValue]),box([areas[target] rectValue]));
        CGPoint p=CGPointMake(next.x,next.y);
        CGSize size=CGSizeMake(next.w,next.h);
        id pos=CFBridgingRelease(AXValueCreate(kAXValueCGPointType,&p));
        setAX(w,@"AXPosition",pos);
        if(!CGSizeEqualToSize(size,old.size))
            setAX(w,@"AXSize",CFBridgingRelease(AXValueCreate(kAXValueCGSizeType,&size)));
        setAX(w,@"AXPosition",pos);
        CGRect actual=geometry(w);
        if(!overlap(box(actual),box([frames[target] rectValue]))) {
            failure(@"应用未允许跨屏移动"); return;
        }
        dispatch_async(dispatch_get_main_queue(),^{
            if(opt("follow")) CGWarpMouseCursorPosition(CGPointMake(CGRectGetMidX(actual),CGRectGetMidY(actual)));
            toast([NSString stringWithFormat:@"已移至   %@",list[target].localizedName],list[target]);
        });
    });
}
