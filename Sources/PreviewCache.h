#import <Cocoa/Cocoa.h>
#import "PreviewPolicy.h"

// All mutations, including capture completions, run on the main thread.
@interface PreviewCache : NSObject
- (NSImage *)imageForKey:(NSNumber *)key owner:(NSRunningApplication *)owner
                   atTime:(double)now hasDetail:(BOOL *)hasDetail refresh:(BOOL *)refresh;
- (NSImage *)store:(CGImageRef)image key:(NSNumber *)key owner:(NSRunningApplication *)owner
       atTime:(double)now detail:(BOOL)detail;
- (void)clear;
@end
