#pragma once
#include <stdbool.h>

// The Finder desktop can appear in AXWindows even though the normal CG list
// excludes desktop elements. Neither localized titles nor size identify it.
typedef struct {
    bool backgroundLayer;
    bool hasWindowControls;
    bool dialog;
    bool standard;
    bool minimized;
    bool fullScreen;
} FinderWindowTraits;

static inline bool finderWindowSelectable(FinderWindowTraits w) {
    if(w.backgroundLayer) return false;
    return w.hasWindowControls || w.dialog || (w.standard && (w.minimized || w.fullScreen));
}
