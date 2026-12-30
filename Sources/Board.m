#import "Hop.h"
#import <ScreenCaptureKit/ScreenCaptureKit.h>
#import <QuartzCore/QuartzCore.h>

static NSPanel *floatingPanel(CGFloat radius) {
    NSPanel *p=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,200,120)
        styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel
        backing:NSBackingStoreBuffered defer:NO];
    p.level=NSPopUpMenuWindowLevel;
    p.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|
        NSWindowCollectionBehaviorFullScreenAuxiliary|NSWindowCollectionBehaviorStationary|
        NSWindowCollectionBehaviorIgnoresCycle;
    p.opaque=NO; p.hasShadow=YES; p.backgroundColor=NSColor.clearColor;
    p.hidesOnDeactivate=NO; p.animationBehavior=NSWindowAnimationBehaviorNone;
    p.acceptsMouseMovedEvents=YES;
    NSVisualEffectView *v=[[NSVisualEffectView alloc] initWithFrame:p.contentView.bounds];
    v.blendingMode=NSVisualEffectBlendingModeBehindWindow;
    v.appearance=[NSAppearance appearanceNamed:NSAppearanceNameVibrantDark];
    v.material=NSVisualEffectMaterialHUDWindow;
    v.state=NSVisualEffectStateActive;
    v.wantsLayer=YES;
    v.layer.cornerRadius=radius;
    v.layer.masksToBounds=YES;
    v.layer.borderColor=[NSColor colorWithWhite:1 alpha:0.23].CGColor;
    v.layer.borderWidth=1;
    p.contentView=v;
    return p;
}
void toast(NSString *text,NSScreen *screen) {
    static NSPanel *p;
    static NSInteger stamp;
    NSInteger token=++stamp;
    if(!p) { p=floatingPanel(15); p.ignoresMouseEvents=YES; }
    NSTextField *title=[NSTextField labelWithString:text];
    title.font=[NSFont systemFontOfSize:15 weight:NSFontWeightMedium];
    title.textColor=NSColor.whiteColor;
    [title sizeToFit];
    NSRect r=screen.visibleFrame;
    CGFloat width=title.frame.size.width+50;
    [p setFrame:NSMakeRect(round(NSMidX(r)-width/2),round(NSMidY(r)-28),width,56) display:YES];
    [title setFrameOrigin:NSMakePoint(25,round(28-title.frame.size.height/2))];
    p.contentView.subviews=@[title];
    [p orderFrontRegardless];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,850*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        if(stamp==token) [p orderOut:nil];
    });
}

static void fill(NSRect r,CGFloat radius,NSColor *color) {
    [color setFill];
    [[NSBezierPath bezierPathWithRoundedRect:r xRadius:radius yRadius:radius] fill];
}
static NSColor *white(CGFloat alpha) { return [NSColor colorWithWhite:1 alpha:alpha]; }
static void label(NSString *text,NSRect frame,CGFloat size,CGFloat opacity,NSTextAlignment alignment) {
    NSMutableParagraphStyle *style=[NSMutableParagraphStyle new];
    style.alignment=alignment;
    style.lineBreakMode=NSLineBreakByTruncatingMiddle;
    [text drawInRect:frame withAttributes:@{ NSParagraphStyleAttributeName:style,
        NSForegroundColorAttributeName:white(opacity),
        NSFontAttributeName:[NSFont systemFontOfSize:size weight:NSFontWeightMedium] }];
}
static void picture(NSImage *image,NSRect rect) {
    NSSize s=image.size;
    if(s.width<=0 || s.height<=0) return;
    CGFloat k=MIN(NSWidth(rect)/s.width,NSHeight(rect)/s.height);
    NSRect fit=NSMakeRect(round(NSMidX(rect)-s.width*k/2),round(NSMidY(rect)-s.height*k/2),
                          round(s.width*k),round(s.height*k));
    [image drawInRect:fit fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
        fraction:1 respectFlipped:YES hints:nil];
}

@interface Board ()
@property(strong) NSPanel *panel;
@property(strong) NSArray<Item *> *items,*apps,*children;
@property(strong) Item *selected;
@property BOOL grouped,zoom,loaded;
@property NSInteger stamp,active;
@property Layout gridLayout;
@property(strong) NSArray<NSScreen *> *displays;
@property(strong) NSDictionary<NSNumber *,SCWindow *> *sources;
@property(strong) NSHashTable<Item *> *tried;
@property(strong) NSHashTable<Item *> *enlarged;
@end

@implementation Board
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }
- (void)dismiss {
    [self.panel orderOut:nil];
    self.items=nil; self.apps=nil; self.children=nil; self.selected=nil;
    self.loaded=NO; self.stamp++; self.active=0;
    self.sources=nil; self.tried=nil; self.enlarged=nil;
}
static NSRect rect(Box b) { return NSMakeRect(b.x,b.y,b.w,b.h); }
- (Item *)verticalNeighbor:(int)direction {
    NSUInteger i=[self.children indexOfObjectIdenticalTo:self.selected];
    if(!self.children || i==NSNotFound) return nil;
    return self.children[adjacentRow(_gridLayout.windows,(int)i,direction)];
}
- (NSRect)card:(int)i {
    return rect(cellBox(_gridLayout.windows,i,_gridLayout.width,_gridLayout.windowTop));
}
- (NSRect)icon:(int)i {
    return rect(cellBox(_gridLayout.apps,i,_gridLayout.width,12));
}
- (NSRect)closeRect:(NSRect)r {
    return NSMakeRect(NSMinX(r)+6,NSMinY(r)+6,20,20);
}
- (void)present:(NSArray<Item *> *)items selected:(Item *)selected
        grouped:(BOOL)grouped screen:(NSScreen *)screen zoom:(BOOL)zoom {
    if(!items.count || !selected || !screen) return;
    if(!self.panel) {
        self.panel=floatingPanel(22);
        [self.panel.contentView addSubview:self];
        NSTrackingArea *area=[[NSTrackingArea alloc] initWithRect:NSZeroRect
          options:NSTrackingMouseMoved|NSTrackingActiveAlways|NSTrackingInVisibleRect
          owner:self userInfo:nil];
        [self addTrackingArea:area];
    }
    self.items=items; self.selected=selected;
    self.grouped=grouped; self.zoom=zoom; self.displays=screens();
    NSMutableDictionary *groups=[NSMutableDictionary dictionary];
    NSMutableArray *apps=[NSMutableArray array];
    for(Item *w in items) {
        NSNumber *pid=@(w.app.processIdentifier);
        if(!groups[pid]) {
            groups[pid]=[NSMutableArray array];
            [apps addObject:w];
        }
        [groups[pid] addObject:w];
    }
    self.apps=apps;
    self.children=grouped ? groups[@(selected.app.processIdentifier)] : items;
    NSRect area=screen.visibleFrame;
    NSInteger size=[prefs integerForKey:@"size"];
    _gridLayout=overview(NSWidth(area),NSHeight(area),grouped ? (int)apps.count : 0,
                     (int)self.children.count,size==0 ? 152 : size==2 ? 258 : 202,zoom);
    CGFloat width=_gridLayout.width,height=_gridLayout.height;
    NSRect frame=NSMakeRect(round(NSMidX(area)-width/2),round(NSMidY(area)-height/2),width,height);
    [self.panel setFrame:frame display:NO];
    self.frame=self.panel.contentView.bounds;
    self.needsDisplay=YES;
    [self.panel orderFrontRegardless];
    if(!self.loaded) {
        self.loaded=YES;
        self.tried=[NSHashTable weakObjectsHashTable];
        self.enlarged=[NSHashTable weakObjectsHashTable];
        if(opt("previews") && CGPreflightScreenCaptureAccess()) [self loadSources];
    }
    [self captureVisible];
}
- (void)loadSources {
    NSInteger token=self.stamp;
    [SCShareableContent getShareableContentExcludingDesktopWindows:YES onScreenWindowsOnly:NO
        completionHandler:^(SCShareableContent *content,NSError * __unused error){
        NSMutableDictionary *sources=[NSMutableDictionary dictionary];
        for(SCWindow *w in content.windows) sources[@(w.windowID)]=w;
        dispatch_async(dispatch_get_main_queue(),^{
            if(self.stamp!=token) return;
            self.sources=sources;
            [self captureVisible];
        });
    }];
}
// Limit simultaneous system capture requests and discard stale session callbacks.
- (void)captureVisible {
    if(!self.sources.count || !self.selected) return;
    for(int i=-1;i<_gridLayout.windows.count && self.active<3;i++) {
        Item *item=i<0 ? self.selected : self.children[i];
        SCWindow *source=self.sources[@(item.wid)];
        BOOL detail=self.zoom && i<0;
        if(!source || CGRectIsEmpty(source.frame) ||
           [(detail ? self.enlarged : self.tried) containsObject:item]) continue;
        if(detail) [self.enlarged addObject:item];
        [self.tried addObject:item];
        self.active++;
        NSInteger token=self.stamp;
        SCContentFilter *filter=[[SCContentFilter alloc] initWithDesktopIndependentWindow:source];
        SCStreamConfiguration *cfg=[SCStreamConfiguration new];
        cfg.showsCursor=NO; cfg.ignoreShadowsSingleWindow=YES;
        CGSize s=source.frame.size;
        // Use small images for the full grid and request detail only on demand.
        CGFloat pixels=detail ? 1024 : clamp(_gridLayout.windows.dx*2,80,520);
        CGFloat k=MIN(2.0,pixels/MAX(s.width,s.height));
        cfg.width=MAX(2,round(s.width*k)); cfg.height=MAX(2,round(s.height*k));
        [SCScreenshotManager captureImageWithFilter:filter configuration:cfg
            completionHandler:^(CGImageRef image,NSError * __unused error){
            if(image) CGImageRetain(image);
            dispatch_async(dispatch_get_main_queue(),^{
                if(token==self.stamp) {
                    if(image && (detail || !item.shot)) item.shot=[[NSImage alloc] initWithCGImage:image size:NSZeroSize];
                    self.active--;
                    self.needsDisplay=YES;
                    [self captureVisible];
                }
                if(image) CGImageRelease(image);
            });
        }];
    }
}
- (void)drawRect:(NSRect)dirty {
    if(!self.items.count) return;
    if(self.grouped) {
        for(int i=0;i<_gridLayout.apps.count;i++) {
            NSRect r=[self icon:i];
            NSRunningApplication *a=self.apps[i].app;
            BOOL active=[a isEqual:self.selected.app];
            BOOL names=NSWidth(r)>=52;
            CGFloat gap=MIN(5,NSWidth(r)*0.08);
            if(active) fill(r,MIN(13,NSWidth(r)/4),white(0.21));
            NSRect icon=NSInsetRect(r,gap,gap);
            if(names) icon.size.height-=17;
            picture(a.icon,icon);
            if(names) label(a.localizedName,NSMakeRect(NSMinX(r)+3,NSMaxY(r)-19,NSWidth(r)-6,17),
                            11,active?1:0.78,NSTextAlignmentCenter);
        }
        fill(NSMakeRect(20,_gridLayout.windowTop-7,NSWidth(self.bounds)-40,1),0,white(0.13));
    }
    for(int i=0;i<_gridLayout.windows.count;i++) {
        Item *it=self.children[i];
        NSRect r=[self card:i];
        BOOL active=it==self.selected;
        if(active) {
            CGFloat radius=MIN(13,NSWidth(r)/5);
            fill(r,radius,white(0.2));
            NSBezierPath *outline=[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r,1,1)
                xRadius:radius yRadius:radius];
            [white(0.75) setStroke]; outline.lineWidth=1.5; [outline stroke];
        }
        CGFloat pad=MIN(10,NSWidth(r)*0.055);
        NSRect preview=NSInsetRect(r,pad,pad);
        BOOL names=NSWidth(r)>=82;
        if(names) preview.size.height-=20;
        if(it.shot) {
            picture(it.shot,preview);
            CGFloat badge=MIN(35,NSHeight(preview)*0.36);
            picture(it.app.icon,NSMakeRect(NSMaxX(preview)-badge,NSMaxY(preview)-badge,badge,badge));
        } else picture(it.app.icon,NSInsetRect(preview,pad,NSHeight(preview)*0.12));
        NSString *title=it.title.length ? it.title : it.app.localizedName;
        if(it.minimized || it.hidden || it.otherSpace) title=[NSString stringWithFormat:@"%@ · %@",
            it.minimized?@"最小化":it.hidden?@"隐藏":@"其他桌面",title];
        if(names) label(title,NSMakeRect(NSMinX(r)+6,NSMaxY(r)-22,NSWidth(r)-12,18),
                        NSWidth(r)<120 ? 11 : 12,active?1:0.84,NSTextAlignmentCenter);
        if(active && !it.appOnly && NSWidth(r)>=64) {
            NSRect close=[self closeRect:r];
            fill(close,10,[NSColor colorWithWhite:0.06 alpha:0.8]);
            label(@"×",NSOffsetRect(close,0,-1),16,1,NSTextAlignmentCenter);
        }
    }
    if(self.zoom) picture(self.selected.shot ?: self.selected.app.icon,rect(_gridLayout.detail));
    CGFloat width=NSWidth(self.bounds),y=NSHeight(self.bounds)-30;
    NSString *context=self.selected.app.localizedName;
    if(self.selected.title.length && ![context isEqual:self.selected.title])
        context=[context stringByAppendingFormat:@"  ·  %@",self.selected.title];
    if(self.displays.count>1 && !self.selected.appOnly) {
        NSInteger idx=screenIndex(self.selected.frame,self.displays);
        context=[context stringByAppendingFormat:@"  ·  %ld %@",(long)idx+1,self.displays[idx].localizedName];
    }
    label(context,NSMakeRect(21,y,width-112,19),12,0.81,NSTextAlignmentLeft);
    NSString *pos=[NSString stringWithFormat:@"%lu / %lu",(unsigned long)[self.children indexOfObject:self.selected]+1,
                   (unsigned long)self.children.count];
    label(pos,NSMakeRect(width-89,y,68,19),12,0.68,NSTextAlignmentRight);
}
- (void)handlePointer:(NSEvent *)event click:(BOOL)click {
    NSPoint p=[self convertPoint:event.locationInWindow fromView:nil];
    if(click && self.zoom && NSPointInRect(p,rect(_gridLayout.detail))) { self.onPick(self.selected); return; }
    for(int i=0;i<_gridLayout.windows.count;i++) if(NSPointInRect(p,[self card:i])) {
        Item *it=self.children[i];
        if(click && NSWidth([self card:i])>=64 && !it.appOnly && self.selected==it && NSPointInRect(p,[self closeRect:[self card:i]])) self.onClose(it);
        else if(click) self.onPick(it);
        else if(self.selected!=it) self.onHover(it);
        return;
    }
    for(int i=0;i<_gridLayout.apps.count;i++) if(NSPointInRect(p,[self icon:i])) {
        Item *it=self.apps[i];
        if(click) self.onPick(it);
        else if(![it.app isEqual:self.selected.app]) self.onHover(it);
        return;
    }
}
- (void)mouseDown:(NSEvent *)event { [self handlePointer:event click:YES]; }
- (void)mouseMoved:(NSEvent *)event {
    if(opt("hover") && (event.deltaX || event.deltaY)) [self handlePointer:event click:NO];
}
@end
