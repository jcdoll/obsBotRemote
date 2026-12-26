# OBSBOT Remote

Native macOS menu bar controller for using the OBSBOT Smart Remote 2 with an OBSBOT Tiny-series camera.

OBSBOT Remote is distributed as a Homebrew cask. The app starts remote control when launched, listens for the remote's enabled keyboard shortcuts, and sends camera controls through Apple system frameworks.

![OBSBOT Remote Camera Controls window](docs/media/obsbot-remote-camera-controls.png)

## Install With Homebrew

```bash
brew tap jcdoll/tap
brew install --cask obsbot-remote
open -a "OBSBOT Remote"
```

Homebrew may warn that `jcdoll/tap` is not trusted. To allow only this app from the tap, trust the cask instead of the whole tap:

```bash
brew trust --cask jcdoll/tap/obsbot-remote
```

Homebrew trust is a local allowlist for loading non-official tap items. It is separate from macOS app security; OBSBOT Remote releases are still Developer ID signed, notarized, and checked by Gatekeeper. If you later want to remove the Homebrew allowlist entry:

```bash
brew untrust --cask jcdoll/tap/obsbot-remote
```

Connect the OBSBOT Smart Remote 2 USB dongle and the OBSBOT camera before launching the app. The video icon opens the menu with Stop Remote or Start Remote, Camera Controls, Auto Sleep, Log, and Quit.

Uninstall:

```bash
brew uninstall --cask obsbot-remote
```

## Use

Launch the app:

```bash
open -a "OBSBOT Remote"
```

The app starts listening for remote shortcuts at launch. Choose **Stop Remote** to pause the shortcuts or **Start Remote** to enable them again. Camera Controls and Auto Sleep remain available either way.

Choose **Auto Sleep** from the menu bar to check the camera's idle timer. Choose **Never** to disable automatic sleep, or select a delay from 2 minutes to 2 hours. The app writes the timer to the camera and checks the result. Manual Sleep and Wake still work.

Open **Camera Controls** from the menu bar. **Refresh** reads the current settings. **Sleep** and **Wake** control camera power from any tab.

- **Camera** has pan, tilt, center, zoom, AI modes and hand gestures. Hold a direction or zoom button to repeat. Step sizes also apply to the remote. **Factory Reset** asks for confirmation before restoring all camera settings and rebooting.
- **Image** has field of view, HDR, face exposure and focus, brightness, contrast, saturation and white balance. Turn off **Auto White Balance** to adjust the temperature in kelvin. **Reset Image** restores the picture adjustments and auto white balance.
- **Audio** shows the active microphone, automatic switching and the built-in pickup mode. **Mac Input** adjusts volume and mute across apps using the Tiny 3. It requires one matching USB microphone and leaves the Mac's default input selection alone.

### Wireless microphones

Turn on a paired wireless mic and click **Refresh** in **Camera Controls > Audio**. Each connected mic has a battery and charging indicator, transmitter mute and gain in 1 dB steps. Adjusting transmitter gain changes the signal before it reaches the Mac.

Noise reduction applies to all connected wireless mics. Expand **More Wireless Settings** for mono or stereo sound, the status LED, vibration and the function button. Enable the button to assign tracking, switching tracking mode, 1x zoom, auto framing or a recording command for OBSBOT Center. OBSBOT Remote does not record audio or video. Voice control source appears when the camera reports it. Wireless changes can take a few seconds to appear. The app waits for confirmation before enabling the controls again.

If a setting cannot be confirmed, the app reports that and reads the settings again. Firmware support varies. After a mic connects or disconnects, click **Refresh** to update the list.

Normal Homebrew users do not need to run key capture. The app ships with the default Smart Remote 2 keymap.

## Build From Source

Install Apple's Command Line Tools or Xcode, then validate the package:

```bash
swift build
swift run obsbot-remote-self-test
scripts/lint-swift-format.sh
scripts/install-git-hooks.sh
```

Build and run the menu bar app without installing it:

```bash
scripts/build-menu-app.sh
open ".build/OBSBOT Remote.app"
```

Install a local source build without Homebrew:

```bash
scripts/build-menu-app.sh release
mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/OBSBOT Remote.app"
ditto ".build/OBSBOT Remote.app" "$HOME/Applications/OBSBOT Remote.app"
open "$HOME/Applications/OBSBOT Remote.app"
```

Local builds are ad-hoc signed for development. Developer ID signing, notarization, GitHub release creation, and Homebrew cask updates are documented in [docs/release.md](docs/release.md).

## Remote Keymap Capture

Re-capture the keymap when setting up a different remote revision or changing enabled/disabled button behavior. The keymap lives at `Resources/remote-button-capture.json`.

Check local device visibility, then run the guided key capture:

```bash
swift run obsbot-remote doctor
swift run obsbot-remote devices
swift run obsbot-remote map-buttons --reset
```

The command prompts for each known remote button and writes `Resources/remote-button-capture.json`. Press Return to arm each capture window, press and release the named remote button, then continue through the prompts.

Verify the keymap without moving the camera:

```bash
swift run obsbot-remote listen
```

Run live terminal control:

```bash
swift run obsbot-remote control
```

Rebuild the menu app after changing `Resources/remote-button-capture.json` so the app bundle includes the new keymap:

```bash
scripts/build-menu-app.sh
open ".build/OBSBOT Remote.app"
```

Raw HID sniffing is available when debugging remote input:

```bash
swift run obsbot-remote hid-sniff --vendor-id 0x1106 --product-id 0xB106
```

The button map and enabled/disabled controls are described in [docs/remote-button-map.md](docs/remote-button-map.md).

## Camera Lab Commands

List attached USB devices:

```bash
swift run obsbot-remote devices
```

Probe camera controls:

```bash
swift run obsbot-remote camera-probe
```

Read or adjust zoom:

```bash
swift run obsbot-remote camera-zoom
swift run obsbot-remote camera-zoom --delta 10
```

Move the gimbal by raw UVC pan/tilt values:

```bash
swift run obsbot-remote camera-pan-tilt --pan <raw> --tilt <raw>
```

Read or toggle sleep/wake:

```bash
swift run obsbot-remote camera-power status
swift run obsbot-remote camera-power
swift run obsbot-remote camera-power on
swift run obsbot-remote camera-power off
```

Restore camera factory settings, recenter the gimbal, and reboot:

```bash
swift run obsbot-remote camera-reset
swift run obsbot-remote camera-reset --no-reboot
```

Inspect supported image-control ranges or set image controls:

```bash
swift run obsbot-remote camera-image
swift run obsbot-remote camera-image --reset
swift run obsbot-remote camera-image --brightness <0-100>
swift run obsbot-remote camera-image --contrast <0-100> --saturation <0-100>
swift run obsbot-remote camera-image --white-balance <kelvin>
swift run obsbot-remote camera-image --white-balance-auto on
```

Read or adjust OBSBOT camera settings:

```bash
swift run obsbot-remote camera-settings
swift run obsbot-remote camera-settings --hdr on
swift run obsbot-remote camera-settings --face-ae on
swift run obsbot-remote camera-settings --face-af on
swift run obsbot-remote camera-settings --fov medium
swift run obsbot-remote camera-ai
swift run obsbot-remote camera-ai off
```

Set hand gesture controls. `--gesture-all off` sends the SDK Tiny gesture parameter/control writes, disables hand-track pan/pitch and hand-track gimbal movement, and forces AI mode off. Selector-2 readback is best-effort and may report `tinyGestureReadback=unavailable` on observed Tiny hardware; after writes the CLI skips selector-2 readback and reports selector-6 status separately:

```bash
swift run obsbot-remote camera-gesture
swift run obsbot-remote camera-gesture --gesture-all off --dry-run
swift run obsbot-remote camera-gesture --gesture-all off
swift run obsbot-remote camera-gesture --gesture-master off
swift run obsbot-remote camera-gesture --gesture-target off
swift run obsbot-remote camera-gesture --gesture-zoom off
swift run obsbot-remote camera-gesture --gesture-dynamic-zoom off
swift run obsbot-remote camera-gesture --gesture-dynamic-zoom-direction off
swift run obsbot-remote camera-gesture --gesture-record off
swift run obsbot-remote camera-gesture --gesture-auto-frame off --selector6-gesture-zoom off
swift run obsbot-remote camera-gesture --gesture-mode close-up --gesture-zoom-ratio 200
```

Inspect OBSBOT extension-unit controls:

```bash
swift run obsbot-remote camera-xu-dump
swift run obsbot-remote camera-xu-get --unit 2 --selector 6 --length 60
```

## Documentation

- [Architecture](docs/architecture.md)
- [Hardware notes](docs/hardware-notes.md)
- [Remote button map](docs/remote-button-map.md)
- [Release process](docs/release.md)

## References

- [OBSBOT SDK](https://www.obsbot.com/sdk)
- [aaronsb/obsbot-camera-control](https://github.com/aaronsb/obsbot-camera-control)
- [cgevans/tiny2](https://github.com/cgevans/tiny2)
- [samliddicott/meet4k](https://github.com/samliddicott/meet4k)
