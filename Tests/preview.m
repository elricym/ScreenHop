#import "../Sources/PreviewCache.h"
#include <assert.h>

// Real NSImage and NSCache behavior on macOS, no screen capture permission needed.
int main(void) {
    @autoreleasepool {
        PreviewCache *cache=[PreviewCache new];
        NSRunningApplication *app=NSRunningApplication.currentApplication;
        NSNumber *key=@(previewKey(app.processIdentifier,42));
        CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
        CGContextRef ctx=CGBitmapContextCreate(NULL,32,16,8,128,space,kCGImageAlphaPremultipliedLast);
        assert(ctx);
        CGImageRef frame=CGBitmapContextCreateImage(ctx);
        BOOL detail,refresh;
        NSImage *first=[cache store:frame key:key owner:app atTime:1 detail:NO];
        assert(first);
        assert([cache imageForKey:key owner:app atTime:1.3 hasDetail:&detail refresh:&refresh]==first);
        assert(!detail && !refresh);
        assert(![cache store:NULL key:key owner:app atTime:2 detail:NO]);
        assert([cache imageForKey:key owner:app atTime:3 hasDetail:&detail refresh:&refresh]==first && refresh);
        NSImage *second=[cache store:frame key:key owner:app atTime:4 detail:YES];
        assert(second && second!=first);
        assert([cache imageForKey:key owner:app atTime:4 hasDetail:&detail refresh:&refresh]==second && detail);
        assert(![cache imageForKey:key owner:app atTime:304 hasDetail:&detail refresh:&refresh]);
        [cache store:frame key:key owner:app atTime:305 detail:NO];
        [cache clear];
        assert(![cache imageForKey:key owner:app atTime:306 hasDetail:&detail refresh:&refresh]);
        CGImageRelease(frame);
        CGContextRelease(ctx);
        CGColorSpaceRelease(space);
        puts("PASS: cached images survive a failed refresh and clear on demand");
    }
}
