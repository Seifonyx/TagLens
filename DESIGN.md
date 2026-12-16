---
name: TagLens — Dark Sheet, native chrome
platform: ios
colors:
  rebate: "#0E0E0D"        # every photo field, both appearances
  edge: "#C9A227"          # kept-copy marks on photos only
  grease: { light: "#C7361B", dark: "#F0603F" }   # tint, tags, text actions
  grease-fill: "#C7361B"   # filled controls with white text
  grease-mark: "#F0603F"   # selection frame over photos
  paper: { light: "#F7F6F2", dark: "#161615" }    # list/chrome ground
  paper-raised: { light: "#FFFFFF", dark: "#201F1D" }
  paper-rule: { light: "#E2DFD6", dark: "#2E2D2A" }
typography:
  ui: "SF Pro system text styles only. Titles .title3 semibold, details .subheadline secondary, counts .footnote."
---

# TagLens design system

Photos sit on black; everything around them is native iOS. Built with the iOS 26 SDK, so bars, tab bar and
toolbars are the system's glass versions.

## Rules
- **Black owns photos.** Grids, album strips, the viewer and pickers sit on `rebate` with 2 pt gutters, in light and dark mode alike. Lists and sheets sit on `paper`.
- **Centered titles.** Every screen uses an inline (centered) navigation title.
- **Same top bar everywhere.** Each tab's main screen has Settings (gear) at the top left. Every photo grid has one ⋯ menu at the top right: Select first, then that screen's options (sort, grid size, sections) as submenus.
- **Tab bar = Claude's.** Flat, icon-only, in the screen's own color with a soft fade above. Selected tab: filled icon in a 66×43 grey pill. Press and slide: the pill grows, a light label bubble follows the finger, tabs switch live. It takes real space (safe-area inset), and hides during selection.
- **No film gimmicks in text.** No uppercase mono "edge print", fake frame numbers or sprocket rows. Counts read as plain sentences ("14 items · All kept", "107 Photos, 33 Videos").
- **One tint.** Grease red drives interactive elements. Filled buttons use `grease-fill` with white text (5.4:1).
- **One set of actions.** Holding a photo and the selection bar's ⋯ menu show the same actions (`MediaGridView.actions(for:)`). Selecting hides the tab bar and shows a bottom toolbar.
- **Direct manipulation.** Drag a photo to rearrange it (albums and tags); drag an album to reorder albums. Add photos with the grey + tile after the last photo of an album or section.
- **Selection** is a 2.5 pt tint frame inside the photo plus a filled check (`SelectionMark`).

## Components
`FilmStrip`, `RollRow`, `NewRollRow`, `SelectionMark`, `PhotosAlbumRow`, `MediaGridView` (sections, + tile, drag), `UpdateSheet`.

## Verification
CI workflow `screenshots.yml` builds for the simulator and launches with `-TagLensDemo YES -TagLensTab n` (plus `-TagLensOpenAlbum YES` for an album with sections), using synthetic TagLens-only photos. It captures Albums, an album, Library and Tags in light and dark mode.
