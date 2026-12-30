#pragma once
#include <math.h>
#include <stdint.h>
#include <stdbool.h>

typedef struct { double x,y,w,h; } Box;
static inline double clamp(double x,double lo,double hi) {
    return fmax(lo,fmin(x,hi));
}
static inline double overlap(Box a,Box b) {
    return fmax(0,fmin(a.x+a.w,b.x+b.w)-fmax(a.x,b.x)) *
           fmax(0,fmin(a.y+a.h,b.y+b.h)-fmax(a.y,b.y));
}
// Keep size where possible and retain relative position within usable space.
static inline double projectAxis(double x,double w,double from,double span,double to,double dest) {
    double fraction = span>w ? clamp((x-from)/(span-w),0,1) : 0.5;
    return round(to+fraction*fmax(0,dest-w));
}
static inline Box transfer(Box r,Box a,Box b) {
    return (Box){projectAxis(r.x,r.w,a.x,a.w,b.x,b.w),
                 projectAxis(r.y,r.h,a.y,a.h,b.y,b.h),
                 fmin(r.w,b.w), fmin(r.h,b.h)};
}
static inline int cycle(int i,int step,int n) {
    return n>0 ? ((i+step)%n+n)%n : -1;
}
enum Action {Windows,SameApp,Grouped,PrevScreen,NextScreen,MovePrev,MoveNext,PrevSpace,NextSpace,ActionCount};
typedef struct { int key; uint64_t mods; } Shortcut;
static inline bool matches(Shortcut s,int key,uint64_t mods,int action,uint64_t shift) {
    return s.key>=0 && s.key==key && (action<Grouped+1 ? mods&~shift : mods)==s.mods;
}
static inline bool conflict(Shortcut a,int ai,Shortcut b,int bi,uint64_t shift) {
    return matches(a,b.key,b.mods,ai,shift) || matches(b,a.key,a.mods,bi,shift);
}
static inline int numberKey(int code) {
    const int keys[]={18,19,20,21,23,22,26,28,25};
    for(int i=0;i<9;i++) if(keys[i]==code) return i;
    return -1;
}
// Center the selection until a list edge is reached.
static inline int pageStart(int selection,int count,int visible) {
    if(count<=visible || visible<=0) return 0;
    int start=selection-visible/2;
    return start<0 ? 0 : start>count-visible ? count-visible : start;
}
static inline int initialChoice(int count,int delta,bool frontFirst) {
    if(count<1) return -1;
    return frontFirst || delta<0 ? cycle(0,delta,count) : 0;
}
