// C display adapter. The sink must consume a row before returning.
typedef unsigned short Pixel;
enum { WIDTH=240, HEIGHT=282, INK=0x0841, PAPER=0xffdc, LIME=0xcf69, MUTED=0x31c7 };
static Pixel row[WIDTH];
static const unsigned char glyphs[][7]={
 {14,17,17,17,17,17,14},{4,12,4,4,4,4,14},{14,17,1,2,4,8,31},
 {30,1,1,14,1,1,30},{2,6,10,18,31,2,2},{31,16,16,30,1,1,30},
 {14,16,16,30,17,17,14},{31,1,2,4,8,8,8},{14,17,17,14,17,17,14},
 {14,17,17,15,1,1,14},{14,17,17,31,17,17,17},{30,17,17,30,16,16,16},
 {17,27,21,17,17,17,17},{1,2,2,4,8,8,16}
};
static void span(int start,int length,Pixel color){
    for(int i=start;i<start+length && i<WIDTH;i++) if(i>=0) row[i]=color;
}
static void glyph(int y,int x,int top,int scale,u32 digit,Pixel color){
    if(y<top || y>=top+7*scale || digit>=14) return;
    int bits=glyphs[digit][(y-top)/scale];
    if(scale>4 && (y-top)%scale==scale-1) return;
    for(int j=0;j<5;j++) if(bits&(16>>j)) span(x+j*scale,scale-(scale>4),color);
}
static void pair(int y,int x,int top,int size,u32 num, Pixel color){
    glyph(y,x,top,size,num/10,color);
    glyph(y,x+6*size,top,size,num%10,color);
}
u32 scanline(u32 y){
    if(y>=HEIGHT) return 0;
    span(0,WIDTH,INK);
    u32 h=s.seconds/3600, minute=s.seconds/60%60, seconds=s.seconds%60;
    pair(y,43,17,2,s.day,PAPER); glyph(y,69,17,2,13,MUTED); pair(y,83,17,2,s.month,PAPER);
    if(s.twelve) { glyph(y,144,17,2,h>=12?11:10,LIME); glyph(y,156,17,2,12,LIME); }
    pair(y,176,17,2,seconds,LIME);
    pair(y,38,44,15,s.twelve?(h%12?h%12:12):h,PAPER);
    pair(y,38,157,15,minute,LIME);
    if(y>=264 && y<268) for(int i=0;i<60;i++) span(30+i*3,2,i<=(int)seconds?LIME:MUTED);
    return (u32)(unsigned long)row;
}
#ifndef __wasm__
typedef void (*RowSink)(u32 y,const Pixel *data,u32 count);
void paint_face(RowSink send){
    for(u32 y=0;y<HEIGHT;y++){ scanline(y); send(y,row,WIDTH); }
}
#endif
u32 touch(u32 ms,u32 x,u32 y){
    if(x>=WIDTH || y>=HEIGHT) return event(ms,TICK,0,0);
    return event(ms,TAP,x*320/WIDTH,y*380/HEIGHT);
}
