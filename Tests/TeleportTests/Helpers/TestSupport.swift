#if canImport(UIKit)
import UIKit

/// A real on-screen-ish window so that `PortalHostView` registration (which is gated on
/// being mounted in a window) fires during tests. Adding a view as a subview synchronously
/// triggers `didMoveToWindow`, and `removeFromSuperview()` triggers the unregister path.
@MainActor
func makeTestWindow() -> UIWindow {
  let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
  window.isHidden = false
  return window
}
#endif
