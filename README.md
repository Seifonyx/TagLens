# TagLens

A photo organizer for iPhone and iPad that lets you tag your photo library with **#hashtags**, then
browse and search by them. Built in SwiftUI with no dependencies and no special entitlements, so it
runs inside **LiveContainer** (installed through AltStore).

## Features

- **Library**: a fast grid of your whole Photos library. Pinch to change the grid size; filter by
  photos, videos, favorites, screenshots, tagged or untagged; sort newest or oldest first.
- **#Tag search**: type `#beach #2024` to find photos that carry *all* of those tags. Prefix matching
  and tag suggestions are built in.
- **Batch tagging**: tap **Select**, pick many photos, then tap **Tag**. Add or remove tags on all of
  them at once.
- **Viewer**: swipe between photos, pinch or double-tap to zoom, play videos, and tag, favorite,
  share (the original file) or delete.
- **Info**: file name, size, dimensions, camera, lens, exposure settings, and a map with the address
  where the photo was taken.
- **Tags tab**: every tag with its count and a cover photo. Rename (or merge) and delete tags, and
  work through an **Untagged** queue.
- **Albums tab**: your albums and the system media types (Favorites, Selfies, Screenshots and more).
- **TagLens albums**: create your own albums (Albums tab → +). TagLens keeps its **own copy** of every
  photo you add, so it stays in TagLens even if you delete it from the Photos app.
- **Keep in TagLens**: keep a copy of any photo, even one that isn't in an album (long-press a photo,
  or use the album button in the viewer). Photos that are only in TagLens show up in the Library and
  under **Albums → Kept in TagLens**.
- **Custom order**: drag photos into your own order inside TagLens albums and in each #tag view
  (⋯ / sort menu → **Edit Order**). You can also sort newest first or oldest first.
- **Backup**: export your tags as JSON and import them later (Tags tab → ⋯ menu).
- **Updates**: TagLens checks GitHub for a new version when it opens and offers **Install**. LiveContainer
  then downloads the new version and replaces the old one. You don't need to move IPA files around.

Tags are stored on the device in `Documents/TagLens-tags.json`. They are never uploaded anywhere.

## Get the IPA (no Mac needed)

The app is built in the cloud with GitHub Actions, on a free macOS runner.

1. Create a new **GitHub repository** and upload the contents of this folder to it (including the
   hidden `.github` folder).
2. Open the repository's **Actions** tab. The **Build unsigned IPA** workflow runs on every push to
   `main`. You can also start it by hand with **Run workflow**.
3. When the run finishes (about 3–5 minutes), download the **TagLens-ipa** artifact from the run page.
   It's a zip file that contains `TagLens.ipa`.
4. Every push to `main` also publishes a GitHub Release named `build-<N>`. The release has
   `TagLens.ipa` and `apps.json`, a source file for LiveContainer and AltStore. The installed app
   watches these releases for updates.

Latest IPA: `https://github.com/Seifonyx/TagLens/releases/latest/download/TagLens.ipa`
LiveContainer source: `https://github.com/Seifonyx/TagLens/releases/latest/download/apps.json`

## Install with LiveContainer

1. Get `TagLens.ipa` onto your iPhone: AirDrop it, save it to iCloud Drive or Files, or download it
   from the Release link in Safari.
2. Open **LiveContainer** (installed through AltStore) and tap **+** in the Apps tab.
3. Choose `TagLens.ipa`. LiveContainer signs it with its own certificate, so you don't need a Mac or
   an extra App ID.
4. Tap **TagLens** to launch it, then allow photo access when asked.

Notes:
- Inside LiveContainer, the photo access prompt and the **Settings** link belong to LiveContainer
  itself. If photo access was denied, turn it on under **Settings → LiveContainer → Photos**.
- Choose **Full Access** if you want to tag your whole library. With **Limited Access**, use
  **Library → filter menu → Choose More Photos…** to add more photos.
- Kept copies, albums and tags are stored in TagLens's data folder inside LiveContainer. They're
  deleted if you remove TagLens from LiveContainer or delete LiveContainer itself.
- Tags are tied to this device's photo library IDs. A backup restores tags on the same device
  (for example, after you reinstall the app). It won't carry them over to a different phone.
- You can also install TagLens directly with AltStore or SideStore (it uses an App ID slot), or with
  TrollStore.

## Building locally (Mac)

```sh
brew install xcodegen
xcodegen generate
open TagLens.xcodeproj
```

Requires Xcode 15 or later. The minimum supported version is iOS 16.

## Project layout

```
project.yml                 XcodeGen spec (generates TagLens.xcodeproj)
Sources/App/                App entry point, tab view and permission screen
Sources/Model/              PhotoLibrary (PhotoKit) and TagStore (tag storage)
Sources/Views/              Grid, viewer, info sheet, tag editor, Tags and Albums tabs
Resources/Assets.xcassets   App icon and accent color
.github/workflows/          Cloud build that produces the unsigned IPA
```
