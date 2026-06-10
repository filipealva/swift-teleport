# Native edge cases

API parity is the easy part; the details below are what make a portal feel native instead of pasted on. This page documents Teleport's **actual behavior** on each, and the recommended pattern where the platform leaves you a choice.

First, the two mechanisms — they behave differently, on purpose:

- **SwiftUI `Portal`** hosts your content **once** in a box-none overlay attached to the current *presentation* (the app root, or a modal), and only **re-positions** it with Auto Layout to track the host or the local slot. The content never moves in the view tree, which is what preserves its state.
- **UIKit `PortalView`** physically **re-parents** a live `UIView` between the local slot and the host. A `UIView` keeps all of its state across a superview change.

---

## Z-order over sheets, modals, and alerts

A `PortalHost` only stacks content within **its own presentation**. The overlay that carries teleported content is anchored to the presentation the portal lives in, so:

- Content teleported to the default `root` host draws **above your app's content**, but **below** anything presented on top of it — a `.sheet`, `.fullScreenCover`, or a UIKit modal all create a *new* presentation that sits above the root overlay.
- To draw **above a sheet/modal**, put a `PortalHost` **inside** that sheet's content and target it. Teleport gives that modal its own overlay, so portal content layers above the modal's UI. (See the Modal demo and the README "Portals above a modal" recipe.)
- **System UI you don't own** — `UIAlertController` alerts/action sheets, the keyboard, the status bar, share sheets — render in separate system windows at a higher window level. **No portal can draw above those**, by design; this matches react-native-teleport, where a main-window host can't cover a modal either.

Mechanism difference: the **UIKit `PortalView`** re-parents a real `UIView`, so it can move content across windows (e.g. a host inside a modal window) just like react-native-teleport. The **SwiftUI `Portal`** requires the host to be in the **same presentation** as the portal (its constraint-based positioning needs a common ancestor); a host in a different presentation is ignored and the content stays in its local slot rather than crashing.

**Duplicate host names** active at once are undefined — the most recently registered host wins. Use unique names.

---

## Keyboard & safe area

**Safe area.** The overlay spans the full presentation (edge to edge, including under the status bar and home indicator). Content is then positioned by `alignment`:

- With `alignment: .center` (default) the content is sized to itself and centered over the host — it won't touch the unsafe edges unless it's large.
- With `alignment: .top` / `.bottom`, content anchors to the host's edge. If that edge coincides with a screen edge, the content sits **under** the status bar / home indicator by design (so you *can* go edge-to-edge). UIKit propagates the real safe-area insets to content that overlaps those regions, so SwiftUI safe-area APIs inside your content still work — add `.padding(.top)` / `.safeAreaPadding(...)` (or read `safeAreaInsets`) if you want it inset.
- With `alignment: nil` the content fills the host; size the host to control the result.

**Keyboard.** The overlay is intentionally **not** keyboard-avoidant — a floating banner or toast should stay put when the keyboard appears, and that's the common case. Consequences:

- A teleported view that contains a `TextField` will **not** automatically scroll above the keyboard, because it lives in the overlay's hosting context, separate from any `ScrollView`'s keyboard avoidance. If you teleport editable content, drive its layout yourself (observe keyboard frame, or anchor it above the keyboard with `alignment: .top`), or keep editable UI in its normal place and teleport a non-editable representation.
- The UIKit `PortalView` is the same: re-parenting a view does not opt it into a scroll view's keyboard avoidance.

If you need a teleported editor that tracks the keyboard, hoisting that state into an `@Observable`/`ObservableObject` and rendering the editor in its natural location is usually cleaner than teleporting it.

**Keyboard dismissal on teardown.** Because teleported content lives in the overlay rather than in the view controller it visually belongs to, popping that controller wouldn't normally dismiss a keyboard the content owns (the first responder isn't inside the popped controller). Teleport handles this for you, **at the start of the transition** so the keyboard slides away together with the screen: when a portal's **host begins to leave** (its screen is popped/dismissed) — or when a locally-rendered portal's own screen leaves — the content resigns its first responder so the keyboard isn't stranded. Content that is merely *covered* by a pushed screen while staying visible (e.g. a `root`-host banner above the whole navigation stack) keeps its focus.

---

## Animation timing

**SwiftUI.** A teleport (changing `hostName`) is immediate by default. Wrap the change in `withAnimation` and the content **animates between the slot and the host** (≈0.35 s ease-in-out):

```swift
Button("Expand") { withAnimation { expanded.toggle() } }
Portal(hostName: expanded ? "overlay" : nil) { Card() }   // slides/grows between positions
```

Notes:
- This animates the *re-position* of the same live content — it is not `matchedGeometryEffect`. `matchedGeometryEffect` can't bridge a teleport because the content lives in a separate hosting context; use the `withAnimation` reposition instead.
- Teleported content **follows navigation transitions.** Because the content lives in a presentation-wide overlay rather than inside the screen being pushed, it would otherwise jump straight to its final position while the rest of the screen slides. Instead, whenever the content is positioned over a target (its host *or* its local slot) on a screen that is **animating in or out** — a navigation push/pop — it tracks that target's live position, so it slides in and out *together with* the screen. (Off a transition there is nothing to follow, so the move is instant.)
- The animation is a UIKit `UIView.animate` approximation of the SwiftUI curve, not a 1:1 match of every SwiftUI `Animation`.

**UIKit.** `PortalView.setHostName(_:animated:transition:)` performs an App-Store-safe **shared-element reflow**: it re-parents the live view into the destination and animates it from its source frame to the destination by driving Auto Layout — the *real* view moves, so its subviews stay pinned by their own constraints (a caption re-flows instead of stretching) and layer properties like `cornerRadius` hold their true value throughout rather than snapping at the end.

```swift
card.setHostName("fullscreen", animated: true,
                 transition: PortalTransition(duration: 0.4, options: [.curveEaseInOut]))
```

It degrades safely: if the source/destination is zero-size or in a different window (no single coordinate space), it skips the cosmetic animation and the live view simply lands in place.

---

## VoiceOver & accessibility

The teleported content is a **real view** in the hierarchy, so it stays fully accessible — VoiceOver can reach and read it. The thing to know is **reading order**:

- Because content is hosted in the presentation's overlay (the top-most child of the presentation), VoiceOver encounters it according to the **overlay's** position in the tree, **not** the portal's logical slot. A teleported banner is reachable, but it may not be the first element VoiceOver lands on.
- For content that appears in response to an action (a toast, a sheet-like overlay), tell VoiceOver about it:
  ```swift
  // when the content appears
  UIAccessibility.post(notification: .layoutChanged, argument: theView)   // or .screenChanged to move focus
  // for a transient message
  UIAccessibility.post(notification: .announcement, argument: "Saved")
  ```
- For overlay content that should trap focus (a modal-style panel), set `accessibilityViewIsModal = true` on its container so VoiceOver ignores what's behind it.
- Touch passthrough and VoiceOver agree: empty areas of the overlay are box-none, so both touches and the accessibility cursor fall through to the content beneath, while your teleported content stays interactive.

Teleport doesn't post these notifications for you (it can't know which moves are significant) — wire them where the move is meaningful to the user.

---

## Other notes

- **A host must be mounted in a window to register.** A `PortalHost` (or `PortalHostView`) becomes available once it's in a window; until then a portal targeting it renders in its local slot and migrates in when the host appears.
- **Multiple portals into one host** have no guaranteed relative z-order; it can change as portals re-sync. Prefer a single portal per host when exact stacking matters.
- **Host sizing.** A zero-size host still shows aligned content (it's anchored to the host, sized to itself). For `alignment: nil` (fill), give the host a real size.
