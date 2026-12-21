# simcarplay

**CarPlay in the iOS Simulator with Xcode 27.** Xcode 27 replaced the Simulator app with Device Hub,
which has CarPlay greyed out for simulators, so the old *I/O → External Displays → CarPlay* menu is
gone. `simcarplay` brings it back: one command turns on CarPlay for a simulator and opens a CarPlay
window on your Mac that you can click like a touchscreen. Your app's CarPlay scene shows up in it,
just like in a car.

- Works with iOS 26.5 and iOS 27.x simulators (tested with Xcode 27.3).
- No Apple CarPlay entitlement approval, Device Hub, older Xcode or real iPhone needed.
- Nothing is installed system-wide except an optional `simcarplay` command link.

## Quick start

```bash
git clone <this repo's URL> simcarplay
```

```bash
cd simcarplay && ./install.sh
```

Then start an iPhone simulator (for example by running your app from Xcode) and run:

```bash
simcarplay on
```

With no simulator name, `simcarplay on` uses **the iPhone simulator that's already running**, so this
is usually all you need. It restarts that simulator with a CarPlay screen and opens a window titled
**CarPlay — iPhone …** with the CarPlay home screen. Your installed apps that support CarPlay appear
on it; click one to open it.

To also reopen your app after the restart:

```bash
simcarplay on --launch com.example.yourapp
```

If more than one iPhone simulator is running, or you want a specific one, name it:

```bash
simcarplay on "iPhone 18 Pro"
```

When you're done:

```bash
simcarplay off --reboot
```

## Requirements

- An **Apple silicon** Mac with **Xcode 27.x** (tested on 27.3), opened once, and selected with
  `xcode-select` (any install location or app name works, e.g. `Xcode-beta.app`; check with
  `xcode-select -p`).
- At least one **iOS simulator runtime** (Xcode → Settings → Components) and an **iPhone simulator**.

`./install.sh` checks these, builds the helpers from source with your Xcode, and links `simcarplay`
into `/usr/local/bin` (or `~/.local/bin`). Rerun it after every Xcode update.

## Commands

| Command | What it does |
|---|---|
| `simcarplay on [device] [--launch <bundle id>]` | Restarts the simulator with a CarPlay screen, starts CarPlay and opens the CarPlay window. `--launch` reopens an installed app afterwards. |
| `simcarplay view [device]` | Reopens the CarPlay window if you closed it. |
| `simcarplay off [device] [--reboot]` | Stops CarPlay and removes everything simcarplay set up. `--reboot` also restarts the simulator so it's fully back to normal. |
| `simcarplay status [device]` | Shows whether CarPlay is set up and the window is open. |
| `simcarplay hd [--base <model>] [--size 1920x1080\|1280x720] [--runtime <version>] [--remove]` | Creates (or removes) a simulator with a sharp high-resolution CarPlay screen. See below. |
| `simcarplay uninstall [--dry-run] [--yes]` | Removes everything simcarplay set up. See [Uninstall](#uninstall). |

`[device]` is a simulator name (`"iPhone 18 Pro"`) or UDID. Without it, the booted iPhone simulator is
used.

## Sharp, high-resolution CarPlay (recommended)

Xcode's simulators boot their CarPlay (TVOut) screen at 720×480 at 1x, which looks soft on a Retina
Mac, and CarPlay only renders at the size the screen had **when the simulator booted**, so it can't
be resized later. `simcarplay hd` creates a simulator whose CarPlay screen boots at 1920×1080 @2x
(a 960×540-point car display, drawn pixel-for-pixel on Retina):

```bash
simcarplay hd
```

This copies an iPhone device type (default `iPhone 18 Pro`) into
`~/Library/Developer/CoreSimulator/Profiles/DeviceTypes/` as **"iPhone 18 Pro (CarPlay HD)"** with
the higher-resolution CarPlay screen, and creates a simulator from it on your newest iOS runtime.
Xcode's own files aren't touched. Then install your app on that simulator (pick it as the run
destination in Xcode) and:

```bash
simcarplay on "iPhone 18 Pro (CarPlay HD)"
```

Options: `--size 1280x720` (a 640×360-point screen), `--base "iPhone 17"` (another model),
`--runtime 27.2` (a specific iOS version). `simcarplay hd --remove` deletes the simulator and the
device type again.

A new simulator starts empty: install your app on it before `simcarplay on`, or the CarPlay home
screen won't list it.

## Typical workflow

1. Boot an iPhone simulator (pick it as Xcode's run destination, or `xcrun simctl boot "iPhone 18 Pro"`).
2. Install your app on it once (Run from Xcode).
3. Turn CarPlay on and reopen your app:

   ```bash
   simcarplay on --launch com.example.yourapp
   ```

   `simcarplay on` **restarts the simulator** (about 15 seconds), because CarPlay only attaches to the
   car screen reliably from a fresh boot. Apps running in the simulator are closed by the restart.
4. Click your app on the CarPlay home screen. Keep running/debugging from Xcode as usual; the
   CarPlay window stays open.
5. If you install an app for the first time *after* `simcarplay on`, run `simcarplay on` again so the
   CarPlay home screen lists it.

## What your app needs

- A CarPlay scene in `Info.plist`: `UIApplicationSceneManifest → UISceneConfigurations →
  CPTemplateApplicationSceneSessionRoleApplication`, with your `CPTemplateApplicationSceneDelegate`
  class.
- A CarPlay entitlement key (for example `com.apple.developer.carplay-maps`,
  `…carplay-audio`, `…carplay-driving-task`) in the entitlements file your **Debug simulator build**
  is signed with (`CODE_SIGN_ENTITLEMENTS`). The simulator doesn't check provisioning profiles, so
  Apple's approval is only needed to run on a real iPhone.

Check a built app with:

```bash
codesign -d --entitlements - path/to/YourApp.app | grep carplay
```

## Limitations

- The car screen is 720×480 at 1x on regular simulators, or 1920×1080/1280×720 at 2x on `simcarplay hd`
  simulators. Touch only (no knob, no instrument cluster screen).
- Tested on iOS 26.5 and 27.2 runtimes; other versions should work but are untested.
- Clicks right at the window's left edge can be treated as edge swipes.
- It relies on **private Xcode frameworks** (CoreSimulator, SimulatorKit). A future Xcode can break
  it: rerun `./install.sh` first; if it still fails, the code in `src/` needs updating.
- For navigation testing, set the simulator's location with Xcode's *Debug → Simulate Location*, or:

  ```bash
  xcrun simctl location booted set 28.6139,77.2090
  ```

## Troubleshooting

| Problem | Fix |
|---|---|
| CarPlay window is black | `simcarplay off --reboot`, then `simcarplay on` |
| "could not start the CarPlay session" | `simcarplay off`, then `simcarplay on` |
| Window doesn't open / SimulatorKit errors | Check `xcode-select -p` points at Xcode 27, then rerun `./install.sh` |
| Your app isn't on the CarPlay home screen | Check the scene and entitlement above; make sure the app is installed on the simulator named in the window title; run `simcarplay on` again |
| `simcarplay: command not found` | Run it as `./simcarplay` from this folder, or add `~/.local/bin` to your PATH (see install output) |
| macOS keeps showing **"PosterBoard quit unexpectedly"** | A StandBy/Lock Screen poster in that simulator's data got half-written, usually because the simulator was shut down during its first-boot setup. Find the entry named in the crash log ("descriptors must have descriptorIdentifiers : …ClockPosterExtension:configuration:&lt;ID&gt;") under `~/Library/Developer/CoreSimulator/Devices/<UDID>/data/Library/Application Support/PRBPosterExtensionDataStore/`, move that `configurations/<ID>` folder out, and PosterBoard recovers. Or erase the simulator (Device Hub, or `xcrun simctl erase <UDID>` while it's shut down) to reset it completely. |

## Uninstall

```bash
simcarplay uninstall
```

It lists what it will remove and asks before doing anything:

- stops CarPlay and closes CarPlay windows on booted simulators, and removes the injected fix from them;
- deletes the car-display file from every simulator that has one;
- deletes the `(CarPlay HD)` device types made by `simcarplay hd`, **and the simulators created from
  them (including their installed apps and data)**;
- removes the `simcarplay` command link and the `build/` folder.

It never changes Xcode's own files and doesn't delete the simcarplay folder; delete that yourself to
remove simcarplay completely. Use `--dry-run` to only see the list, or `--yes` to skip the question.
Simulators that had CarPlay on lose the car display at their next restart.

## How it works

The old Simulator app did the first three steps itself; `simcarplay` redoes them with Xcode 27's
frameworks and adds fixes for bugs in the iOS 27 simulator runtime.

1. **Car display.** Writes `extended_display.plist` into the simulator's data folder
   (`~/Library/Developer/CoreSimulator/Devices/<UDID>/data/Library/Application Support/Simulator/`)
   with `stark: true` (Apple's internal name for CarPlay), the input type, and the screen `width`
   and `height`. At boot, iOS turns the simulator's TVOut screen into a car display from this file.
   Without `width`/`height` CarPlay lays out a 0×0 screen and stays black.
2. **Session and touch.** Switches on that screen, starts the CarPlay session
   (`-[SimDevice enableCarPlay:error:]`) and registers a CarPlay touch device
   (`src/simcarplayctl.m`).
3. **Window.** Shows the screen in a Mac window using SimulatorKit's own `SimDisplayView`, which also
   turns mouse clicks into touches (`src/CarPlayViewer.m`).
4. **iOS 27 fixes** (`src/cpfix.m`, loaded into that simulator's processes with
   `launchctl setenv DYLD_INSERT_LIBRARIES`; it only acts inside three Apple CarPlay processes and only
   adds what's missing):
   - CarPlay's home screen calls `-[CARSession appearancePreference]`, which the simulator's CarKit
     doesn't have → crash on connect. Added, returning "automatic".
   - `CarPlayTemplateUIHost` (draws third-party templates) calls `-vehicleSupportsDestinationSharing`
     on a delegate that lacks it → crash when showing a map template. Added, returning NO.
   - `carkitd` treats the simulated car (which has no accessory) as a "partial" session and forces a
     rebuild hundreds of times a second (1–2 CPU cores; CarPlay Settings then gets killed by iOS's
     watchdog). Those forced rebuilds are limited to one every 10 seconds while there's no accessory.

`simcarplay off` undoes all of it: it stops the session, closes the window, removes the plist and the
injected library.

## Repository layout

```
simcarplay           the command
install.sh           checks Xcode, builds, links the command onto PATH
build.sh             builds the helpers into build/ (called by install.sh)
src/simcarplayctl.m  CarPlay session + touch device helper
src/CarPlayViewer.m  the CarPlay window
src/cpfix.m          iOS 27 simulator fixes (runs inside the simulator)
docs/                project-specific guides
extras/setloc        unrelated bonus: set a real iPhone's GPS location via devicectl
```

## Not affiliated with Apple

This uses private, undocumented parts of Xcode and the iOS Simulator. It's a development aid, not an
Apple tool, and can stop working with any Xcode update.
