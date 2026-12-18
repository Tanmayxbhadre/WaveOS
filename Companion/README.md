# WaveOS Companion 0.21

Made for the Apple silicon Mac and your Wave Neo Plus. Requires macOS 14 or newer. The bundled app is locally signed and has no Apple notarization. To rebuild from the included source with Apple Command Line Tools, open Terminal in this folder and run:

    zsh Build.command

Pause phone Bluetooth and close other watch clients during the first connection. Open WaveOS.app. Allow Bluetooth access when prompted. If needed, check System Settings → Privacy & Security → Bluetooth. Wake the watch and click Connect. There is no need to pair from System Settings. To return to Crest, disconnect here and enable Bluetooth on the phone.

The activity panel uses the day recorded by the watch, which may differ from the Mac date. Activity sync pauses while measuring heart rate. Distance and calories appear only when included by the watch. No totals are estimated by the Mac.

Battery refreshes every 30 seconds or via the arrow. Signal refreshes every 5 seconds. Wear the watch and choose Listen. The app requests a live measurement from WA36V1 and checks both KaHa and standard Bluetooth data. Click Stop before quitting. After 45 seconds without a sample, WaveOS requests a stop automatically. If Bluetooth drops, check the watch to confirm the sensor stopped. A dash means no current sample. Pulse clears after 15 seconds without a sample. The line shows the latest 40 samples in this session. Stop or disconnect to clear them.

The app only connects to the exact watch name. It reads standard device information and battery data and optionally subscribes to heart rate. Vendor commands request live steps, activity, heart rate and installed face information. Choosing a different installed face and confirming Switch requests a change. No firmware updates, analytics, network services or saved health history. The local connection log keeps 60 events in memory. After a dropped connection the app tries again. If scanning times out, click Connect.

Tests from this folder:

    swiftc Watch.swift FaceUpload.swift StudioFace.swift Tests.swift -o /tmp/WaveOSTests && /tmp/WaveOSTests

## Installed watch faces (experimental)
Quit older Companion versions. Pause phone Bluetooth, open WaveOS.app and enter the exact Bluetooth name from the watch About page in Watch. This name is stored locally on the Mac. Once connected, open Faces and choose Refresh faces. Wait for activity sync or stop an active heart-rate session first.

Refresh queries the current face and installed IDs. To switch, choose another listed ID, confirm Switch and wait for the watch to report the new current ID. If the current ID is missing or unlisted, you can still confirm a listed target. In that case returning to the previous design may require the watch itself. A change is confirmed only after a matching readback. IDs higher than 255 are disabled. If the list cannot be confirmed, the selector stays disabled. No custom asset uploads, face deletion or firmware operations are included.

The face protocol is based on the KaHa GetCurrentWatchFaceReq, GetWatchFaceListReq and SetCurrentWatchFaceReq formats. The owner confirmed switching among seven installed faces on WA36V1 firmware 0.00.50.

## First Light

Open Collection even while disconnected. Select any design to enlarge it and use the arrows to browse. The time format control affects digital clocks. These six live previews run locally. Faces still controls only the designs already installed on the watch.

## Read image IDs (experimental)

Connect, stop heart rate, wait for activity sync, then open Faces and click Read image IDs. This optional query sends 02 13 04 00 from the KaHa SDK GetImageIdListReq. Only single-frame responses with a matching header, length, count and unique little-endian IDs are accepted. The list clears on disconnect. Silence or a fragmented reply is inconclusive. Image IDs are separate from installed face IDs and cannot establish free space or upload support. Image ID listing was confirmed on WA36V1.

Reference [GetImageIdListReq](https://github.com/MinatiScape/boat-crest/blob/master/sources/com/coveiot/sdk/ble/api/request/GetImageIdListReq.java).

## Read backgrounds (experimental)

On WA36V1 firmware 0.00.50, Bluetooth acknowledged the query without a matching reply. This query is optional and independent of installed face switching.

In Faces, click Read backgrounds. The optional query sends 02 16 04 00. The decoder expects one 82 16 frame with a count and little-endian face/image ID pairs. The count is a working assumption. Unknown frames and timeouts are inconclusive. The displayed pairs are the last successful read, cleared on disconnect or a new query. They do not establish upload permissions. Example mappings in tests are synthetic.

SDK references for [request](https://github.com/MinatiScape/boat-crest/blob/master/sources/com/coveiot/sdk/ble/api/request/GetWatchfaceBackgroundReq.java), [response](https://github.com/MinatiScape/boat-crest/blob/master/sources/com/coveiot/sdk/ble/api/response/GetWatchfaceBackgroundRes.java) and [field order](https://github.com/MinatiScape/boat-crest/blob/master/sources/com/coveiot/sdk/ble/api/model/BleWatchFaceBackgroundInfo.java).

### Background diagnostics in 0.8

Faces requests the current face and list when opened and ready. Wait for this to finish, then choose Read backgrounds once. After 12 seconds without a matching reply, the status distinguishes a request that was never sent, missing Bluetooth write acknowledgement and an acknowledged write. An acknowledgement alone does not confirm firmware support. Up to four distinct two-byte notification headers may appear, including unrelated live activity. The diagnostic stores no notification payload. Reading image IDs leaves the background result visible. No image is uploaded or deleted.

## Photo backgrounds in 0.10

Open Collection → Save background and choose Sahyadri or Tide. The 240 × 282 PNG excludes all time, date and moving layers. Transfer the image to your phone and use the photo picker in Crest if available. Choose a white clock near the top. Check the preview before applying. Crest supplies the clock and handles any transfer to the watch. This does not install a First Light renderer or use the Bluetooth upload protocol.

## Watch Studio

Click Studio in Companion to open the editor in your default browser, or open the built WaveOS-Watch-Studio.html directly. Choose a preset or import a photo. Studio centre-crops photos to 240 × 282. Drag the clock and date or use the position sliders. Save design downloads an editable JSON file that you can reopen in Studio.

Export background PNG saves the artwork for Crest. In Crest, select My creation → Create a watch face → Background. Import the PNG and set the time and date there. The preview's text and grid are excluded from the PNG. The editor runs offline.

## Direct upload in 0.12

Open Faces and refresh. With custom face #16385 active on WA36V1 firmware 0.00.50, choose Apply to Watch and select the verified Sahyadri or Tide test file. Confirm the replacement and keep the watch connected until it acknowledges the transfer. Both assets replace the same slot. The face ID readback confirms the active slot. The watch display confirms the artwork.

The two files are local to the original test and are excluded from this repository and app bundle. The app only accepts those two exact file contents. The direct transfer was verified on the physical watch with the command-line prototype. The Companion controls use the same packet format and still need an on-watch test.


## Apply a Studio background in 0.13

Connect the watch and select custom face #16385 on the watch. Open Studio, choose or import a background, then click Apply Background to Watch. If the button is unavailable, click Refresh faces. On first use select the verified sahyadri-captured.bin. WaveOS validates the exact template and stores a private copy under Application Support.

Studio sends the 240 × 282 background to slot #16385 using the proven transfer. The template controls watch typography, clock and date position. The editable preview layout remains in the Studio design file. Export Background PNG and Save Design remain available for browser use.


## Companion workflow in 0.14

Open Faces → Apply to Watch and choose Sahyadri or Tide. To apply your own background, open Studio, import the photo and use Apply Background to Watch. Both use the same verified template and transfer control. The watch must have custom face #16385 active. Text edits in Studio are preview settings.

A personal build may include the verified template as an app resource. The public source and generic build exclude the captured binary. The generic app uses the existing private template in Application Support, or prompts once to set it up.

## Quick photo upload in 0.15

Connect the watch and click Apply Photo to Watch on the main window. The photo picker starts the upload when you click Apply Photo. Companion centre-crops the photo to 240 × 282 and checks the active face before sending. Select custom face #16385 on the watch if the check fails. The watch keeps the template clock and date. Studio has a direct Apply to Watch button at the top for edited backgrounds.

## Watch face customization in 0.16

Open Studio inside Companion. The live clock supports its original typeface, Serif and Mono, a compact size range, colour and position. The live date supports colour, position and visibility. Background controls include dimming, a coloured frame and a short label with its own font and colour. Choose Apply to Watch to send the artwork and live widget settings to slot #16385.

The app validates the existing Sahyadri template, then edits only its verified background, position records and glyph blocks. Default settings produce the previously tested Tide payload byte for byte. Generated settings and upload packet reconstruction were tested offline. New customization options require confirmation on the physical watch.


## Layout checksum in 0.17

Studio regenerates the little-endian CRC-16/CCITT-FALSE at bytes 6–7 from bytes 10 through 691 after applying layout changes. Defaults regenerate the exact Tide file. In 0.16 the watch could acknowledge the transfer while still showing a factory face after a layout edit. After applying the new build, verify that the edited artwork and live clock appear on the display.


## Restore the custom face in 0.18

Studio → Restore Sahyadri reloads the exact original face while a known factory face #0–#6 or custom slot #16385 is active. Studio edits still require the custom face to be active. If the watch acknowledges recovery and stays on the factory face, open its face picker and select Sahyadri. The factory-active recovery path requires its first test on the watch.


## Studio details in 0.19

Classic, Lower, Split and Clock only configure the live widget positions and date visibility. Move the widgets with sliders or drag them. Sliders show the selected values. Rounded and digit spacing update the native clock glyphs and digit positions. Adjust the artwork tint, label size and label position in Background details. Apply to Watch sends both the edited live settings and the artwork.

## Hardware report in 0.20

After connecting, click Copy hardware report in Device details. The report contains model, firmware, hardware revision, manufacturer, the update-family code if the watch exposes it and the optional Bluetooth Plug and Play ID. The vendor service read is limited to FFF1. This feature does not write to the update service. Serial numbers, Bluetooth addresses, battery and activity readings are excluded.

The RealSil SDK maps code 0x0B to BB2, an update family. An exact SoC, panel controller, touch controller and stock recovery procedure are still needed for the physical OS port.

- [boAt Wave Neo Plus hardware specifications](https://support.boat-lifestyle.com/articles/wearables/watch-wave-neo-plus/65b113fc07d20c2769281ea0)
- [RealSil device information parser](https://github.com/MinatiScape/boat-crest/blob/master/sources/com/realsil/sdk/dfu/model/DeviceInfo.java)
- [RealSil family constants](https://github.com/MinatiScape/boat-crest/blob/master/sources/com/realsil/sdk/dfu/DfuConstants.java)

## Connection discovery in 0.21

The initial connection discovers the standard Companion services. It accepts an exact match to either the watch's advertised name or the name cached by macOS. In Device details → Hardware report, select Read extra identifiers for the optional FFF1 and Plug and Play reads. Copy report is available independently of these optional reads.
