#pragma once
#include "Core.h"

typedef struct {
    int count, columns, rows;
    double dx, dy;
} Grid;

typedef struct {
    Grid apps, windows;
    double width, height, windowTop;
    Box detail;
} Layout;

// Choose the largest cell that fits the entire list. Prefer fewer rows on a
// tie, and the smallest column count for that row count to balance short rows.
static inline Grid fitGrid(int count,double width,double height,double preferred,double aspect) {
    Grid best={0};
    for(int cols=1;cols<=count;cols++) {
        int rows=1+(count-1)/cols;
        double dx=fmin(preferred,fmin(width/cols,height/(aspect*rows)));
        if(dx>best.dx || (dx==best.dx && rows<best.rows))
            best=(Grid){count,cols,rows,dx,dx*aspect};
    }
    return best;
}
static inline Layout overview(double width,double height,int apps,int windows,double preferred,bool zoom) {
    // Dimensions in points, relative to the display's visible frame.
    double availableW=width-58, availableH=height-84;
    double appGap=apps ? 14 : 0;
    Grid icons=fitGrid(apps,availableW,availableH*0.35,78,1.08);
    double top=12+icons.rows*icons.dy+appGap;
    double room=availableH-(top-12);
    double detailH=zoom ? fmin(440,fmin(room*0.48,availableW*0.62)) : 0;
    Grid cards=fitGrid(windows,availableW,room-detailH,preferred,0.8);
    double content=fmax(icons.columns*icons.dx,cards.columns*cards.dx);
    double w=ceil(fmax(fmax(content,detailH*1.55),fmin(300,availableW)))+26;
    double end=top+cards.rows*cards.dy;
    Box detail=zoom ? (Box){13,end+4,w-26,detailH-8} : (Box){0};
    return (Layout){icons,cards,w,ceil(end+detailH)+40,top,detail};
}
static inline int rowLength(Grid g,int row) {
    int remaining=g.count-row*g.columns;
    return remaining<g.columns ? remaining : g.columns;
}
// Drawing and pointer hit testing use identical geometry, including the last row.
static inline Box cellBox(Grid g,int index,double panelWidth,double top) {
    int row=index/g.columns;
    double left=(panelWidth-rowLength(g,row)*g.dx)*0.5;
    double gap=fmin(3,g.dx*0.04);
    return (Box){left+(index%g.columns)*g.dx+gap,top+row*g.dy+gap,g.dx-2*gap,g.dy-2*gap};
}
static inline int adjacentRow(Grid g,int index,int direction) {
    if(g.rows<=1) return cycle(index,direction,g.count);
    int row=index/g.columns, target=cycle(row,direction,g.rows);
    int n=rowLength(g,target);
    double column=index%g.columns + (n-rowLength(g,row))*0.5;
    return target*g.columns+(int)clamp(round(column),0,n-1);
}
