# ShutterUp

A macOS menu bar app that plays a cinematic camera shutter animation whenever you unlock your screen — complete with a custom nameboard and your choice of color palette.

## What it does

- Displays a full-screen shutter animation when your Mac wakes from lock
- Shows a **nameboard** (your logo or name) as the shutter opens
- Plays a **shutter sound** on unlock
- Lives quietly in the menu bar — no Dock icon
- Launches automatically at login after setup

## Features

- 4 built-in color palettes: Crimson, Navy, Forest, Carbon
- Upload any PNG as your nameboard (drag & drop or file picker)
- Live preview in the setup window before committing
- Universal binary (Apple Silicon + Intel)

## Requirements

- macOS 13 Ventura or later
- Xcode 15+ (to build from source)

## Build from source

```bash
bash build.sh
```

Output: `dist/ShutterUp.zip`

To install: unzip → drag to `/Applications` → right-click and choose **Open** (required on first launch for ad-hoc signed builds).

## Usage

1. Launch ShutterUp — the setup window appears on first run
2. Upload your nameboard PNG and pick a shutter color
3. Click **Start** — ShutterUp registers as a login item and runs in the background
4. Lock your screen (`Control + Command + Q`) and unlock to see it in action

To change settings later, click the menu bar icon → **Open ShutterUp…**

## License

MIT — see [LICENSE](LICENSE)
