# Atlas Files

An offline Android file manager by Soufiane Ait benyahya.
No ads, no account, everything stays on your phone.

![Atlas Files icon](icon-1024.png)

## Features

- **Browse & manage** — folders with breadcrumbs, list/grid, sort, hidden
  files, multi-select, copy/cut/paste, rename, batch rename, share, details
- **Categories** — images, videos, audio, documents, APKs, archives,
  recent and large files with counts and sizes
- **Search** — instant indexed search across storage with relevance ranking
- **Trash** — deletes go to Trash first, with Undo, restore, and automatic
  permanent removal after 30 days
- **Cleaner** — duplicate finder (byte-verified, never deletes every copy),
  similar-photo groups, "safe to clear" junk with explanations, empty
  folders, biggest folders, largest files
- **Viewers built in** — photos (swipe), video (fullscreen, speed, seek),
  PDF (zoom), Word/Excel/PowerPoint/OpenDocument/EPUB/CSV/RTF, text editor
- **Archives** — create ZIP (optional AES-256 password), extract
  ZIP/TAR/GZ/BZ2/XZ
- **Wi-Fi transfer** — PIN-protected local server: browse, preview images
  and video, search, upload and download from your laptop browser
- **App manager** — apps sorted by size, APK backup, uninstall, settings
- **Dual pane** — two folders side by side on tablet, stacked on phone
- **Battery guard** — background scans pause, Wi-Fi transfer stops after
  10 idle minutes

## Build

Flutter, Android arm64:

```bash
flutter build apk --release --target-platform android-arm64
```

## Tests

```bash
flutter test
```
