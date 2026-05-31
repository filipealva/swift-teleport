#if canImport(UIKit)
import UIKit

/// Configuration for an animated teleport (shared-element style transition).
public struct PortalTransition: Sendable {
  /// Duration of the move animation, in seconds.
  public var duration: TimeInterval
  /// Animation curve / options applied to the move.
  public var options: UIView.AnimationOptions

  public init(duration: TimeInterval = 0.35, options: UIView.AnimationOptions = [.curveEaseInOut]) {
    self.duration = duration
    self.options = options
  }

  /// A gentle ease-in-out used by default.
  public static let `default` = PortalTransition()
}

/// Animates a re-parent by flying a snapshot from the source frame to the destination
/// frame while the real (already moved) view is briefly hidden.
///
/// This is the App-Store-safe "shared element" choreography: it never duplicates the live
/// instance — it animates a throwaway snapshot, then reveals the moved view in place.
enum PortalReparentAnimator {
  @MainActor
  static func animate(
    _ view: UIView,
    transition: PortalTransition,
    perform reparent: () -> Void
  ) {
    // Without a window there's nothing to animate against — just move.
    guard let startWindow = view.window,
          let snapshot = view.snapshotView(afterScreenUpdates: false) else {
      reparent()
      return
    }

    let startFrame = view.convert(view.bounds, to: startWindow)

    reparent()
    view.superview?.layoutIfNeeded()

    // Re-read the window after the move — the destination may live in a different one.
    guard let endWindow = view.window else { return }
    let endFrame = view.convert(view.bounds, to: endWindow)

    // Skip the cosmetic fly when it can't be expressed sensibly (cross-window or a
    // degenerate/zero-size frame); the real view is already correctly placed.
    guard startWindow === endWindow,
          startFrame.width > 0, startFrame.height > 0,
          endFrame.width > 0, endFrame.height > 0 else { return }

    snapshot.frame = startFrame
    endWindow.addSubview(snapshot)
    view.isHidden = true

    UIView.animate(withDuration: transition.duration, delay: 0, options: transition.options) {
      snapshot.frame = endFrame
    } completion: { _ in
      view.isHidden = false
      snapshot.removeFromSuperview()
    }
  }
}
#endif
