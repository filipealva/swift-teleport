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
    let work = { [self] in
      NSLayoutConstraint.deactivate(pinConstraints)
      contentView.removeFromSuperview()
      target.addSubview(contentView)
      pin(contentView, to: target)
      target.layoutIfNeeded()
    }
    if animated {
      PortalReparentAnimator.animate(contentView, transition: transition, perform: work)
    } else {
      work()
    }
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
    resolveTarget(animated: false, transition: .default)
  }

  func setPortalRemoved(_ removed: Bool) {
    isRemoved = removed
    contentView.isHidden = removed
  }
}
#endif
