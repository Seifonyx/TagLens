# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users

One person organizing their own iPhone photo library. They sideload TagLens through LiveContainer
(installed via AltStore), so it lives outside the App Store. Their jobs, in their words:

- sorting a big library (tagging, filing, cleaning up thousands of photos),
- private keeping (photos that must survive even after deletion from the Photos app),
- reorganizing photos and sections for certain purposes (curated albums in a deliberate order).

The screen they spend the most time in is **Albums** — TagLens albums they build and arrange.

## Product Purpose

TagLens turns a flat camera roll into an organized collection: #hashtags on any photo, TagLens
albums that keep their own copies, and hand-arranged order inside albums and tag views. Success is
the user trusting TagLens as the place their library is actually organized, and kept.

## Positioning

Unlike the Photos app, TagLens: tags with free-form #hashtags and AND-search across them; keeps
its own copies of album photos so they outlive deletion from Photos; lets the user drag photos into
a custom order per album and per tag. Unlike cloud organizers, nothing leaves the device.

## Operating Context

- Runs inside LiveContainer; data lives in TagLens's container (Documents: tags JSON, albums JSON,
  Kept/ folder). Removing the app from LiveContainer deletes it.
- Updates ship as GitHub releases (`build-N`); the app checks on launch. LiveContainer cannot
  install while a guest app is running inside it, so updates must hand off after TagLens exits.
- Built in CI (GitHub Actions, macOS) — no local Mac; visual checks come from Simulator captures in CI.

## Capabilities and Constraints

- Library grid (Photos + TagLens-only items), filters, sort, #tag search with suggestions.
- Batch select: tag, add to album, keep, favorite, delete.
- Full-screen viewer: zoom, video, share original, favorite, tag, keep, delete.
- Tags: list with counts, rename/merge, delete, untagged queue, per-tag sort and custom order.
- Albums: TagLens albums (auto-kept copies, custom order, sort), Kept in TagLens, Photos albums.
- Settings: version, update check/install, kept storage, tag backup export/import.
- iOS 16 minimum, SwiftUI, iPhone and iPad.

## Brand Commitments

- Name: TagLens. App icon: white # inside an orange rounded frame on near-black.
- The user asked for a tab bar like the Claude iOS app's: icon-only, thin icons, a soft rounded pill
  behind the selected tab, flush at the bottom. Binding.

## Evidence on Hand

No screenshots, testimonials or marketing assets exist. Do not invent any.

## Product Principles

1. Albums are the home: building and arranging collections is the core loop.
2. Never lose a photo the user chose to keep; make "kept" status legible everywhere.
3. Bulk first: every action that works on one photo should work on a selection.
4. Direct manipulation over menus: arranging is dragging, not digging through ⋯.
5. Private by construction: nothing leaves the device.
