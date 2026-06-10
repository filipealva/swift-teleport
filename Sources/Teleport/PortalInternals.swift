#if canImport(UIKit)
import Foundation
import UIKit

// MARK: - Instance identity

/// A stable, unique identity for a single portal or host instance.
///
/// Used to (a) guard host de-registration so a torn-down host cannot evict a newer host that
/// already claimed the same name, and (b) track per-instance removal state.
struct PortalInstanceID: Hashable, Sendable {
  private let raw = UUID()
}

// MARK: - Weak storage

/// A weak reference to a host, so the registry never keeps a dead host alive.
struct WeakHost {
  weak var value: PortalHostView?
}

/// A weak reference to a portal observer, so the registry never keeps a dead portal alive.
struct WeakPortal {
  weak var value: (any PortalObserving)?
}

// MARK: - Passthrough container

/// A "box-none" container: transparent to touches on empty areas, while its subviews stay
/// interactive. Teleported content lives inside one of these so floating content never
/// blocks the views beneath it.
final class PassthroughView: UIView {
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let hit = super.hitTest(point, with: event)
    return hit === self ? nil : hit
  }
}

// MARK: - Navigation transition following

/// Keeps teleported overlay content visually attached to a host while that host's view controller
/// is mid-transition (a navigation push/pop).
///
/// The SwiftUI `Portal` content lives in a per-presentation overlay anchored above the whole
/// presentation, so it does *not* sit inside the screen being pushed — its Auto Layout constraints
/// resolve to the host's *final* position the instant the host registers, making the content snap
/// into place while the rest of the screen is still sliding in. This follower bridges that gap: for
/// the duration of the transition it drives a translation transform on the content each frame so it
/// tracks the host's live (presentation-layer) position, then clears the transform when the
/// transition finishes and the constraint-based tracking is exact again.
///
/// It is purely cosmetic and self-healing: with no active transition it does nothing, and if either
/// view goes away it simply stops.
@MainActor
final class PortalTransitionFollower {
  /// What ends a follow.
  ///
  /// - `arrival`: the tracked view's screen is coming on screen; the transition coordinator's
  ///   lifetime is reliable there, so stop when it goes away.
  /// - `departure`: the tracked view's screen is leaving. SwiftUI's navigation can detach the
  ///   coordinator (and fire its completion) the moment the pop begins, so the only trustworthy
  ///   end signal is the tracked view leaving the window — with a hard time cap as a backstop.
  enum Mode { case arrival, departure }

  private weak var content: UIView?
  private weak var tracked: UIView?
  private var anchorRect = CGRect.null
  private var mode = Mode.arrival
  private var remeasureAnchor: (() -> CGRect?)?
  private var startTime: CFTimeInterval = 0
  private var displayLink: CADisplayLink?
  private var pendingReveal = false
  private var revealAlpha: CGFloat = 1

  /// Whether a follow is currently driving the content's transform.
  var isFollowing: Bool { displayLink != nil }

  /// Invoked every time an active follow ends (the transition finished or was superseded), after
  /// the transform has been reset. Lets the owner re-resolve constraint placement against the
  /// target's settled geometry.
  var onStop: (() -> Void)?

  /// Drives `content` to follow `tracked`'s on-screen motion (its slot or host) for the length of
  /// `coordinator`'s transition. Safe to call repeatedly — a new follow cancels any in-flight one.
  ///
  /// `anchorRect` is the rect (in window coordinates) the content's placement constraints were
  /// built from — i.e. where the content sits untransformed. Each frame the follower re-measures
  /// where the tracked view actually is and applies the difference as a translation. Measuring the
  /// *absolute* rect (presentation values when available, model otherwise) makes this agnostic to
  /// how the transition is driven: UIKit slides screens on presentation layers, SwiftUI's
  /// `NavigationStack` moves model geometry per frame — a presentation-vs-model delta reads zero
  /// for the latter and the content would appear glued until the transition ends.
  ///
  /// When `revealOnMove` is true the content is kept invisible until the first frame where the
  /// transition is actually displaced. This is for content *arriving* with a pushed screen: the
  /// transition's geometry isn't committed yet on the frame the follow starts, so the content
  /// would otherwise flash for one frame at its final position before jumping to the screen's
  /// incoming edge. Content that is *leaving* (already on screen) passes false — it must stay
  /// visible and simply slide out.
  func follow(
    content: UIView,
    tracking tracked: UIView,
    during coordinator: UIViewControllerTransitionCoordinator,
    anchorRect: CGRect,
    mode: Mode = .arrival,
    remeasureAnchor: (() -> CGRect?)? = nil,
    revealOnMove: Bool = false
  ) {
    stop()
    self.content = content
    self.tracked = tracked
    self.anchorRect = anchorRect
    self.mode = mode
    self.remeasureAnchor = remeasureAnchor
    self.startTime = CACurrentMediaTime()

    if revealOnMove {
      revealAlpha = content.alpha
      content.alpha = 0
      pendingReveal = true
    }

    let link = CADisplayLink(target: self, selector: #selector(step))
    link.add(to: .main, forMode: .common)
    displayLink = link
    step()  // Place it correctly on this frame, before the first display-link callback.

    // The coordinator's completion ends an arrival exactly. For a departure it is unreliable —
    // SwiftUI can fire it the moment the pop begins — so departures end on the tracked view
    // leaving the window (see `step`), with a time cap as a backstop.
    if mode == .arrival {
      _ = coordinator.animate(alongsideTransition: nil) { [weak self] _ in
        self?.stop()
      }
    }
  }

  /// Cancels following and restores the content to its untransformed (constraint-driven) position.
  func stop() {
    let wasFollowing = displayLink != nil
    displayLink?.invalidate()
    displayLink = nil
    if pendingReveal {
      content?.alpha = revealAlpha
      pendingReveal = false
    }
    content?.transform = .identity
    content = nil
    tracked = nil
    anchorRect = .null
    remeasureAnchor = nil
    if wasFollowing {
      onStop?()
    }
  }

  @objc private func step() {
    guard let content, let tracked, let window = tracked.window, !anchorRect.isNull else {
      stop()  // For a departure, the tracked view leaving the window IS the end of the transition.
      return
    }
    switch mode {
    case .arrival:
      // Self-heal: the tracked view's controller loses its transition coordinator the instant the
      // transition finishes, after which the constraints place it exactly. Stop here even if the
      // coordinator's completion block was never delivered (Apple does not guarantee it), so the
      // display link can never outlive the transition.
      if tracked.nearestViewController?.transitionCoordinator == nil {
        stop()
        return
      }
    case .departure:
      // Coordinator lifetime is unreliable here (see `follow`); cap the follow so the display
      // link can never run unbounded if the tracked view somehow never leaves the window.
      if CACurrentMediaTime() - startTime > 3 {
        stop()
        return
      }
    }
    let visual = Self.visualRect(of: tracked, in: window)
    // The anchor can be measured from pre-settle geometry (a pushed screen lays out late). When
    // the target's real size turns out different, scaling the content to compensate would distort
    // it (a squashed web page); instead the owner re-builds the placement at the true size — the
    // content re-lays-out — and the follow continues from the fresh anchor.
    if let remeasureAnchor,
       abs(visual.width - anchorRect.width) > 0.5 || abs(visual.height - anchorRect.height) > 0.5,
       let fresh = remeasureAnchor() {
      anchorRect = fresh
    }
    let offset = CGPoint(x: visual.midX - anchorRect.midX, y: visual.midY - anchorRect.midY)
    content.transform = CGAffineTransform(translationX: offset.x, y: offset.y)
    // Reveal once the transition is actually moving the content, so it appears mid-slide rather
    // than flashing at its final position first.
    if pendingReveal, abs(offset.x) + abs(offset.y) > 0.5 {
      content.alpha = revealAlpha
      pendingReveal = false
    }
  }

  /// Where `tracked` is currently *drawn*, in window coordinates. Prefers presentation-layer
  /// values (UIKit transitions animate those, often on an ancestor container) and falls back to
  /// model geometry, which is what SwiftUI's `NavigationStack` actually moves during its
  /// transitions. Either way the result is the live on-screen rect.
  private static func visualRect(of view: UIView, in window: UIWindow) -> CGRect {
    guard let presentation = view.layer.presentation(),
          let windowPresentation = window.layer.presentation() else {
      return view.convert(view.bounds, to: window)
    }
    return presentation.convert(presentation.bounds, to: windowPresentation)
  }
}

// MARK: - Portal observing

/// Adopted by anything that can be teleported (the UIKit `PortalView` and the SwiftUI bridge
/// coordinator). The registry uses it to notify portals when their host appears or disappears,
/// and to honour `removePortal`.
@MainActor
protocol PortalObserving: AnyObject {
  /// Stable identity for removal tracking.
  var portalInstanceID: PortalInstanceID { get }
  /// The portal's own name, matched by `removePortal(named:)`.
  var portalName: String? { get }
  /// The name of the host this portal currently targets.
  var portalHostName: String? { get }
  /// Called when a host with the given name registers or unregisters.
  func hostAvailabilityDidChange(for hostName: String)
  /// Called at the *start* of the targeted host's screen leaving (a pop/dismiss/cover), with that
  /// transition's coordinator if it is animated. Lets the portal dismiss a keyboard and slide its
  /// content out *with* the screen, instead of waiting for the host to unregister at the very end.
  func hostWillDisappear(coordinator: UIViewControllerTransitionCoordinator?)
  /// Hides or restores this portal's content (one-shot hide).
  func setPortalRemoved(_ removed: Bool)
}
#endif
