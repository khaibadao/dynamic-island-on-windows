# Dynamic Island — notes for Claude

The owner is **JackerBit** (Le Khai), an FPT University student. **Write to him in Vietnamese.** He's
a former coder, so technical explanations are fine, but keep replies short and concrete.

This repo is his fork `khaibadao/dynamic-island-on-windows`. It holds two apps:
- **Windows** (root folder): WPF / .NET 8. Stable is v2.9.0. He shares it with friends via GitHub Releases.
- **Mac** (`mac/`): SwiftUI. Current version is in `mac/VERSION` (0.2.0-beta.10 when this was written). He
  runs it on a MacBook Pro M1 Pro (a real notch). Most current work is here.

## His command workflow (follow it exactly)

**ALWAYS wait for his command before updating anything.** ("LUÔN LUÔN ĐỢI LỆNH TỪ TÔI, SAU ĐÓ MỚI ĐƯỢC
TIẾN HÀNH CẬP NHẬP!") Propose and explain first; only act when he says go.

| He writes | You do |
|---|---|
| **Lỗi** … | Record the bug (diagnose if you can). **Don't fix it yet.** |
| **Bổ sung** … | Record the addition. Don't build it yet. |
| **Đề xuất** | Propose ideas for him to pick from. |
| **List** | List everything pending (bugs, additions, chosen proposals). |
| **Update** | Read the pending list back, ask anything still unclear, then do *all* of it in one go. |
| **Release** / "đăng beta" | Publish. See "Releasing" below. |

- **Visual changes: show him first.** Send screenshots or a demo before publishing. A Mac release goes
  out only after he has seen it and says "đăng beta…" / "Release".
- Keep a running pending list in the conversation, and repeat it when you finish a step.
- He tests on the real Mac and sends phone photos. A screenshot can't show what the notch hides
  (the hardware notch covers pixels that screenshots still capture), so ask for a phone photo when
  something near the notch looks wrong.

## Security rules

- Never ask for or accept GitHub passwords or tokens.
- Never push to or open PRs against the upstream repo (`sadeeshasathsara/...`). Only `khaibadao`.
- Notification, clipboard and audio data stay on the machine. The audio tap only computes 7 levels;
  nothing is stored or sent.

## Mac app

### Build and run on this Mac

```bash
xcode-select --install          # once
brew install cmake              # once; needed for browser "now playing" (mediaremote-adapter)
cd mac
swift test --filter IslandCoreTests   # 28 tests, must pass
./build.sh                      # release build → /Applications/DynamicIsland.app, then opens it
```

- **This Mac has only the Command Line Tools on the macOS 27 SDK**: there `@State` is a macro whose
  plugin ships only with full Xcode, so a plain build fails in files nobody touched. Build with
  `SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk ./build.sh`. XCTest is missing too,
  so `swift test` can't run here: CI runs the tests.
- `build.sh` bundles mediaremote-adapter at commit `9e9dcbe4f05e322a35e818c256b3e960c3a74f28`, signs
  ad-hoc, and replaces the installed app.
- Logs: run `/Applications/DynamicIsland.app/Contents/MacOS/DynamicIsland` from a terminal to see output.
- Picture mode (no GPU needed):
  - `DynamicIsland --snapshot <dir> list` lists the scenes.
  - `DynamicIsland --snapshot <dir> <scene>` renders one scene to a PNG (980×440).
  - On this Mac, `ImageRenderer` paints a yellow "can't draw" box over the open panel: set
    `DI_SNAPSHOT_WINDOW=1` to render through an off-screen window instead.
  - Scenes and parts are defined in `Snapshot.swift`.

### Layout

- `Package.swift`: Swift 5.9, macOS 13. Three targets:
  - `IslandCore`: Foundation-only logic, unit tested.
  - `DynamicIsland`: the app.
  - `IslandCoreTests`.
- `Sources/IslandCore/`:
  - `ScheduleImport.swift`: Google Sheet / xlsx / csv / ics / FAP text / photo → classes. A port of the Windows ScheduleImport.
  - `Planner.swift`: deadlines, quick timer ("15p nấu mì"), timetable helpers.
  - `Lyrics.swift`: LRC parsing.
  - `Rx.swift`: regex and date helpers.
- `Sources/DynamicIsland/` (main files):
  - `IslandModel.swift`: all state. Tabs, alerts (`alert(... urgent:)`), pill sizes (`collapsedWidth`, `pillHeight`, `expandedSize`), reminders wiring.
  - `IslandView.swift`: the pill. `NotchShape` with shoulders, `CollapsedView` (leaf / time / progress line / bars), `Bars`, alert view.
  - `ExpandedView.swift`: the open panel. Header, side tabs (`SideTabButton` with hover), music tab, lyrics, marquee.
  - `NotchController.swift`:
    - The window and pointer tracking. The panel opens only at the top edge (top 3 pt); over the pill it just fades to 0.15.
    - Full-screen hide, sideways swipe between tabs.
  - `MusicService.swift`: mediaremote-adapter stream plus an AppleScript fallback. `tidy()` strips "| Messenger" and the like.
  - `AudioLevels.swift`: real sound bars through a Core Audio process tap (macOS 14.2+, `NSAudioCaptureUsageDescription`). Falls back to the animation when it hears nothing.
  - `FocusService.swift`, `FocusTab.swift`, `Trees.swift`, `FocusWidget.swift`: Trồng cây (12 trees, unlocks, Pomodoro, deep focus, stats).
  - `DeadlineService.swift`, `ScheduleService.swift`, `PlannerTabs.swift`: Hạn chót and Lịch học. Reminder steps:
    - deadlines: 3d / 1d / 6h / 1h / 15m / due;
    - classes: 30 / 10 / 0 min, plus 7:00 today and 20:00 tomorrow.
  - `ClipboardService.swift`, `ClipboardTab.swift`: Copy (AES-GCM, key in Keychain).
  - `Ambient.swift`: music-coloured backdrop (`Palette.rich`). `Cat.swift`: Mây, the cat in the panel header.
  - `NotificationMirror.swift`, `NotificationsTab.swift`: other apps' notifications. Reads macOS's banners through Accessibility, shows them on the island, closes the banner (`mirrorBanners`, `mutedApps`). Text is in memory only. The first banners' AX *shape* (no text) goes to `~/Library/Application Support/DynamicIsland/banner-shape.log`. Read it if mirroring breaks after a macOS update. Ad-hoc builds lose the Accessibility grant: toggle it off and on.
  - Messages (`IslandView.AlertBubble`): a dot drops out of the notch, then spreads into a bubble under the pill. Shown 2.6 s; hover holds it; leaving gives 0.6 s; a two-finger swipe right flings it away (`NotchController.swipeOnAlert`).
  - `Updater.swift`: in-app updates from GitHub tags `mac-v…`, with SHA-256 check. `SettingsWindow.swift`, `Presence.swift` (full screen / camera).
- `Support/Info.plist` (`__VERSION__` is replaced at build). `RELEASE_NOTES.md` is the release body (Vietnamese).

### Gotchas learned the hard way

- **The notch hides pixels.** Keep the pill exactly the notch height. Put nothing at the notch's bottom
  edge unless the pill reaches below it: the progress line sits in a 3 pt strip under the notch.
- **The type checker can hang on long expressions.** Use explicit types, split long string interpolations, and avoid
  ternaries inside arithmetic. Compiler flags already warn above 400 ms.
- `.clipped()` does not stop hit-testing. Decorative overflow needs `.allowsHitTesting(false)`; the
  scrolling title once blocked the tab icons.
- A paused `TimelineView` doesn't re-measure. Put the `GeometryReader` outside it.
- In snapshot mode, `Store.inMemory = true` and `AnimClock.fixed` sets the time. Intel runners have no GPU, so no Canvas
  or blur in anything that is snapshotted (`Theme.noGPU`).

### Releasing (Mac)

1. Bump `mac/VERSION` (betas: `0.2.0-beta.N`) and rewrite `mac/RELEASE_NOTES.md`. Write it in Vietnamese, with the
   install command pointing at the new tag. **Double-check the version in the notes**: once a release went
   out with the previous version's notes.
2. Commit and push to `main` of `khaibadao/dynamic-island-on-windows`.
3. Run `gh workflow run mac.yml -R khaibadao/dynamic-island-on-windows --ref main -f publish=true -f runner=macos-15`
   (switch runner to `macos-15-intel` or `macos-26` if it sits queued).
4. The workflow tests, builds a universal app, bundles the adapter, renders snapshots to the `mac-snapshots`
   branch, zips it, and publishes tag `mac-v<version>` as a **pre-release, not latest**, with `.zip` +
   `.sha256`. Windows' updater only looks at the latest release, so it is unaffected.
5. Install command for him:
   ```
   pkill -x DynamicIsland; curl -L -o /tmp/di.zip https://github.com/khaibadao/dynamic-island-on-windows/releases/download/mac-v<ver>/DynamicIsland-mac.zip && rm -rf /Applications/DynamicIsland.app && ditto -x -k /tmp/di.zip /Applications && open /Applications/DynamicIsland.app
   ```
   He can also use the app's menu: **Kiểm tra cập nhật → Cập nhật ngay**.

## Choices he has made (don't undo)

- No eyes on the notch, no cat on the closed pill, no vinyl record. Mây lives only in the panel header.
- Closed pill:
  - notch height, no white edge, round capsule ends with curved shoulders, snug width;
  - left: leaf (tree), cup (break), stopwatch, or music note;
  - right: round bold digits (no LED style) or sound bars;
  - a progress line along the bottom.
- Backdrop follows the song's colours, made deep and saturated (`Palette.rich`), on every tab.
- No message when the song changes. Messages are big and stay 8 s; urgent ones stay until the panel opens and play a sound.
- Tab hover: each tab's own colour.
- Windows-only things the Mac can't do: per-app volume. (Notifications tab and hiding duplicate banners now exist on the Mac through Accessibility.)
- Messages are short like on Windows (about 2 s), drop out of the notch as a dot and spread sideways; a two-finger swipe right dismisses any of them, urgent ones included.
- Windows: **Cỡ tai thỏ** in the tray menu (auto by screen width, or 0.9 / 1 / 1.15 / 1.3), done as one `LayoutTransform` on `SizeRoot`.

## Pending (as of 2026-12-21)

- Released Windows 2.10.0 (stable, latest) and Mac 0.2.0-beta.10 (still a beta: he has not checked it on the Mac yet; make it stable only when he says so). Waiting for his feedback:
  - Mac: banner mirroring on the real Mac (it was never tested with real banners: no Accessibility in the shell). The drop-and-spread message. Widget drag and fade. Clipboard grid and drag-out.
  - Windows: Cỡ tai thỏ, including whether Tự động picks well on friends' screens. The image grid. Both were written without a Windows build here.
- Not done: scaling the separate Windows notification island (IslandWindow) with Cỡ tai thỏ.
- Proposals he hasn't picked yet:
  - next class countdown on the pill;
  - urgent deadline on the pill;
  - shortcuts ⌃⌥Space and ⌘1–5;
  - current lyric line on the pill.
- Older Windows items: the Lịch học jump-to-Sunday bug, confirmation of the autostart fix, and the Hạn chót black background.
