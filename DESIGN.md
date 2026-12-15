---
name: TagLens — Contact Sheet
platform: ios
colors:
  rebate: "#0E0E0D"        # every photo field, both appearances
  rebate-lift: "#2A2926"   # sprocket holes
  edge: "#C9A227"          # edge-print amber, only on rebate
  grease: { light: "#C7361B", dark: "#F0603F" }   # tint, tags, text actions
  grease-fill: "#C7361B"   # filled controls with white text
  grease-mark: "#F0603F"   # marks drawn over photos (selection loop, # mark)
  paper: { light: "#F7F6F2", dark: "#161615" }    # chrome ground
  paper-raised: { light: "#FFFFFF", dark: "#201F1D" }
  paper-rule: { light: "#E2DFD6", dark: "#2E2D2A" }
typography:
  display: "SF Pro bold on system text styles — album titles, empty-state titles (no novelty faces: the user rejected a hand-drawn marker face as cartoony)"
  ui: "SF Pro system text styles"
  edge-print: "SF Mono semibold caption2/footnote, uppercase, tabular — counts, frame numbers, kept state"
---

# TagLens design system: Contact Sheet

TagLens is a darkroom contact sheet. Albums are film rolls, and every ordered collection is a sheet whose frame numbers are the custom order.

## Rules
- **Rebate owns photos.** Grids, strips, the viewer and pickers sit on `rebate` with 3 pt black gutters, in light and dark mode alike. Chrome (lists, bars, sheets) sits on `paper`.
- **Edge print is measurement.** Counts, frame numbers, "ALL KEPT" and "KEPT n/m" appear in amber mono on the rebate. On paper, use secondary-label mono instead, because amber fails contrast there.
- **One tint.** Grease red drives every interactive element. Filled buttons use `grease-fill` with white text (5.4:1).
- **No hand-drawn or novelty elements.** Type is SF Pro throughout; character comes from the rebate, edge print and strips.
- **Selection** is a 2.5 pt tint frame inside the photo plus a filled check (`SelectionMark`). While selecting, unselected items show a quiet open ring.
- **Direct manipulation.** Arrange (reorder), filters and Add sit in plain sight. The ⋯ menus hold only rare actions (sort, rename, delete, backup).
- **Native structure.** Navigation stacks, sheets, alerts, context menus, swipe actions and the pill tab bar (a brand commitment) stay native.

## Components
`Sprockets`, `FilmStrip`, `RollRow`, `NewRollRow`, `EdgeText`, `SelectionMark`, `BarAction`, and `PhotosAlbumRow`. They live in `Sources/Views/Theme.swift` and `FilmStrip.swift`.

## Verification
CI workflow `screenshots.yml` builds for the simulator and launches with `-TagLensDemo YES -TagLensTab n`, using synthetic TagLens-only photos (drawn gradients). It captures Albums, Library and Tags in light and dark mode.
