#include <assert.h>
#include <stdio.h>
#include "../Sources/Grid.h"
#include "../Sources/PreviewPolicy.h"
#include "../Sources/FinderPolicy.h"

static void testFinderWindows(void) {
    // Desktop may have no subrole, a standard subrole, or an explicit background layer.
    assert(!finderWindowSelectable((FinderWindowTraits){0}));
    assert(!finderWindowSelectable((FinderWindowTraits){.standard=true}));
    assert(!finderWindowSelectable((FinderWindowTraits){.fullScreen=true}));
    assert(!finderWindowSelectable((FinderWindowTraits){.backgroundLayer=true,.standard=true,
                                                         .fullScreen=true,.hasWindowControls=true}));
    // Regular Finder windows remain selectable regardless of title, size, or Space.
    assert(finderWindowSelectable((FinderWindowTraits){.standard=true,.hasWindowControls=true}));
    assert(finderWindowSelectable((FinderWindowTraits){.hasWindowControls=true}));
    assert(finderWindowSelectable((FinderWindowTraits){.standard=true,.minimized=true}));
    assert(finderWindowSelectable((FinderWindowTraits){.standard=true,.fullScreen=true}));
    assert(finderWindowSelectable((FinderWindowTraits){.dialog=true}));
    puts("PASS: Finder desktop exclusion and real Finder window selection");
}

static void testPreviews(void) {
    assert(!previewKey(0,42) && !previewKey(42,0));
    assert(previewKey(42,12)!=previewKey(41,12));
    assert(previewKey(42,12)!=previewKey(42,13));
    assert(previewKey(42,UINT32_MAX)!=previewKey(43,UINT32_MAX));
    assert(previewDecision(false,0)==PreviewMiss);
    assert(previewDecision(true,-1)==PreviewMiss);
    assert(previewDecision(true,0)==PreviewReuse);
    assert(previewDecision(true,0.749)==PreviewReuse);
    assert(previewDecision(true,0.75)==PreviewRefresh);
    assert(previewDecision(true,299.9)==PreviewRefresh);
    assert(previewDecision(true,300)==PreviewMiss);
    puts("PASS: window identity, rapid reuse, stale refresh and expiry");
}

static void checkGrid(Grid g,double panelWidth,double top,double bottom) {
    Box previous={0};
    for(int i=0;i<g.count;i++) {
        Box b=cellBox(g,i,panelWidth,top);
        assert(b.x>=12 && b.y>=top && b.w>0 && b.h>0);
        assert(b.x+b.w<=panelWidth-12 && b.y+b.h<=bottom);
        assert(i==0 || (i%g.columns ? b.x>=previous.x+previous.w : b.y>=previous.y+previous.h));
        for(int d=-1;d<=1;d+=2) {
            int next=adjacentRow(g,i,d);
            assert(next>=0 && next<g.count);
            assert(g.rows<2 || next/g.columns==cycle(i/g.columns,d,g.rows));
        }
        previous=b;
    }
}

static void testOverview(void) {
    const int screens[][2]={{320,240},{640,480},{1024,700},{1280,720},{1440,810},
                            {1080,1850},{2560,1370},{3440,1320},{600,1000}};
    const int sizes[]={152,202,258};
    const int appCounts[]={0,1,9,36,120};
    int cases=0;
    for(unsigned screen=0;screen<sizeof screens/sizeof screens[0];screen++)
    for(int size=0;size<3;size++) for(int a=0;a<5;a++) for(int zoom=0;zoom<=1;zoom++)
    for(int n=1;n<=256;n+=(n<45 ? 1 : 7)) {
        int w=screens[screen][0],h=screens[screen][1];
        Layout l=overview(w,h,appCounts[a],n,sizes[size],zoom);
        assert(l.width<=w && l.height<=h);
        assert(l.apps.count==appCounts[a] && l.windows.count==n);
        assert(l.windows.dx<=sizes[size]);
        checkGrid(l.apps,l.width,12,l.windowTop);
        checkGrid(l.windows,l.width,l.windowTop,zoom ? l.detail.y : l.height-40);
        if(zoom) {
            assert(l.detail.w>0 && l.detail.h>0 && l.detail.x>=0);
            assert(l.detail.x+l.detail.w<=l.width && l.detail.y+l.detail.h<=l.height-40);
        }
        cases++;
    }
    Layout sample=overview(1280,720,0,30,202,false);
    assert(sample.windows.rows>1 && sample.windows.columns>1);
    printf("PASS: %d single-screen layouts, grid bounds, cell spacing and navigation\n",cases);
}

int main(void) {
    for(int n=1;n<100;++n) for(int i=0;i<n;++i) {
        assert(cycle(cycle(i,-1,n),1,n)==i);
        assert(cycle(i,n*3,n)==i);
        assert(cycle(i,-n*2,n)==i);
    }
    assert(cycle(0,1,0)==-1);
    assert(initialChoice(0,1,true)==-1);
    assert(initialChoice(3,1,true)==1 && initialChoice(3,-1,true)==2);
    assert(initialChoice(3,1,false)==0 && initialChoice(1,1,true)==0);
    testOverview();
    testPreviews();
    testFinderWindows();
    assert(numberKey(22)==5 && numberKey(26)==6 && numberKey(29)==-1);
    Shortcut a={48,8},b={48,9},c={48,2};
    assert(matches(a,48,9,Windows,1));
    assert(conflict(a,Windows,b,MovePrev,1));
    assert(!conflict(a,PrevScreen,b,MovePrev,1));
    assert(!conflict(a,Windows,c,Grouped,1));
    Box l={-1920,-300,1920,1080},r={0,24,1280,700};
    assert(overlap(l,r)==0);
    assert(overlap(l,(Box){-10,0,100,200})==2000);
    Box t=transfer((Box){-800,180,800,600},l,r);
    assert(t.x==480 && t.y==124 && t.w==800 && t.h==600);
    t=transfer(l,l,r);
    assert(t.x==0 && t.y==24 && t.w==1280 && t.h==700);
    for(int x=-2500;x<1000;x+=31) for(int w=50;w<2600;w+=33) {
        Box dest=transfer((Box){x,x,w,w},l,r);
        assert(dest.x>=r.x && dest.y>=r.y);
        assert(dest.x+dest.w<=1280 && dest.y+dest.h<=724);
    }
    puts("PASS: cycling, shortcut conflicts, screen geometry and window transfer");
}
