#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>
#import "Grid.h"

#define prefs NSUserDefaults.standardUserDefaults
#define opt(k) [prefs boolForKey:@k]
#define keyMask (kCGEventFlagMaskCommand|kCGEventFlagMaskControl|kCGEventFlagMaskShift|kCGEventFlagMaskAlternate)
#define shiftMask kCGEventFlagMaskShift

@interface Item : NSObject
@property(strong) NSRunningApplication *app;
@property(copy) NSString *title;
@property CGWindowID wid;
@property CGRect frame;
@property(strong) id element;
@property BOOL minimized,hidden,otherSpace,appOnly;
@property(strong) NSImage *shot;
@end

NSArray<NSScreen *> *screens(void);
CGRect quartz(NSRect frame);
NSInteger screenIndex(CGRect frame,NSArray<NSScreen *> *list);
NSInteger pointerScreen(NSArray<NSScreen *> *list);
static inline BOOL isFinder(NSRunningApplication *app) {
    return [app.bundleIdentifier isEqualToString:@"com.apple.finder"];
}
NSArray<Item *> *visibleItems(void);
NSProgress *fetchExtras(NSArray<Item *> *visible,void (^done)(NSArray<Item *> *));
void perform(Item *item,int key);
void changeDisplay(int delta,int absolute,BOOL move);
void toast(NSString *text,NSScreen *screen);
void registerDefaults(void);
Shortcut binding(int i);
NSString *shortcutText(int i);
NSString *actionName(int i);
BOOL setBinding(int i,Shortcut s);
void resetBindings(void);
void settings(void);
BOOL isRecording(void);
BOOL keyboardReady(void);
void checkKeyboard(void);

@interface Board : NSView
@property(copy) void (^onHover)(Item *);
- (Item *)verticalNeighbor:(int)direction;
@property(copy) void (^onPick)(Item *);
@property(copy) void (^onClose)(Item *);
- (void)prepare:(NSArray<Item *> *)items selected:(Item *)selected grouped:(BOOL)grouped screen:(NSScreen *)screen;
- (void)clearPreviews;
- (void)present:(NSArray<Item *> *)items selected:(Item *)selected
        grouped:(BOOL)grouped screen:(NSScreen *)screen zoom:(BOOL)zoom;
- (void)dismiss;
@end
void setPaused(BOOL value);
BOOL paused(void);
void cancelBoard(void);
void clearPreviews(void);
void recordKey(int key,uint64_t mods);
