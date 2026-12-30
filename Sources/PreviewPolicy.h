#pragma once
#include <stdint.h>
#include <stdbool.h>

// A CGWindowID alone is not an identity across process lifetimes.
static inline uint64_t previewKey(int32_t pid, uint32_t wid) {
    if(pid<=0 || !wid) return 0;
    return ((uint64_t)(uint32_t)pid << 32) | wid;
}

enum { PreviewLifetime=300 };
typedef enum { PreviewMiss, PreviewRefresh, PreviewReuse } PreviewDecision;

static inline PreviewDecision previewDecision(bool sameOwner, double age) {
    if(!sameOwner || age<0 || age>=PreviewLifetime) return PreviewMiss;
    if(age>=0.75) return PreviewRefresh;
    return PreviewReuse;
}
