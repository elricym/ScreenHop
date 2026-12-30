#import "PreviewCache.h"

@interface PreviewEntry : NSObject
@property(strong) NSImage *image;
@property(strong) NSRunningApplication *owner;
@property double captured;
@property BOOL detail;
@end
@implementation PreviewEntry
@end

@implementation PreviewCache {
    NSCache<NSNumber *,PreviewEntry *> *_images;
}
- (instancetype)init {
    if((self=[super init])) {
        _images=[NSCache new];
        _images.countLimit=128;
        _images.totalCostLimit=64*1024*1024;
    }
    return self;
}

- (NSImage *)imageForKey:(NSNumber *)key owner:(NSRunningApplication *)owner
                   atTime:(double)now hasDetail:(BOOL *)hasDetail refresh:(BOOL *)refresh {
    *refresh=YES;
    *hasDetail=NO;
    if(!key.unsignedLongLongValue) return nil;
    PreviewEntry *entry=[_images objectForKey:key];
    if(!entry) return nil;
    PreviewDecision decision=previewDecision(!owner.terminated && [entry.owner isEqual:owner],
                                            now-entry.captured);
    if(decision==PreviewMiss) {
        [_images removeObjectForKey:key];
        return nil;
    }
    *hasDetail=entry.detail;
    *refresh=decision==PreviewRefresh;
    return entry.image;
}

- (NSImage *)store:(CGImageRef)image key:(NSNumber *)key owner:(NSRunningApplication *)owner
       atTime:(double)now detail:(BOOL)detail {
    if(!image || !key.unsignedLongLongValue || !owner || owner.terminated) return nil;
    PreviewEntry *entry=[PreviewEntry new];
    entry.image=[[NSImage alloc] initWithCGImage:image size:NSZeroSize];
    entry.owner=owner;
    entry.captured=now;
    entry.detail=detail;
    if(entry.image) [_images setObject:entry forKey:key cost:CGImageGetBytesPerRow(image)*CGImageGetHeight(image)];
    return entry.image;
}

- (void)clear { [_images removeAllObjects]; }
@end
