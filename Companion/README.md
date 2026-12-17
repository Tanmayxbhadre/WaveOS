# WaveOS Companion 0.3

Made for the Apple silicon Mac and your Wave Neo Plus. Requires macOS 14 or newer. The bundled app is locally signed and has no Apple notarization. To rebuild from the included source with Apple Command Line Tools, open Terminal in this folder and run:

    zsh Build.command

Pause phone Bluetooth and close other watch clients during the first connection. Open WaveOS.app. Allow Bluetooth access when prompted. If needed, check System Settings → Privacy & Security → Bluetooth. Wake the watch and click Connect. There is no need to pair from System Settings. To return to Crest, disconnect here and enable Bluetooth on the phone.

The activity panel uses the day recorded by the watch, which may differ from the Mac date. Activity sync pauses while measuring heart rate. Distance and calories appear only when included by the watch. No totals are estimated by the Mac.

Battery refreshes every 30 seconds or via the arrow. Signal refreshes every 5 seconds. Wear the watch and choose Listen. The app requests a live measurement from WA36V1 and checks both KaHa and standard Bluetooth data. Click Stop before quitting. After 45 seconds without a sample, WaveOS requests a stop automatically. If Bluetooth drops, check the watch to confirm the sensor stopped. A dash means no current sample. Pulse clears after 15 seconds without a sample. The line shows the latest 40 samples in this session. Stop or disconnect to clear them.

The app only connects to the exact watch name. It reads standard device information and battery data and optionally subscribes to heart rate. Vendor commands request live step updates, daily activity and heart rate start or stop. No firmware updates, analytics, network services or saved health history. The local connection log keeps 60 events in memory. After a dropped connection the app tries again. If scanning times out, click Connect.

Tests from this folder:

    swiftc Watch.swift Tests.swift -o /tmp/WaveOSTests && /tmp/WaveOSTests
