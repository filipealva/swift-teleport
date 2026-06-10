#if canImport(UIKit)
import UIKit

/// A UIKit teleporting container.
///
/// Put your content in ``contentView``. When a ``PortalHostView`` named ``hostName`` is
/// available, ``contentView`` is physically re-parented into it — the *same* live view
/// instance, so all native state (scroll offset, video playback, text input, animations) is
/// preserved. With no host, content renders locally as a fallback and migrates in the moment a
/// matching host registers.
///
/// ``contentView`` is "box-none": touches on its empty areas pass through to whatever is behind
/// the host, while the content you add stays interactive.
///
/// - Note: When teleported, this view's local slot collapses to zero size (no space is
///   reserved), matching react-native-teleport. Wrap it in a fixed-size container if you need
///   to avoid reflow.
@MainActor
public final class PortalView: UIView, PortalObserving {
  /// The container that holds your content and is moved between this view and the host.
  /// It passes touches through where you haven't placed content.
  public let contentView: UIView = PassthroughView()

  /// Optional identifier, matched by ``PortalRegistry/removePortal(named:from:)``.
  public var name: String?

  /// The name of the destination host. Use ``setHostName(_:animated:transition:)`` to change it.
  public private(set) var hostName: String?

  let portalInstanceID = PortalInstanceID()
  var portalName: String? { name }
  var portalHostName: String? { hostName }

  private var pinConstraints: [NSLayoutConstraint] = []
  private var isRemoved = false

  /// Bumped on every move so an in-flight animated move that was superseded (by a newer move or
  /// by this portal going away) can tell it is stale and must not settle into its old target.
  private var moveGeneration = 0

  /// Creates a portal, optionally pre-named and pre-targeted.
  public init(name: String? = nil, hostName: String? = nil) {
    super.init(frame: .zero)
    self.name = name
    self.hostName = hostName
    contentView.translatesAutoresizingMaskIntoConstraints = false
    addSubview(contentView)
    pin(contentView, to: self)
    PortalRegistry.shared.registerPortal(self)
    resolveTarget(animated: false, transition: .default)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  deinit {
    // Don't strand the content inside a host's view hierarchy when the portal goes away.
    MainActor.assumeIsolated {
      contentView.removeFromSuperview()
      PortalRegistry.shared.unregisterPortal(self)
    }
  }

  // MARK: - Teleporting

  /// Teleports the content to the host named `hostName`, or back to the local slot when `nil`.
  ///
  /// - Parameters:
  ///   - hostName: The destination host name, or `nil` to render locally.
  ///   - animated: When `true`, a snapshot animates from the old position to the new one.
  ///   - transition: The animation configuration used when `animated` is `true`.
  public func setHostName(_ hostName: String?, animated: Bool = false, transition: PortalTransition = .default) {
    guard hostName != self.hostName else { return }
    self.hostName = hostName
    resolveTarget(animated: animated, transition: transition)
  }

  private func resolveTarget(animated: Bool, transition: PortalTransition) {
    guard !isRemoved else { return }
    let host = hostName.flatMap { PortalRegistry.shared.host(named: $0) }
    let target: UIView = host ?? self
    guard contentView.superview !== target else { return }
    move(to: target, animated: animated, transition: transition)
  }

  private func move(to target: UIView, animated: Bool, transition: PortalTransition) {
    moveGeneration += 1
    let generation = moveGeneration

    // Capture the source geometry (in window space) *before* the re-parent, for an animated
    // reflow. Use the *drawn* (presentation) frame: when this move interrupts an in-flight
    // animated move, the model frame has already been committed to the interrupted flight's
    // destination, and starting there would make the content jump before flying back.
    let startWindow = contentView.window
    let startFrame: CGRect
    if animated, let startWindow {
      startFrame = Self.visualFrame(of: contentView, in: startWindow)
    } else {
      startFrame = .zero
    }

    NSLayoutConstraint.deactivate(pinConstraints)
    contentView.removeFromSuperview()
    target.addSubview(contentView)
    pin(contentView, to: target)
    target.layoutIfNeeded()  // Content is now at its final position/size in the destination.
    // The re-parent can strand a superseded flight's animations on the subtree as frozen
    // zombies; clear them so they can't pollute a later flight's start-frame measurement.
    // (An animated move below re-adds fresh ones and strips again on settle.)
    PortalReparentAnimator.stripLayoutAnimations(contentView.layer)

    // Only animate when there is a single coordinate space and non-degenerate frames to move
    // between; otherwise the live view is already correctly placed (mirrors the previous behavior
    // of degrading safely across windows / zero-size frames).
    guard animated,
          let startWindow, contentView.window === startWindow,
          startFrame.width > 0, startFrame.height > 0,
          contentView.bounds.width > 0, contentView.bounds.height > 0 else {
      return
    }
    let endFrame = contentView.convert(contentView.bounds, to: startWindow)
    guard endFrame.width > 0, endFrame.height > 0 else { return }

    PortalReparentAnimator.animateReflow(
      contentView,
      fromWindowFrame: startFrame,
      toWindowFrame: endFrame,
      in: startWindow,
      settleInto: target,
      pinToTarget: { [weak self] in
        guard let self else { return }
        self.pin(self.contentView, to: target)
      },
      stillCurrent: { [weak self] in self?.moveGeneration == generation },
      transition: transition
    )
  }

  /// The frame `view` is currently drawn at, in `window` coordinates. Mid-animation the model
  /// frame already holds the animation's end value; the presentation layer holds what the user
  /// actually sees. Only consult the presentation layer while an animation is actually attached —
  /// an idle layer's presentation copy can hold stale values from a long-finished animation.
  private static func visualFrame(of view: UIView, in window: UIWindow) -> CGRect {
    guard view.layer.animationKeys()?.isEmpty == false,
          let presentation = view.layer.presentation() else {
      return view.convert(view.bounds, to: window)
    }
    let windowLayer = window.layer.presentation() ?? window.layer
    return presentation.convert(presentation.bounds, to: windowLayer)
  }

  private func pin(_ view: UIView, to container: UIView) {
    view.translatesAutoresizingMaskIntoConstraints = false
    let constraints = [
      view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      view.topAnchor.constraint(equalTo: container.topAnchor),
      view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
    ]
    NSLayoutConstraint.activate(constraints)
    pinConstraints = constraints
  }

  // MARK: - PortalObserving

  func hostAvailabilityDidChange(for hostName: String) {
    guard hostName == self.hostName else { return }
    // If the host disappeared (e.g. its screen was popped) the content falls back to the local
    // slot, which may be off-screen. Resign any first responder it holds so the keyboard isn't
    // stranded — the responder lives in re-parented content, not in the popped view controller, so
    // navigation won't dismiss it for us.
    let hostVanished = PortalRegistry.shared.host(named: hostName) == nil
    resolveTarget(animated: false, transition: .default)
    if hostVanished {
      contentView.endEditing(true)
    }
  }

  func hostWillDisappear(coordinator: UIViewControllerTransitionCoordinator?) {
    // The host's screen is starting to leave. Re-parented UIKit content rides out with it (so the
    // system dismisses the keyboard for us), but resign here too so the timing is consistent.
    contentView.endEditing(true)
  }

  func setPortalRemoved(_ removed: Bool) {
    isRemoved = removed
    contentView.isHidden = removed
  }
}
#endif
