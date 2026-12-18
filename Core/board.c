// Hypothetical Cortex-M4 board, 16 MHz. RAM mailbox for a simulator host.
#include "board_runtime.c"
static volatile u32 ms;
volatile u32 input[3];
volatile u32 page;
void tick(void) { ++ms; }
void fault(void) { for(;;) {} }
void reset(void) {
    ms=0; input[0]=0; board_boot(0,35);
    volatile u32 *sys=(volatile u32 *)0xE000E010;
    sys[1]=15999; sys[2]=0; sys[0]=7;
    for(;;) {
        u32 k=input[0];
        page=board_step(ms,k,input[1],input[2]);
        if(k) input[0]=0;
        __asm volatile("wfi");
    }
}
__attribute__((section(".vectors"),used))
const unsigned long vectors[16]={0x20010000,(unsigned long)reset,[2 ... 14]=(unsigned long)fault,[15]=(unsigned long)tick};
