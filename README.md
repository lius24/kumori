# Kumori

English · [简体中文](README.zh-CN.md)

(Called Orbit until 2026-12-07. The name is Japanese 曇り, "cloudy".)

A macOS menu-bar tool. While dragging a file in Finder (or an image out of a browser), tap **Shift** once (no need to hold it) and a ring of bubbles appears next to the pointer. Let go toward a bubble to convert the file, copy its text, copy it as an image, compress it, copy its path, AirDrop it or move it to the Trash. Everything runs on your Mac; nothing goes online. Open source under the [MIT License](LICENSE). [Download it](#install) or build it from source.

![Drag Beach.heic, tap Shift, let go on Compress to Zip, then JPG, then PDF](docs/media/convert.gif)

*Start dragging, tap Shift, let go toward a bubble.*

## What it does

| Dragged file | Converts to |
|---|---|
| HEIC / JPG / PNG / WebP / TIFF | JPG, PNG, HEIC, WebP (not its own format), PDF |
| docx / doc / rtf | PDF (exported with Microsoft Word; if Word isn't available, macOS converts it and a notification warns the layout may differ) |
| Several files onto PDF | Opens the "Combine into PDF" window: reorder, rotate, delete pages; make one PDF or one PDF per file |

| Action bubble | Works on | What it does |
|---|---|---|
| Copy Text | Images, PDFs | Recognizes Chinese and English text and puts it on the clipboard (a PDF's text layer is used directly). Unreadable files are skipped and named in the notification. If you copy something else while it works, that isn't overwritten: click **Copy** in the notification instead |
| Copy as Image | Images | Puts the image itself on the clipboard, ready to paste into a chat (unreadable files are skipped; your own copy in the meantime isn't overwritten either) |
| Compress to Zip | Any files or folders | Makes a zip next to them, like Finder's Compress: `name.zip` for one item, `Archive.zip` for several |
| Copy Path | Any files or folders | Puts the full path on the clipboard, one per line |
| AirDrop | Any files or folders | Its bubble always sits straight down. Opens the system AirDrop sheet; returns to your app afterwards |
| Move to Trash | Any files or folders | Moves to the Trash; the notification has a **Put Back** button. It sits counter-clockwise next to AirDrop and only selects when you aim at it and drag right up to it (it turns red). Hidden when notifications are off, since Put Back would be unreachable |

- Output goes next to the original. Taken names get " 2", " 3": **nothing is ever overwritten**.
- Only a Shift press **after** the drag starts counts: Shift-clicking files to select them and then dragging doesn't open the ring.
- Bubbles magnify like the Dock toward the direction you drag; on a trackpad, changing bubble gives a light click. Its strength follows System Settings → Trackpad → Click: at Light it's barely noticeable, especially while your finger is moving; Medium or Firm makes it clear.
- Letting go in the middle of the ring, or outside it, cancels.
- When the result isn't next to the original (clipboard, Downloads, Trash), a notification says where it went.
- **Images dragged out of Safari or Chrome** open the ring too: convert, make a PDF, copy text, copy as image, AirDrop; results go to Downloads. The screenshot thumbnail in the corner of the screen works the same way.
- At most 8 bubbles. Untick the ones you don't use under menu-bar icon → **Bubbles**. When an image drag has too many, Convert to HEIC → Convert to WebP → Copy Path → Compress to Zip hide first; the menu says so at the bottom.
- The menu-bar icon also pauses Kumori and toggles Open at Login.
- English and Chinese: pick **System Default**, **简体中文** or **English** under menu-bar icon → **Language**; Kumori relaunches to apply it (after any conversion or Combine into PDF window in progress). System Default uses whichever of Chinese or English comes first in your Mac's language list, and English if neither is there.

![Drag a PDF onto Copy Text, then paste it into Notes](docs/media/copy-text.gif)

*Copy Text: the PDF's text goes straight to the clipboard.*

![Drag two PDFs onto PDF, reorder pages, export one file](docs/media/combine.gif)

*Several files onto PDF: reorder pages, then export.*

## Requirements

- macOS 15 (Sequoia) or later. Tested on macOS 15.0.1 and macOS 27, both on Apple silicon; the download is a universal app, but Intel Macs are untested.
- WebP output needs `cwebp`: `brew install webp`. Without it there's no WebP bubble.
- Word documents to PDF work best with Microsoft Word installed; the first time, macOS asks to let Kumori control Microsoft Word.
- **No** Accessibility, Input Monitoring or other permissions needed.

## Install

1. Download `Kumori-<version>.dmg` from [Releases](https://github.com/lius24/kumori/releases/latest), open it and drag Kumori into Applications.
2. Open Kumori. Kumori is not signed with an Apple Developer ID or notarized, so the first time macOS says **"Kumori" Not Opened**. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down to **Security** and click **Open Anyway** next to "Kumori" was blocked, then enter your password.
4. Open Kumori again and click **Open Anyway**. Its icon appears in the menu bar. You only do this once.

Or skip steps 2–4 in Terminal: `xattr -dr com.apple.quarantine /Applications/Kumori.app`

Each release lists SHA-256 checksums in `SHA256SUMS.txt`: `shasum -a 256 Kumori-<version>.dmg`.

## Build from source

Needs Xcode 27 (or its command-line tools).

```sh
scripts/make-signing-cert.sh   # once: creates the self-signed "Orbit Local Signing" certificate in the login
                               # keychain, so macOS permissions survive rebuilds (name kept from before the rename)
scripts/build-app.sh           # builds dist/Kumori.app
scripts/install.sh             # installs to ~/Applications/Kumori.app and opens it
swift test                     # runs the unit tests
scripts/package-release.sh     # universal build + dist/release/Kumori-<version>.dmg, .zip and SHA256SUMS.txt
```

## Known limits

- Photos dragged out of the Photos app, screenshot thumbnails and web images can be converted (results go to Downloads), but don't get Move to Trash, Compress to Zip or Copy Path: they have no real original location, and Kumori never touches the Photos library.
- One web image per drag.
- Finder's Cmd+Z can't undo Kumori; use **Put Back** in the notification for the Trash.
- No Esc to cancel (it would need the Accessibility permission, and Kumori asks for none).
- Video, audio and PDF compression are out of scope for the first version.

## Layout

```
Sources/KumoriCore   logic and converters (formats, direction, naming, ImageIO, PDF, Word, merge model) — unit-tested
Sources/Kumori       the menu-bar app (drag watching, bubble panel, merge window)
Tests/KumoriCoreTests
Packaging/           Info.plist, icon, languages
scripts/             build, signing, install, icon drawing
docs/                design docs (docs/design), experiment notes, demo GIFs
```

## License

[MIT](LICENSE) © 2026 lius24
