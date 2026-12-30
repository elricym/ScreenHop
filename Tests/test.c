#include <assert.h>
#include <stdio.h>
#include "../Sources/Core.h"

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
    for(int n=1;n<80;n++) for(int k=1;k<=n;k++) for(int i=0;i<n;i++) {
        int first=pageStart(i,n,k);
        assert(first>=0 && first+k<=n);
        assert(first<=i && i<first+k);
    }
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
