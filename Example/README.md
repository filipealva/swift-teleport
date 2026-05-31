# Teleport Example

A SwiftUI + UIKit showcase of every [Teleport](../) feature.

## Demonstrated features

- [x] **Portal** — render content into a named host, with local fallback (`BasicPortalDemo`)
- [x] **Teleport (preserve state)** — a live card whose running timer and typed text survive the move (`TeleportStateDemo`)
- [x] **Preloading** — a `WKWebView` created at launch, parked offscreen, teleported in already running (`PreloadingDemo` + `RootView`)
- [x] **Modals** — a `PortalHost` inside a `fullScreenCover` (`ModalHostDemo`)
- [x] **usePortal** — `isHostAvailable` + one-shot `removePortal` (`RemovePortalDemo`)
- [x] **Shared-element transition** — the animated UIKit `PortalView` flying between a feed and a full-screen host (`SharedTransitionViewController`)

## How to run

The Xcode project is generated from [`project.yml`](project.yml) with [XcodeGen](https://github.com/yonyz/XcodeGen) (the source of truth — the `.xcodeproj` is git-ignored).

```sh
brew install xcodegen      # if needed
cd Example
xcodegen generate
open TeleportExample.xcodeproj
```

Then build & run the `TeleportExample` scheme on an iOS 17+ simulator.

## App flow

```
RootView (.portalProvider → installs the "root" host)
├── NavigationStack ▸ List of demos
│   ├── SwiftUI: Portal · Teleport · Preloading · Modals · usePortal
│   └── UIKit:   Shared-element transition
└── Offscreen Portal(hostName: "preloaded") { PreloadWebView }   ← warmed up at launch
```

## File overview

| File | What it shows |
| --- | --- |
| `Support/AppDelegate.swift` / `SceneDelegate.swift` | Programmatic entry; installs `.portalProvider()` |
| `Support/RootView.swift` | Demo menu + the offscreen preload mount |
| `Support/Components.swift` | Shared `Badge` / `SlotOutline` / `DemoHeader` |
| `Support/PreloadWebView.swift` | `WKWebView` with a JS clock proving it loaded early |
| `SwiftUIViews/LiveCardView.swift` | Stateful card (timer + text field) used by the teleport demo |
| `SwiftUIViews/*Demo.swift` | One screen per feature |
| `ViewControllers/SharedTransitionViewController.swift` | UIKit `PortalView` + animated teleport |
