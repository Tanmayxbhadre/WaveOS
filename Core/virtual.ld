ENTRY(reset)
MEMORY {
 ROM (rx) : ORIGIN = 0, LENGTH = 256K
 RAM (rw) : ORIGIN = 0x20000000, LENGTH = 64K
}
SECTIONS {
 .text : { KEEP(*(.vectors)) *(.text*) *(.rodata*) } >ROM
 .ARM.exidx : { *(.ARM.exidx*) } >ROM
 .data : { *(.data*) } >RAM
 .bss (NOLOAD) : { *(.bss*) *(COMMON) } >RAM
}
