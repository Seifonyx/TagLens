---
version: 1
slug: "sources-views-albumsview-swift"
primary_target: "Sources/Views/AlbumsView.swift"
related_targets: ["Sources/Views/MediaGridView.swift","Sources/Views/LibraryView.swift","Sources/Views/TagsView.swift","Sources/Views/PhotoViewer.swift"]
---

# TagLens app shell (Albums home, album, library, tags, viewer)

Mode: Operate. Platform: iOS (SwiftUI, iOS 16+). Code-led (no image generation this session).

Audience/job: one person sorting a big library, keeping private copies, and reorganizing photos into purposeful albums in a deliberate order. Albums is the home they live in. Complaints to fix: stock-template look, flat plain grid, clunky menu-buried interactions, no brand.

Must stay: native navigation stacks, sheets, context menus, swipe-back; the pill tab bar (brand commitment); all existing functions.

## Direction contract

THESIS: TagLens is a darkroom contact sheet you sort with a grease pencil. Albums are numbered film rolls, every ordered collection is a contact sheet whose frame numbers are the custom order, and choosing is circling. It refuses the Photos-app clone: white ground, rounded cover tiles, blue tint, checkmark bubbles.

OWN-WORLD: Rebate black #0E0E0D owns every photo field in both appearances, with sprocket-hole strips and 2 pt black gutters. Edge-print amber #C9A227 carries frame numbers, counts and kept marks in SF Mono tabular digits (it is measurement). Grease-pencil red #E5482B is the single tint: selection loops, tags, primary actions. Paper #F7F6F2 (light) / #161615 (dark) for chrome. Album titles are handwritten in Permanent Marker; UI stays SF Pro.

STORY: The user opens Albums, reads each roll's name, size and kept state at a glance, scrolls its strip, opens it, then adds, arranges by dragging, and circles frames to act on them in bulk, without opening a ⋯ menu for anything common.

FIRST VIEWPORT: Albums large title; settings leading, + trailing; an "Arrange" control. A vertical stack of rolls: marker title left, amber mono "214 FR · KEPT" right, below it a full-width black film strip with sprocket holes, amber frame numbers and 5+ frames scrolling sideways. A dashed "new roll" strip first when empty. "Kept in TagLens" roll, then smaller "In Photos" strips. Pill tab bar at the bottom.

FORM: Contact Sheet (my pick, position 1 of 7). seed:24495c6e25490d6a. Signature move: selection drawn as a hand-wobbled grease-pencil loop that strokes itself around the frame (trim animation, reduce-motion = instant).

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
