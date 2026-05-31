#if canImport(UIKit)
import SwiftUI

/// Teleports its `content` into the ``PortalHost`` named `hostName`, preserving the live view
/// instance — and its SwiftUI state — across moves. When the host is not available the content
/// renders locally as a fallback and migrates in when the host appears.
///
/// ```swift
/// Portal(hostName: "overlay") {
///   VideoPlayerView()   // keeps playing as it teleports between hosts
/// }
/// ```
///
/// The content is hosted once in a per-window overlay and only *re-positioned* (via constraints)
/// to track the host or the local slot — it never moves in the view hierarchy, so `@State`,
/// scroll position, focus and in-flight animations survive the move.
///
/// By default the content is sized to itself and positioned with `alignment`, so empty areas of
/// the host pass touches through to whatever is beneath them. Pass `alignment: nil` to make the
/// content fill the host instead (useful for full-bleed content like video or maps).
///
/// - Note: The host must live in the same window as the portal. For content that should appear
///   above a modal, place a ``PortalHost`` inside that modal.
public struct Portal<Content: View>: View {
  private let name: String?
  private let hostName: String?
  private let alignment: Alignment?
  private let content: Content

  /// Creates a portal.
  ///
  /// - Parameters:
  ///   - name: Optional identifier, matched by ``PortalController/removePortal(_:)``.
  ///   - hostName: The destination host name. `nil` renders locally.
  ///   - alignment: How the content sits inside its container. A non-nil value (default
  ///     `.center`) sizes the content to itself and positions it, letting empty areas pass
  ///     touches through. `nil` fills the container.
  ///   - content: The content to teleport.
  public init(
    _ name: String? = nil,
    hostName: String? = nil,
    alignment: Alignment? = .center,
    @ViewBuilder content: () -> Content
  ) {
    self.name = name
    self.hostName = hostName
    self.alignment = alignment
    self.content = content()
  }

  public var body: some View {
    // Reading availability here registers a dependency on the registry, so the bridge
    // re-syncs (re-positions) whenever the target host mounts or unmounts.
    let _ = hostName.map { PortalRegistry.shared.isHostAvailable($0) }
    PortalBridge(name: name, hostName: hostName, alignment: alignment, content: content)
  }
}

// MARK: - Overlay

/// A stable, box-none container (one per window) that holds teleported content. Content stays
/// here for its whole lifetime; only its position changes.
final class PortalOverlayController: UIViewController {
  override func loadView() {
    let view = PassthroughView()
    view.backgroundColor = .clear
    self.view = view
  }
}

// MARK: - Bridge

/// The representable that marks the portal's local slot and drives positioning via its coordinator.
private struct PortalBridge<Content: View>: UIViewControllerRepresentable {
  let name: String?
  let hostName: String?
  let alignment: Alignment?
  let content: Content

  func makeCoordinator() -> PortalBridgeCoordinator<Content> {
    PortalBridgeCoordinator(name: name, hostName: hostName, alignment: alignment)
  }

  func makeUIViewController(context: Context) -> PortalSlotController {
    let slot = PortalSlotController()
    slot.onLayout = { [weak coordinator = context.coordinator] in coordinator?.sync() }
    context.coordinator.attach(slot: slot, content: content)
    return slot
  }

  func updateUIViewController(_ slot: PortalSlotController, context: Context) {
    context.coordinator.update(
      name: name,
      hostName: hostName,
      alignment: alignment,
      content: content,
      animated: context.transaction.animation != nil
    )
  }

  static func dismantleUIViewController(
    _ slot: PortalSlotController,
    coordinator: PortalBridgeCoordinator<Content>
  ) {
    coordinator.teardown()
  }
}

/// Marks where the portal lives locally. When content is teleported elsewhere this stays
/// zero-size; either way it reports layout changes so the content can track its position.
private final class PortalSlotController: UIViewController {
  var onLayout: (() -> Void)?

  override func loadView() {
    let view = PassthroughView()
    view.backgroundColor = .clear
    self.view = view
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    onLayout?()
  }

  override func didMove(toParent parent: UIViewController?) {
    super.didMove(toParent: parent)
    onLayout?()
  }
}

/// Owns the single persistent `UIHostingController`, hosts it once in the window's content
/// overlay, and re-targets its constraints to track the resolved host (or the local slot). The
/// content never moves in the view hierarchy, so its state is preserved.
@MainActor
private final class PortalBridgeCoordinator<Content: View>: NSObject, PortalObserving {
  let portalInstanceID = PortalInstanceID()
  private(set) var portalName: String?
  private(set) var portalHostName: String?
  private var alignment: Alignment?

  private weak var slot: PortalSlotController?
  private weak var overlay: PortalOverlayController?
  private weak var currentTarget: UIView?
  private var hosting: UIHostingController<Content>?
  private var placementConstraints: [NSLayoutConstraint] = []
  private var isRemoved = false

  init(name: String?, hostName: String?, alignment: Alignment?) {
    self.portalName = name
    self.portalHostName = hostName
    self.alignment = alignment
    super.init()
    PortalRegistry.shared.registerPortal(self)
  }

  deinit {
    MainActor.assumeIsolated { teardown() }
  }

  func attach(slot: PortalSlotController, content: Content) {
    self.slot = slot
    if let hosting {
      hosting.rootView = content
      sync()
      return
    }
    let hosting = UIHostingController(rootView: content)
    hosting.view.backgroundColor = .clear
    hosting.sizingOptions = [.intrinsicContentSize]
    self.hosting = hosting
    sync()
  }

  func update(name: String?, hostName: String?, alignment: Alignment?, content: Content, animated: Bool) {
    let alignmentChanged = alignment != self.alignment
    portalName = name
    portalHostName = hostName
    self.alignment = alignment
    hosting?.rootView = content
    sync(animated: animated, force: alignmentChanged)
  }

  /// Hosts the content in the presentation overlay (once) and points its constraints at the right
  /// target. When the target changes and `animated` is true, the move is animated; layout-driven
  /// tracking (e.g. while scrolling) is handled automatically by the live constraints.
  func sync(animated: Bool = false, force: Bool = false) {
    guard !isRemoved, let hosting, let slot, slot.view.window != nil else { return }
    guard let overlay = PortalRegistry.shared.overlayController(forSlotView: slot.view) else {
      return  // Not in a window yet — retry on the next layout/update.
    }
    self.overlay = overlay

    if hosting.parent !== overlay {
      if hosting.parent != nil {
        hosting.willMove(toParent: nil)
        hosting.view.removeFromSuperview()
        hosting.removeFromParent()
      }
      overlay.addChild(hosting)
      hosting.view.translatesAutoresizingMaskIntoConstraints = false
      overlay.view.addSubview(hosting.view)
      hosting.didMove(toParent: overlay)
      currentTarget = nil
    }

    // Track the host only if it shares the same presentation (so the cross-view constraint has a
    // common ancestor); otherwise fall back to the local slot.
    let slotContainer = slot.view.nearestViewController?.portalTopmostContainer
    let hostView = portalHostName.flatMap { PortalRegistry.shared.host(named: $0) }
    let hostContainer = hostView?.nearestViewController?.portalTopmostContainer
    let target: UIView = (hostView != nil && hostContainer === slotContainer) ? hostView! : slot.view

    // Nothing to do if we're already anchored to this target (live constraints track movement).
    guard force || target !== currentTarget else { return }
    let isReposition = currentTarget != nil
    currentTarget = target

    NSLayoutConstraint.deactivate(placementConstraints)
    placementConstraints = Self.placement(hosting.view, in: target, alignment: alignment)
    NSLayoutConstraint.activate(placementConstraints)
    overlay.view.bringSubviewToFront(hosting.view)

    if animated, isReposition {
      UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
        overlay.view.layoutIfNeeded()
      }
    }
  }

  func teardown() {
    PortalRegistry.shared.unregisterPortal(self)
    guard let hosting else { return }
    hosting.willMove(toParent: nil)
    NSLayoutConstraint.deactivate(placementConstraints)
    hosting.view.removeFromSuperview()
    hosting.removeFromParent()
    self.hosting = nil
  }

  // MARK: - Placement

  /// Builds constraints positioning `view` (in the overlay) over `target` (the host or slot).
  /// `nil` alignment fills the target; a concrete alignment anchors the self-sized content to
  /// the target by that alignment (the content keeps its own size, so a zero-size host still
  /// shows the content).
  private static func placement(_ view: UIView, in target: UIView, alignment: Alignment?) -> [NSLayoutConstraint] {
    guard let alignment else {
      return [
        view.leadingAnchor.constraint(equalTo: target.leadingAnchor),
        view.trailingAnchor.constraint(equalTo: target.trailingAnchor),
        view.topAnchor.constraint(equalTo: target.topAnchor),
        view.bottomAnchor.constraint(equalTo: target.bottomAnchor),
      ]
    }

    var constraints: [NSLayoutConstraint] = []

    switch alignment.horizontal {
    case .leading:
      constraints.append(view.leadingAnchor.constraint(equalTo: target.leadingAnchor))
    case .trailing:
      constraints.append(view.trailingAnchor.constraint(equalTo: target.trailingAnchor))
    default:
      constraints.append(view.centerXAnchor.constraint(equalTo: target.centerXAnchor))
    }

    switch alignment.vertical {
    case .top:
      constraints.append(view.topAnchor.constraint(equalTo: target.topAnchor))
    case .bottom:
      constraints.append(view.bottomAnchor.constraint(equalTo: target.bottomAnchor))
    default:
      constraints.append(view.centerYAnchor.constraint(equalTo: target.centerYAnchor))
    }

    return constraints
  }

  // MARK: - PortalObserving

  func hostAvailabilityDidChange(for hostName: String) {
    guard hostName == portalHostName else { return }
    sync()
  }

  func setPortalRemoved(_ removed: Bool) {
    isRemoved = removed
    hosting?.view.isHidden = removed
  }
}

// MARK: - Helpers

extension UIView {
  /// The nearest view controller in the responder chain, if any.
  var nearestViewController: UIViewController? {
    var responder: UIResponder? = self
    while let current = responder {
      if let controller = current as? UIViewController { return controller }
      responder = current.next
    }
    return nil
  }
}

extension UIViewController {
  /// The topmost view controller reached by walking up `parent` — the root of this presentation
  /// (the app root, or a modal's root).
  var portalTopmostContainer: UIViewController {
    var top = self
    while let parent = top.parent { top = parent }
    return top
  }
}
#endif
