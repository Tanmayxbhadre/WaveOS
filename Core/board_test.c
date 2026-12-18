#include <assert.h>
#include <stdio.h>
#include "board_runtime.c"

static unsigned rows;
static unsigned long long fingerprint;
static void receive_row(u32 y, const Pixel *pixels, u32 count) {
    assert(y == rows++);
    assert(count == WIDTH);
    for (u32 x=0; x<count; ++x) {
        fingerprint = fingerprint * 31 + pixels[x];
    }
}

int main(void) {
    board_boot(0, 35); /* Grid, 60-second screen timeout */
    assert(board_render_grid(receive_row) == 0);
    board_set_clock(8*3600+17*60,18,12,5);
    assert(board_step(1000,TICK,0,0) == FACE);
    assert(board_render_grid(receive_row) == 1 && rows == HEIGHT);
    const unsigned long long morning = fingerprint;

    rows = fingerprint = 0;
    board_set_clock(13*3600+42*60,18,12,5);
    assert(board_render_grid(receive_row) == 1 && rows == HEIGHT);
    assert(fingerprint != morning);

    assert(board_step(1100,BUTTON,0,0) == APPS);
    assert(board_render_grid(receive_row) == 0);
    assert(board_step(1200,BUTTON,0,0) == FACE);
    assert(board_step(61200,TICK,0,0) == ASLEEP);
    assert(board_render_grid(receive_row) == 0);
    assert(board_step(61201,TAP,100,100) == FACE);
    assert(board_step(61202,LEFT,0,0) == FACE);
    assert(board_render_grid(receive_row) == 0);
    assert(board_render_grid(0) == 0);
    puts("Virtual board clock, input, sleep and RGB565 display tests passed.");
}
