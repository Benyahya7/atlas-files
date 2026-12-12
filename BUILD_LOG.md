# Atlas Files — build log

## 2026-12-11 — v1.0.0 build started
- Plan approved by Soufiane ("Build it as planned"): home with storage + shortcuts
  (Downloads, Pictures, Documents, Music, Videos, APKs, Recent, Large files),
  browse all folders, search, sort, list/grid, hidden toggle, multi-select
  copy/move/rename/delete/share/details, create folder, open in other apps,
  image thumbnails, ZIP create/extract, dark design, no ads/account, offline.
- Flutter project created at ~/workspace/atlas-files, package
  com.atlasfiles.atlas_files, app label "Atlas Files".
- VM build fixes applied: local Gradle dist, -Xmx3G, egress proxy lines.
- AndroidManifest: MANAGE_EXTERNAL_STORAGE, READ (<=32), WRITE (<=29),
  REQUEST_INSTALL_PACKAGES, FileProvider (res/xml/file_paths.xml).
- MainActivity.kt: MethodChannel "atlas_files/native" — all-files access
  check/request, storage info (StatFs), app dir, open file, share files.
- Launcher icon generated (navy rounded square, amber folder, teal mountain).
- No third-party pub packages: ZIP, scanning, settings all hand-written.
- lib/main.dart written (~2,640 lines): permission gate, home (storage card,
  folder shortcuts, 8 categories with live counts), browser (breadcrumb,
  list/grid, sort, hidden toggle, search), multi-select copy/cut/paste,
  rename, delete with confirm, share, details, new folder/text file,
  ZIP create/extract (hand-written engine, store+deflate, UTF-8, traversal
  guard), image viewer, text editor, settings persisted to app folder.
- flutter analyze: no errors (9 info lints, 2 async-context guards fixed).
- flutter test: 5/5 passed, including ZIP round-trip validated with system
  `unzip -t`, and extracting a ZIP made by system `zip`.
- Building release APK arm64 (his OnePlus 8T + Galaxy Tab S7 FE are arm64).
- Build SUCCEEDED 2026-12-11 23:02 EST: app-release.apk 17.6 MB, 247.6s Gradle.
- Verified with aapt2: package com.atlasfiles.atlas_files, version 1.0.0 (1),
  label "Atlas Files", launchable-activity
  com.atlasfiles.atlas_files.MainActivity, native-code arm64-v8a,
  permissions MANAGE_EXTERNAL_STORAGE / READ (<=32) / WRITE (<=29) /
  REQUEST_INSTALL_PACKAGES all declared.
- Delivered as ~/workspace/your_files/AtlasFiles-1.0.0.apk,
  md5 ed49cfc8e79c616851e70b7cae4d835c (matches build output).
- NOT yet tested on his phone — awaiting his verdict.

## 2026-12-11 — v1.1.0 bundle (his "Build the v1.1 bundle")
- Trash: delete now moves to /storage/emulated/0/.AtlasFilesTrash with a
  .atlasmeta.json sidecar (original path, size, date); Undo in snackbar;
  Trash screen with restore / delete forever / empty trash; auto-clean
  after 30 days on home refresh; trash excluded from all scans/search.
- Storage cleaner screen: duplicate finder (size + head/tail FNV hash,
  newest copy kept, others pre-selected), empty folders, biggest folders
  with size bars. Deletes go to Trash, never permanent.
- Favorites (star a folder from its menu or the folder's ⋮ menu; chips on
  home, tap x to remove) + Recent folders (last 8, chips on home).
  Both persisted in settings.json.
- Batch rename: select 2+ items, rename icon in app bar, pattern with {n},
  start number, live preview, extension kept, conflict check, two-phase
  rename via temp names.
- Version bumped to 1.1.0+2. flutter analyze: no errors.
- flutter test: 9/9 passed (4 new: batchName, duplicates, empty folders,
  top folders).
- v1.1.0 build SUCCEEDED: 17.8 MB, Gradle 89.4s. aapt2 verified package,
  version, label, launchable activity, arm64. Delivered as
  ~/workspace/your_files/AtlasFiles-1.1.0.apk. Phone test pending.

## 2026-12-11 — v1.1.1 cleaner speed fix (his report: "Cleaner too slow")
- Root cause: three separate full-storage walks (duplicates, empty,
  biggest folders) running at once, hashing every same-size file
  including tiny ones, 64KB head+tail reads, two stat calls per file.
- Fix: ONE combined walk (cleanerScan) producing all three results;
  duplicates only for files >= 50KB; 16KB head+tail hash; one stat per
  file; candidates hashed biggest-waste first with a 30s time box
  (partial flag shown); live progress (files scanned, duplicate groups);
  results cached 6h so reopening the cleaner is instant (refresh rescans).
- Benchmark: 3,000 files scanned+hashed in 471ms in tests. 11/11 tests pass.
- Version 1.1.1+3.

## 2026-12-11 — v1.2.0 cleaner upgrade from GitHub research (his order)
- Sources studied: Findex (aiyu-ayaan/Findex — staged hashing, keep-one
  guard, junk/obsolete APK/cache/empty trees, app leftovers, social media
  cleaners), SocketSweep (VishnuSrivatsava/SocketSweep — "Safe to clear"
  with why-safe explanations: WhatsApp sent, Telegram, thumbnails, trash,
  old installers), Quarry (3-stage duplicates: size, 8KB partial, full
  SHA-256), fclones (pkolaczk/fclones — staged size/head/tail/full).
- Implemented our own versions (no code copied):
  * Duplicates now 3-stage verified: size -> head/tail partial hash ->
    byte-for-byte compare. Partial-hash twins with different middles are
    rejected (tested). Keep-one guard: UI refuses selecting every copy.
  * Safe-to-clear section with why-safe text per category: thumbnail
    cache, app cache folders (Android/media), WhatsApp Sent media,
    Telegram cache, leftover folders of uninstalled apps (native
    installedPackages + QUERY_ALL_PACKAGES), old APKs (>30d or in
    Downloads), temp/partial downloads, empty files. All go to Trash.
  * Largest files top 20 in cleaner. Summary counts junk + duplicates.
- Tests 13/13. Version 1.2.0+4.

## 2026-12-12 — v1.3.0 Wi-Fi transfer (his pick)
- PIN-protected HTTP server in Dart (dart:io, no packages), port 8765+
  fallback, random 4-digit PIN per session, local-network only.
- Browser UI served by the phone: browse folders, download, drag-and-drop
  / picker upload with progress, new folder, delete-to-trash.
- Path traversal guard (everything must stay under internal storage),
  upload name collisions auto-renamed, activity log on phone screen.
- Home card entry; INTERNET + Wi-Fi state permissions added.
- E2E test: HTML, 401 without/with wrong PIN, list, download, upload x2
  (unique naming), mkdir, traversal blocked. 14/14 tests pass.
- Keep-screen-open limitation noted in UI (no foreground service yet).
- Version 1.3.0+5.

## 2026-12-12 — v1.4.0 media bundle (his "Next")
- Video thumbnails: native MediaMetadataRetriever frame grab (320px JPEG),
  memory + disk cache in appDir/thumbs, play badge overlay in list/grid.
- Built-in video player: native VideoView platform view + MediaController
  (play/pause/seek), autoplay on open, share / open-external actions.
- Built-in PDF viewer: native PdfRenderer page rendering (1200px PNG),
  swipe pages, pinch zoom, page counter + prev/next, page cache.
- Routing: videos and PDFs open inside the app from browser and search.
- No third-party packages. Version 1.4.0+6. Tests 14/14.

## 2026-12-12 — v1.5.0 media fix (his verdict: video too small, many things wrong)
Research: official video_player (ExoPlayer/Media3) + own Chewie-style controls
is the standard stack; Android docs recommend Media3 PlayerView over VideoView;
PdfRenderer best practice = oversample render, preload adjacent pages.
- Replaced native VideoView platform view (fixed 16/9 box = tiny video) with
  video_player 2.14.1: real aspect ratio fills width, fullscreen landscape
  immersive, tap show/hide controls, center play/pause, +/-10s buttons,
  double-tap left/right seek, seek slider with times, speed 0.5-2x,
  fit/fill toggle, buffering spinner, error screen with open-external.
- Video thumbnails: duration badge (native videoInfo), bigger thumbs
  (list 56, grid 84).
- PDF: render width = screen*dpr*1.5 (1200-2400), preload prev/next page,
  double-tap zoom 2.5x at tap point.
- Image viewer: swipe between photos in same folder/results, counter.
- Version 1.5.0+7.

## 2026-12-12 — v1.6.0 document viewers (his "what about word excel in others")
- lib/documents.dart: hand-written ZIP+XML parsers, no packages.
  DOCX (headings, bold/italic runs, tables), XLSX (shared strings, inline
  strings, booleans, formula cached values, multi-sheet, 500-row cap),
  PPTX (slide cards in order), ODT/ODP text, ODS sheets, EPUB chapters,
  CSV/TSV table (quoted fields), RTF basic.
- Viewer UI: paper-white page, selectable text, A-/A+ font size, sheet tabs
  with A/B/C + row-number grid, slide cards, share/open-external.
- Legacy binary .doc/.xls/.ppt: not parseable this way, falls back to
  open-with-another-app (honest limitation).
- Tests: 5 new fixture tests (real docx/xlsx/pptx/odt/csv) all pass.
- Version 1.6.0+8.

## 2026-12-12 — v1.6.1 speed fix (his "Document reading or search is slow")
Root causes: search walked all storage on EVERY query; Excel grid built up
to 500x50 SelectableText widgets at once.
- Search index: one background scan, cached in memory + search_index.json,
  warmed on home open, refreshed if >30 min or manual refresh button.
  Queries filter memory instantly (120ms debounce), relevance-ranked.
  Test: 50k-entry filter well under 500ms.
- Sheets: virtualized ListView rows, sampled column widths, plain Text
  cells. Word: SelectionArea + Text.rich instead of per-block
  SelectableText. Parsed-document cache (path+size+mtime).
- Parser micro-opts: iterative deepText, static attr regexes, direct
  shared-string read. Bench: 3000-para docx ~120ms, 500x20 xlsx ~200ms
  parse on VM; rendering was the real cost.
- Version 1.6.1+9.

## 2026-12-12 — v1.7.0 dual pane (his "Next")
- DualPaneScreen: two embedded BrowserScreens side by side (>=700dp,
  tablet landscape) or stacked on phone. Left starts at storage root,
  right at Download. Swap panes button. Hint bar explains copy-across.
- FileClipboard is now a ChangeNotifier; both panes rebuild when copy/cut
  is set, so Paste here appears in the other pane immediately.
- Embedded browser: up-arrow instead of back, back gesture exits dual
  pane, navigating up works to root without popping the screen.
- Home card "Dual pane". Version 1.7.0+10.

## 2026-12-12 — v1.8.0 archives+password (his "Next")
- Added archive package 4.7.1 (pure Dart). Extract: ZIP (AES + traditional
  password), TAR, TAR.GZ/TGZ, GZ, BZ2, XZ (magic-byte detection,
  traversal guard, verify checksums).
- Create: optional AES-256 password ZIP from Compress dialog.
- Extract prompts for password when needed, retries on wrong password.
- RAR/7z: honest dialog + open-with-another-app (needs native engine).
- Tests: AES round-trip, no/wrong password refused, tar.gz/bz2/xz pass.
- Version 1.8.0+11.

## 2026-12-12 — v1.9.0 app manager (his pick)
- Native listApps: label, package, version, APK size, system/enabled,
  install/update times; with usage access also app+data+cache sizes via
  StorageStatsManager. Icons lazy-loaded per row + cached.
- UI: search, My apps/System/All filter, sort size/name/updated, total.
- App sheet: open, back up APK to Download/AtlasBackups, app settings
  (clear cache there), uninstall (system confirm, user apps only).
- Usage-access banner with Allow button; refresh on resume.
- Permissions: PACKAGE_USAGE_STATS, REQUEST_DELETE_PACKAGES.
- Version 1.9.0+12.

## 2026-12-12 — v2.0.0 similar photos (his "Next", last list item)
- Native dHash batch fingerprint (9x8 grayscale, 64-bit) in chunks of 150
  with progress; images from search index, >20KB, trash excluded.
- Banded hamming clustering (threshold 7 bits), best copy first
  (pixels then size), groups sorted by waste. 10k photos ~1.3s in test.
- UI in Cleaner: groups with thumbnails, Keep badge, others pre-selected,
  keep-one guard, long-press to view, delete to Trash.
- Version 2.0.0+13.

## 2026-12-12 — v2.0.1 similar-photos speed (his "slow, research best")
Research (Foto Dup Finder + photo-cleanup): persistent hash index so
repeat scans only touch changed files; CPU-parallel pipeline; per-file
deadline so one bad file cannot stall; smaller decode.
Root cause found: hashImages ran on the MAIN thread (method channel),
decoding sequentially and freezing UI/progress; no cache, full rescan
every time.
- Native: background thread + fixed pool (cores/2, 2-6), 10s per-file
  timeout, sample target 32px, RGB_565.
- Dart: photo_hashes.json cache keyed path+size+mtime; only new/changed
  hashed (chunks of 300); progress shows cached vs new; stale entries
  pruned. Repeat scan should be near-instant.
- Version 2.0.1+14.

## 2026-12-12 — v2.0.2 streaming similar-photo results (his request)
"Show results whenever available until full scan finishes, one by one."
- Cached photos cluster and display immediately; after each hash chunk
  (throttled 1.5s) re-cluster in isolate and update groups live.
- Scanning banner with progress + "N groups so far"; delete button
  disabled until scan completes; user deselections preserved across
  live updates.
- Version 2.0.2+15.

## 2026-12-12 — v2.1.0 Wi-Fi transfer navigation + images (his photo proof
it works; asked improve navigation, see images, research GitHub)
Research: FileBrowser Quantum — thumbnails (image/video), real-time
search, rich preview, view toggle, breadcrumbs/sidebar navigation.
- Server: /thumb (native image thumb w/ EXIF rotation, video frame,
  cached), /preview inline with Range support (video seek), /api/search
  via search index (bounded-walk fallback).
- Web UI rewrite: sidebar places, clickable breadcrumbs, back/forward/
  up/refresh, live search, sort name/date/size/type + direction,
  grid/list toggle (persisted), lazy thumbnails in list+grid, lightbox
  preview image/video/audio/PDF/text with prev/next + keyboard.
- Version 2.1.0+16.

## 2026-12-12 — v2.1.1 battery guard (his yes; OnePlus drain flag 4:07 AM)
- Similar photos: hashing cancels on dispose/background; progress saved
  in hash cache; paused banner with Resume.
- Cleaner: scan isolate killed on background.
- Wi-Fi transfer: auto-stops after 10 min with no requests, visible
  notice; activity tracked per request.
- Hash thread pool capped at 3 (was up to 6).
- Version 2.1.1+17.

## 2026-12-12 — v2.1.2 bigger logo (his pick: keep current, make bigger)
- Same navy/amber-folder/teal-mountains design redrawn near edge-to-edge
  (folder ~90% width), all densities + adaptive icon (foreground +
  navy background). 8 generated alternatives rejected by him.
- Version 2.1.2+18.

## 2026-12-12 — v2.1.3 multi-folder zellige logo (his pick A)
- Logo 6 variant A (stacked folders, zellige peaks) as launcher icon,
  all densities; adaptive icon removed so it shows full-size.
- Version 2.1.3+19.

## 2026-12-12 — GitHub + website
- Public repo https://github.com/Benyahya7/atlas-files (source, README,
  release v2.1.3 with APK). Committed gradle files cleaned of VM proxy/
  local dist paths; local copies restored after (working tree dirty by
  design — do not commit those two files as-is).
- Website in docs/, GitHub Pages live:
  https://benyahya7.github.io/atlas-files/ — hero with live phone UI,
  features, cleaner, Wi-Fi, privacy, download buttons to release APK.
  Repo homepage set to the site.

## 2026-12-12 — v2.2.0 final
- Search index invalidated on delete (moveToTrash) and paste, so results
  no longer go stale after file operations.
- Search results: archives now extract in-app (password prompt included);
  RAR/7z get the honest dialog instead of a dead end.
- Cleaner shows a visible "paused to save battery" note in its summary.
- Website + GitHub release updated to 2.2.0.
- Version 2.2.0+20.

## 2026-12-12 — Play Store pack prepared (his order)
- Release keystore android/atlas-release.keystore (alias atlas, CN=
  Soufiane Ait benyahya, SHA256 2E:1F:E0:81:...:F5:53), passwords ONLY in
  android/key.properties (gitignored, never commit keystore/properties).
  Backup zip given to him — losing it = no Play updates ever.
- Signing wired in build.gradle.kts (release if key.properties exists).
- Signed AAB built: your_files/AtlasFiles-2.2.0.aab (55 MB, all ABIs).
  NOTE: Play-signed builds differ from debug-signed GitHub APKs; users
  switching sources must uninstall/reinstall once.
- docs/privacy.html, docs/STORE_LISTING.md (listing + declaration
  answers), docs/play/ feature graphic 1024x500, 5 screenshots
  1080x1920, icon-512.
- His steps remain: $25 Play Console account + ID verification,
  12 testers x 14 days closed test, paste forms from STORE_LISTING.md.
- Play Console 2026-12-12: app created under Zeraphonic Labs (personal,
  raiss95@gmail.com), App ID 4975802529128914896. All declarations done
  (privacy, ads no, rating Everyone, 18+, data safety none, Tools).
  Listing saved with graphics. AAB 20 (2.2.0) on Closed testing Alpha,
  178 countries, draft — NOT sent for review. Sensitive-permission
  forms (all-files, query-packages, install) saved with demo video
  benyahya7.github.io/atlas-files/demo.mp4 (30s screenshot slideshow).
  Remaining: 12 tester emails -> opt-in 14 days -> send for review ->
  rollout; trader-status declaration due Feb 2027.
