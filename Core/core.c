// WaveOS: single-owner event loop. Millisecond counters wrap modulo 2^32.
typedef unsigned int u32;
enum {BOOT, FACE, APPS, TIMER, STOPWATCH, SETTINGS, QUICK, LIGHT, ASLEEP, ALARM};
enum {TICK, TAP, BUTTON, LEFT, RIGHT, UP, DOWN, REBOOT};
typedef struct {
    u32 screen, face, brightness, timeout, twelve, now, last, started;
    u32 preset, remaining, timerOn, elapsed, running, lap, seconds, day, month, weekday;
} State;
static State s;
static u32 lastClock;
u32 state(void) { return (u32)(unsigned long)&s; }
void clock_set(u32 sec,u32 day,u32 month,u32 weekday) {
    s.seconds=sec%86400; s.day=day; s.month=month; s.weekday=weekday; lastClock=s.now;
}
void boot(u32 now, u32 config) {
    s.screen=BOOT; s.face=((config%4)+4*((config>>7)%4))%10; s.brightness=(config/4)%4; s.timeout=((config/16)%4)%3;
    s.twelve=(config/64)%2; s.now=s.last=s.started=lastClock=now;
    s.preset=s.remaining=60000; s.timerOn=s.elapsed=s.running=s.lap=0;
    s.seconds=s.weekday=0; s.day=s.month=1;
}
u32 settings(void) { return s.face%4+128*(s.face/4)+4*s.brightness+16*s.timeout+64*s.twelve; }
static void advance(u32 t) {
    u32 dt=t-s.now; s.now=t;
    u32 sec=(t-lastClock)/1000;
    s.seconds=(s.seconds+sec)%86400; lastClock+=sec*1000;
    if(s.screen==BOOT && t-s.started>=900) s.screen=FACE;
    if(s.running) s.elapsed=(dt>=86400000-s.elapsed)?0:s.elapsed+dt;
    if(s.timerOn) {
        if(dt>=s.remaining) { s.remaining=s.timerOn=0; s.screen=ALARM; s.last=t; }
        else s.remaining-=dt;
    }
    if(s.screen!=BOOT && s.screen!=ALARM && s.screen!=LIGHT && t-s.last>=(s.timeout==0?15000:s.timeout==1?30000:60000))
        s.screen=ASLEEP;
}
u32 event(u32 time,u32 key,u32 x,u32 y) {
    advance(time);
    if(key==REBOOT) { boot(time,settings()); return s.screen; }
    if(!key || s.screen==BOOT) return s.screen;
    s.last=time;
    if(s.screen==ASLEEP) { s.screen=FACE; return FACE; }
    if(s.screen==ALARM) { s.remaining=s.preset; s.screen=TIMER; return TIMER; }
    if(key==BUTTON) s.screen=s.screen==FACE?APPS:FACE;
    else if(key==RIGHT) s.screen=s.screen==FACE?QUICK:s.screen==APPS||s.screen==QUICK?FACE:APPS;
    else if(s.screen==FACE) {
        if(key==DOWN) s.screen=QUICK;
        else if(key==LEFT) s.face=(s.face+1)%10;
        else s.screen=APPS;
    } else if(key==TAP && x<320 && y<380) {
        if(s.screen!=LIGHT && y<56 && x<70) s.screen=s.screen==APPS||s.screen==QUICK?FACE:APPS;
        else switch(s.screen) {
            case APPS:
                if(y>=70 && y<340) {
                    u32 row=(y-70)/68;
                    if(row==3) {s.face=(s.face+1)%10; s.screen=FACE;}
                    else s.screen=TIMER+row;
                } break;
            case TIMER:
                if(y>=190 && y<258 && !s.timerOn) {
                    u32 n=x<108?1:x<212?5:10;
                    s.preset=s.remaining=n*60000;
                } else if(y>=276 && y<352) {
                    if(x<120) {s.timerOn=0;s.remaining=s.preset;}
                    else s.timerOn^=1;
                } break;
            case STOPWATCH:
                if(y>=276 && y<352) {
                    if(x>=120) s.running^=1;
                    else if(s.running) s.lap=s.elapsed;
                    else s.elapsed=s.lap=0;
                } break;
            case SETTINGS:
                if(y>=70 && y<340) { switch((y-70)/68) {
                    case 0:s.face=(s.face+1)%10; break;
                    case 1:s.twelve^=1; break;
                    case 2:s.brightness=(s.brightness+1)%4; break;
                    case 3:s.timeout=(s.timeout+1)%3; break;
                } } break;
            case QUICK:
                if(y>=76 && y<207) { if(x<160) s.brightness=(s.brightness+1)%4; else s.screen=LIGHT; }
                else if(y>=225 && y<335) s.screen=x<160?ASLEEP:SETTINGS;
                break;
            case LIGHT:s.screen=FACE;break;
        }
    }
    return s.screen;
}

#include "display.c"
