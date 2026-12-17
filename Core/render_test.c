#include "core.c"
static u32 lines;
static void sink(u32 y,const Pixel *p,u32 count) {
    if(y!=lines || count!=240 || p!=row) __builtin_trap();
    ++lines;
}
int main(void) {
    boot(0,47); event(1000,0,0,0);
    for(int h=0;h<24;h++){
        clock_set(h*3600+3599,31,12,4);
        paint_face(sink);
        if(lines!=282) return 1;
        lines=0;
    }
    return 0;
}
