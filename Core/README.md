# WaveOS Core 0.4
Open WaveOS.html in a recent browser offline or launch WaveSimulator.app on the development Mac. The Mac wrapper is locally signed only. The display sleeps after 60 seconds by default. Tap to wake, tap again for apps. Drag left to cycle ten faces. Sahyadri follows Grid. Drag down for quick controls. Drag right to go back. Escape acts like the side button. Restart clears timers but retains preferences. Alerts are visual only.

## Architecture
core.c is a freestanding event loop with a 72-byte state structure, a millisecond tick, button and gesture events, and clock input. shell.html supplies display rendering, pointer events, host time and browser-local preferences. The display uses a virtual 320 × 380 coordinate space. It has no Bluetooth link to your watch. The standalone HTML embeds the tested WebAssembly build.

board.c and virtual.ld are a separate illustrative Cortex-M4 target with hypothetical 16 MHz clock, 256 KiB ROM and 64 KiB RAM. The reset vector starts the same core. SysTick advances it. A virtual host may supply coordinates in input[1..2] before setting input[0] to an event. This target has no hardware display, touch, power, Bluetooth, persistent storage or RTC drivers. The ELF is link-tested only. Never flash this file to a watch. The WA36V1 chip, memory map, peripherals and firmware recovery path remain unverified.

## Development
Keep ../Companion/Collection.html alongside the Core directory for the shared artwork. Run sh build.sh with Clang, LLD, Python 3 and Node. Override LLD with the path to a multi-call lld executable if needed. Run sh MacBuild.sh on macOS with Swift to rebuild the local wrapper. Run node tests.js to check the compiled WebAssembly event loop.

## Grid and hardware status
Grid is the fourth face. The C renderer produces 240 × 282 RGB565 pixels using one 480-byte scratch row. The web host expands that into a full canvas. The other nine faces and menus still use JavaScript. Mac display scaling and the logical 320 × 380 input layout are independent of the row format. The ARM reference build includes paint_face for a future synchronous display driver. It does not operate the watch panel. Run clang -fsanitize=address,undefined render_test.c -o build/test && build/test to exercise the row sink.

WA36V1 v0.2, firmware v0.00.50. The supplied 0xFFF1 read starts with 0x0B. RealSil DeviceInfo parses the first byte as an IC type and DfuConstants defines IC_BB2 as 11. This indicates a BB2 update family only. It cannot establish the CPU, panel wiring, display controller or firmware compatibility. The 240 × 282 size is a provisional target based on third-party specifications. Before a physical port, obtain a matching schematic or board identification, supported SDK, display and touch controller part numbers and documented recovery process.

- https://github.com/MinatiScape/boat-crest/blob/master/sources/com/realsil/sdk/dfu/DfuConstants.java
- https://github.com/MinatiScape/boat-crest/blob/master/sources/com/realsil/sdk/dfu/model/DeviceInfo.java
- https://www.gizbot.com/new-wearables/boat-wave-neo-plus-662/


## Board interface in 0.4

The Cortex-M4 reference wrapper uses board_runtime.c for boot and events. The same runtime accepts time and date samples and writes the Grid face as RGB565 rows through a synchronous callback. The host test exercises boot, changing the live clock, opening apps, sleeping, waking and routing the native renderer. The build links the ARM ELF and runs this host test. It does not execute the Cortex-M4 image on WA36V1.

The next physical-port dependency is exact board identification for WA36V1 revision v0.2 and an official recovery procedure. Collect the board or SoC part number and the display and touch controller markings before choosing an SDK or implementing physical drivers. The virtual memory addresses are for the reference build only.
