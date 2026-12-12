# Atlas Files — Google Play submission pack

Prepared 2026-12-12. Copy-paste into Play Console.

## Basics
- **App name:** Atlas Files
- **Package:** com.atlasfiles.atlas_files
- **Category:** Tools
- **Tags:** file manager, file explorer, storage cleaner
- **Privacy policy URL:** https://benyahya7.github.io/atlas-files/privacy.html
- **Website:** https://benyahya7.github.io/atlas-files/
- **Contact email:** (use the Play Console account email)

## Short description (80 chars max)
Offline file manager: cleaner, Wi-Fi transfer, viewers. No ads, no account.
(76 chars)

## Full description
Atlas Files is a complete file manager for Android that works fully
offline — no ads, no account, no cloud. Its core purpose is browsing,
organizing and managing the files and folders on your device, and every
feature below serves that purpose.

BROWSE & ORGANIZE
• Folders with breadcrumbs, list or grid view, sorting, hidden files
• Multi-select, copy/cut/paste, rename and batch rename
• Favorites, recent folders, and categories (images, videos, audio,
  documents, APKs, archives, recent, large files) with counts and sizes
• Instant indexed search across your storage

TRASH, NOT REGRET
• Deletes go to Trash first, with Undo and restore
• Automatic permanent removal after 30 days

CLEANER — FREE REAL SPACE, SAFELY
• Duplicate finder, byte-verified, that refuses to delete every copy
• Similar-photo groups: burst shots clustered, best copy kept
• "Safe to clear" junk (caches, leftovers, old installers), each item
  explained in plain English before you delete anything
• Biggest folders and largest files, so you see where space goes

VIEWERS BUILT IN
• Word, Excel, PowerPoint, OpenDocument, EPUB, CSV and PDF documents
• Fullscreen video with speed control, swipeable photos, text editor

ARCHIVES
• Create ZIP with optional AES-256 password protection
• Extract ZIP, TAR, GZ, BZ2 and XZ in the app

WI-FI TRANSFER — NO CABLE, NO CLOUD
• Browse, preview, search, upload and download from your laptop browser
  over your own Wi-Fi, protected by a PIN shown on your phone

APP MANAGER & DUAL PANE
• Installed apps sorted by true size, APK backup, uninstall
• Two folders side by side on tablets

PRIVATE BY DESIGN
• No ads, no accounts, no analytics, no trackers
• Works fully offline; your files never leave your phone
• Open source: github.com/Benyahya7/atlas-files

## Permissions Declaration Form answers

### All files access (MANAGE_EXTERNAL_STORAGE)
Use case: **File management**.
"Atlas Files is a file manager. Its core purpose is browsing, organizing,
searching, cleaning and managing files and folders across the device's
shared storage, outside the app's own folder. This requires broad file
access: category views, duplicate and similar-photo detection, storage
cleaning, archive extraction and document viewing all operate on files
anywhere on the device. The Storage Access Framework and MediaStore
cannot support these core features, which need direct paths, sizes and
timestamps for arbitrary file types. The store description prominently
documents this core purpose."

### Query all packages (QUERY_ALL_PACKAGES)
"Atlas Files includes an app manager that lists installed apps sorted by
size, backs up their APKs and offers uninstall, and a cleaner that detects
leftover folders belonging to uninstalled apps. Both core features
require visibility of the installed package list. No package information
is collected or transmitted; it is processed only on the device."

### Usage stats (PACKAGE_USAGE_STATS)
"Used, only after the user grants usage access in system settings, to
show true app/data/cache sizes in the app manager. Processed on-device
only, never transmitted."

### Request install packages (REQUEST_INSTALL_PACKAGES)
"Used only when the user selects an APK file in the file manager and
chooses to install it, through Android's standard installer confirmation."

### Request delete packages (REQUEST_DELETE_PACKAGES)
"Used only when the user chooses Uninstall for an app in the app manager,
through Android's standard confirmation dialog."

## Data safety form
- Does your app collect or share any user data? **No**
- (Everything else follows: no data types, no sharing, no collection.)

## Content rating questionnaire
- Category: Utility / productivity
- Violence, sex, language, gambling, drugs: **No** to all
- User-generated content / sharing: files can be shared by the user via
  Android's share sheet and local Wi-Fi transfer; no public posting,
  no user-to-user communication inside the app.
- Expected rating: Everyone

## Target audience
- Age group: 18+ (utility tool; avoids Families policy obligations)
- Appeals to children: No

## Ads declaration
- Contains ads: **No**

## Government / financial / health declarations
- All **No** / not applicable. No account creation, so no account-deletion
  flow is required.

## Release notes (first release)
First release of Atlas Files: offline file manager with cleaner, similar
photos, Wi-Fi transfer, document viewers, archives and app manager.
No ads, no account.

## Assets in this folder
- `play/feature-graphic.png` — 1024×500
- `play/screenshot-1..5.png` — 1080×1920 phone screenshots
- App icon: `../icon-1024.png` (512×512 version: `play/icon-512.png`)
