# Contributing to Teleport

Thanks for your interest in improving Teleport! Bug reports, feature requests, docs, and pull requests are all welcome.

## Ways to contribute

- **Report a bug** — open an issue with a minimal repro (ideally a small SwiftUI/UIKit snippet) and the iOS version. Native edge cases (z-order over sheets, keyboard/safe-area, animation, VoiceOver) are especially valuable — see [`Docs/native-edge-cases.md`](Docs/native-edge-cases.md).
- **Suggest a feature** — open an issue describing the use case before sending a large PR.
- **Send a PR** — see the workflow below.

## Requirements

- macOS with **Xcode 16 or later** (Swift 6 toolchain)
- For the example app: [XcodeGen](https://github.com/yonyz/XcodeGen) — `brew install xcodegen`

## Project structure

```
Sources/Teleport/         The library (one public type per file)
Tests/TeleportTests/      Swift Testing suite (+ Helpers/ for fixtures)
Example/                  XcodeGen-generated demo app (project.yml is the source of truth)
Docs/                     Native edge-case notes
```

## Building & testing

Teleport is an **iOS-only** package that depends on UIKit, so it must be built and tested **on an iOS simulator** — `swift build` / `swift test` on macOS compile to an empty module (the sources are guarded by `#if canImport(UIKit)`) and won't exercise anything.

Run the test suite:

```sh
xcodebuild test \
  -scheme Teleport \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

(Use any installed iPhone simulator; `xcodebuild -scheme Teleport -showdestinations` lists them.)

Run the example app:

```sh
cd Example
xcodegen generate
open TeleportExample.xcodeproj   # build & run the TeleportExample scheme
```

CI runs both of the above on every push and PR (see [`.github/workflows/ci.yml`](.github/workflows/ci.yml)).

## How it works (before changing the core)

Skim the **How it works** section of the [README](README.md) and [`Docs/native-edge-cases.md`](Docs/native-edge-cases.md) first. The two paths behave differently on purpose:

- **SwiftUI `Portal`** hosts its content once in a per-presentation, box-none overlay and only *re-positions* it with Auto Layout (it never moves the content in the view tree — that's what preserves SwiftUI state).
- **UIKit `PortalView`** physically re-parents a live `UIView` between the slot and the host (a `UIView` keeps its state across a superview change).

Changes to re-parenting, the registry, or hit-testing should keep both paths consistent and not regress state preservation or touch passthrough.

## Coding conventions

- Swift 6, `@MainActor` for everything that touches views.
- 2-space indentation; `final` for concrete types; explicit access control.
- `// MARK: -` section dividers; concise `///` doc comments on public API.
- No force-unwraps or force-tries in library code.
- Match the style of the surrounding file.

## Tests

- **Behavior changes need tests.** When fixing a bug, add a test that fails before your fix (the suite already does this for touch passthrough and state preservation).
- Prefer tests that exercise real runtime behavior on the simulator (e.g. `hitTest` for passthrough, a content re-build counter for state preservation) over checks that only confirm a symbol exists.
- Keep the suite green — CI must pass before a PR is merged.

## Submitting a pull request

1. Fork and create a branch from `main`.
2. Make your change with tests and (if it affects behavior) a docs update.
3. Run the test suite and the example build locally.
4. Open a PR with a clear description and link any related issue. Keep commits focused; write descriptive messages.
5. Make sure CI is green.

## License

By contributing, you agree that your contributions are licensed under the project's [MIT License](LICENSE).
