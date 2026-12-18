// Hardware-neutral entry points shared by the ARM reference target and host tests.
#include "core.c"

void board_boot(u32 milliseconds, u32 preferences) {
    boot(milliseconds, preferences);
}

u32 board_step(u32 milliseconds, u32 inputEvent, u32 x, u32 y) {
    return event(milliseconds, inputEvent, x, y);
}

void board_set_clock(u32 seconds, u32 day, u32 month, u32 weekday) {
    clock_set(seconds, day, month, weekday);
}

// Grid is currently the only face with a native renderer.
// The display driver consumes each RGB565 row before the callback returns.
int board_render_grid(RowSink output) {
    if (!output || s.screen != FACE || s.face != 3) return 0;
    paint_face(output);
    return 1;
}
