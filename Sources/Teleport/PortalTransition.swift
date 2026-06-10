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

/// Animates a re-parent as a real "shared element" move: the *live* view flies from its source
/// frame to its destination frame **in the window**, by driving Auto Layout, then settles into the
/// real destination.
///
/// Animating the real view — rather than a stretched snapshot — keeps the move faithful: subviews
/// stay pinned by their own constraints (labels don't stretch, they re-flow), layer properties like
/// `cornerRadius` hold their true value throughout instead of snapping at the end, and live content
/// (a playing video, a web view) keeps rendering as it travels. Running the flight in the window
/// keeps the moving view above everything else — so collapsing back into a feed it passes *over* the
/// sibling cards instead of behind them. It is App-Store-safe — just `UIView.animate` over the
/// view's own constraints.
enum PortalReparentAnimator {
  /// Flies `view` from `startFrame` to `endFrame` (both in `window` coordinates) inside `window`,
  /// then re-parents it into `target` and re-pins it via `pinToTarget`.
  ///
  /// `stillCurrent` is consulted when the flight ends: if a newer move (or the portal's teardown)
  /// has superseded this one mid-flight, the completion must not settle the view into a stale
  /// `target` — whoever superseded it has already placed the view.
  @MainActor
  static func animateReflow(
    _ view: UIView,
    fromWindowFrame startFrame: CGRect,
    toWindowFrame endFrame: CGRect,
    in window: UIWindow,
    settleInto target: UIView,
    pinToTarget: @escaping () -> Void,
    stillCurrent: @escaping @MainActor () -> Bool,
    transition: PortalTransition
  ) {
    // Lift the view into the window, on top of everything, at its source geometry.
    view.removeFromSuperview()
    view.translatesAutoresizingMaskIntoConstraints = false
    window.addSubview(view)
    let leading = view.leadingAnchor.constraint(equalTo: window.leadingAnchor, constant: startFrame.minX)
    let top = view.topAnchor.constraint(equalTo: window.topAnchor, constant: startFrame.minY)
    let width = view.widthAnchor.constraint(equalToConstant: startFrame.width)
    let height = view.heightAnchor.constraint(equalToConstant: startFrame.height)
    NSLayoutConstraint.activate([leading, top, width, height])
    window.layoutIfNeeded()  // Snap the live view (and its subtree) to the source geometry.

    // Animate the constraints to the destination geometry — the subtree re-flows the whole way.
    leading.constant = endFrame.minX
    top.constant = endFrame.minY
    width.constant = endFrame.width
    height.constant = endFrame.height
    UIView.animate(withDuration: transition.duration, delay: 0, options: transition.options) {
      window.layoutIfNeeded()
    } completion: { _ in
      NSLayoutConstraint.deactivate([leading, top, width, height])
      guard stillCurrent() else { return }
      // Settle into the real destination, re-pinning so it tracks that container from now on.
      view.removeFromSuperview()
      target.addSubview(view)
      pinToTarget()
      target.layoutIfNeeded()
      stripLayoutAnimations(view.layer)
    }
  }

  /// Re-parenting detaches the layer tree mid-commit, which can strand the flight's
  /// position/bounds animations on the layers — frozen "zombie" animations that pollute
  /// `animationKeys()` and presentation values long after the flight ended. Strip exactly those
  /// key paths from the moved subtree; animations the content runs on other key paths (e.g. a
  /// spinner's transform) are left alone.
  @MainActor
  static func stripLayoutAnimations(_ layer: CALayer) {
    for key in ["position", "bounds", "bounds.size", "bounds.origin"] {
      layer.removeAnimation(forKey: key)
    }
    layer.sublayers?.forEach(stripLayoutAnimations)
  }
}
#endif
