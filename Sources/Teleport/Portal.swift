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
    slot.onDisappear = { [weak coordinator = context.coordinator] in coordinator?.slotDidDisappear() }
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
  var onDisappear: (() -> Void)?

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

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    // Leaving this screen (pop/cover): dismiss any keyboard owned by locally-rendered teleported
    // content, which sits in the overlay and so isn't dismissed by the disappearing controller.
    onDisappear?()
  }
}

/// Owns the single persistent `UIHostingController`, hosts it once in the window's content
/// overlay, and re-positions it over the resolved host (or the local slot) by anchoring it to
/// the overlay with geometry measured from the target (see ``place(_:over:in:)``). The content
/// never moves in the view hierarchy, so its state is preserved.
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
  /// The target rect (in overlay coordinates) the current placement constraints were built from.
  private var anchoredRect = CGRect.null

  /// ``anchoredRect`` expressed in window coordinates, for the transition follower.
  private var anchoredRectInWindow: CGRect? {
    guard let overlay, let window = overlay.view.window, !anchoredRect.isNull else { return nil }
    return overlay.view.convert(anchoredRect, to: window)
  }
  private var isRemoved = false
  private let transitionFollower = PortalTransitionFollower()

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
    // When a transition-follow ends, the target's screen has just been re-parented out of its
    // transition container. Cross-container constraints were solved against the geometry at
    // activation time and UIKit does not dirty the overlay for an ancestor re-parent, so force
    // a re-solve now that the final geometry is in place.
    transitionFollower.onStop = { [weak self] in self?.resolveStalePlacement() }
    if let hosting {
      hosting.rootView = content
      sync()
      return
    }
    let hosting = UIHostingController(rootView: content)
    hosting.view.backgroundColor = .clear
    self.hosting = hosting
    applySizingOptions()
    sync()
  }

  func update(name: String?, hostName: String?, alignment: Alignment?, content: Content, animated: Bool) {
    let alignmentChanged = alignment != self.alignment
    portalName = name
    portalHostName = hostName
    self.alignment = alignment
    hosting?.rootView = content
    if alignmentChanged { applySizingOptions() }
    sync(animated: animated, force: alignmentChanged)
  }

  /// Content that *fills* its target (`alignment == nil`) is sized entirely by its placement
  /// constraints, so giving the hosting controller an intrinsic content size only adds constraints
  /// that fight the fill — when they conflict Auto Layout breaks the fill, stranding the content at
  /// the wrong size/position. Aligned content, by contrast, is sized to itself and needs it.
  private func applySizingOptions() {
    hosting?.sizingOptions = alignment == nil ? [] : [.intrinsicContentSize]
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

    // Already anchored to this target: refresh the placement if its geometry moved since we
    // last measured it (the slot reports layout regularly, so this self-heals).
    guard force || target !== currentTarget else {
      realignIfDrifted(to: target)
      return
    }
    let isReposition = currentTarget != nil
    currentTarget = target

    place(hosting.view, over: target, in: overlay)
    overlay.view.bringSubviewToFront(hosting.view)

    // When we anchor to a target (host *or* local slot) whose view controller is mid-transition (a
    // navigation push), follow that screen's motion so the content slides in *with* it instead of
    // snapping to its final position. Off a transition this is a no-op and the constraints alone
    // track the target.
    if let coordinator = target.nearestViewController?.transitionCoordinator,
       let anchorRect = anchoredRectInWindow {
      overlay.view.layoutIfNeeded()  // Resolve the tracking constraints before sampling motion.
      transitionFollower.follow(
        content: hosting.view, tracking: target, during: coordinator,
        anchorRect: anchorRect,
        remeasureAnchor: { [weak self] in self?.remeasurePlacementForFollow() },
        revealOnMove: true)
    } else {
      transitionFollower.stop()
    }

    if animated, isReposition {
      UIView.animate(withDuration: 0.35, delay: 0, options: [.curveEaseInOut, .allowUserInteraction]) {
        overlay.view.layoutIfNeeded()
      }
    }
  }

  /// Re-measures the current target and re-places the content when the target's geometry moved.
  /// Called from every slot layout pass, so placement self-heals after anything that moves the
  /// target without notifying us. Skipped mid-transition, where geometry is in flux and the
  /// follower owns the visuals.
  private func realignIfDrifted(to target: UIView) {
    guard let hosting, let overlay, hosting.view.window != nil, target.window != nil,
          !transitionFollower.isFollowing,
          target.nearestViewController?.transitionCoordinator == nil else { return }

    let rect = target.convert(target.bounds, to: overlay.view)
    if rect.integral != anchoredRect.integral {
      place(hosting.view, over: target, in: overlay)
      overlay.view.layoutIfNeeded()
    }
  }

  /// Re-measures and re-places against the current target. Used when a transition-follow ends:
  /// the target's screen has just settled into its final position, so the rect measured when the
  /// constraints were created (mid-transition) may be stale.
  private func resolveStalePlacement() {
    guard let target = currentTarget else { return }
    realignIfDrifted(to: target)
  }

  /// Re-builds the placement against the target's *current* geometry mid-follow and returns the
  /// fresh anchor rect (in window coordinates). The initial placement can be measured before the
  /// target's screen has finished laying out, leaving the content sized wrong; it must be re-laid
  /// out at the true size — scaling it to fit would visibly distort it.
  private func remeasurePlacementForFollow() -> CGRect? {
    guard let hosting, let overlay, let target = currentTarget else { return nil }
    place(hosting.view, over: target, in: overlay)
    overlay.view.layoutIfNeeded()
    return anchoredRectInWindow
  }

  /// Pins `view` (living in the overlay) over `target` by anchoring it to the *overlay* with
  /// constants measured via `convert(_:to:)`.
  ///
  /// Deliberately not constrained to the target itself: constraints that span view-controller
  /// containers are solved from layout geometry only, and SwiftUI positions screens partly via
  /// transforms/layer geometry the layout engine cannot see — anchoring to a pushed screen's host
  /// that way lands a constant offset off (by the navigation chrome). `convert` reflects the real
  /// rendered geometry, transforms included.
  private func place(_ view: UIView, over target: UIView, in overlay: PortalOverlayController) {
    let anchor: UIView = overlay.view
    let rect = target.convert(target.bounds, to: anchor)
    anchoredRect = rect

    NSLayoutConstraint.deactivate(placementConstraints)
    var constraints: [NSLayoutConstraint] = []
    if let alignment {
      // Self-sized content anchored to the target's rect by alignment.
      switch alignment.horizontal {
      case .leading:
        constraints.append(view.leadingAnchor.constraint(equalTo: anchor.leadingAnchor, constant: rect.minX))
      case .trailing:
        constraints.append(view.trailingAnchor.constraint(equalTo: anchor.leadingAnchor, constant: rect.maxX))
      default:
        constraints.append(view.centerXAnchor.constraint(equalTo: anchor.leadingAnchor, constant: rect.midX))
      }
      switch alignment.vertical {
      case .top:
        constraints.append(view.topAnchor.constraint(equalTo: anchor.topAnchor, constant: rect.minY))
      case .bottom:
        constraints.append(view.bottomAnchor.constraint(equalTo: anchor.topAnchor, constant: rect.maxY))
      default:
        constraints.append(view.centerYAnchor.constraint(equalTo: anchor.topAnchor, constant: rect.midY))
      }
    } else {
      // Fill the target's rect exactly.
      constraints = [
        view.leadingAnchor.constraint(equalTo: anchor.leadingAnchor, constant: rect.minX),
        view.topAnchor.constraint(equalTo: anchor.topAnchor, constant: rect.minY),
        view.widthAnchor.constraint(equalToConstant: rect.width),
        view.heightAnchor.constraint(equalToConstant: rect.height),
      ]
    }
    NSLayoutConstraint.activate(constraints)
    placementConstraints = constraints
  }

  /// Resigns any first responder inside the teleported content, dismissing the keyboard. Used when
  /// the content's host (and the screen it lived on) goes away — the responder sits in the overlay,
  /// not in the disappearing view controller, so it would otherwise be stranded on screen.
  func dismissKeyboard() {
    hosting?.view.endEditing(true)
  }

  /// The local slot's screen is leaving. This only matters when the content is actually rendering
  /// *in that slot* — if it's teleported to a live host it lives above the whole presentation and
  /// may stay visible (e.g. when a child screen is merely pushed on top), so we must neither steal
  /// its focus nor move it. When the content *is* local, dismiss any keyboard it holds and, if the
  /// exit is animated, slide it out *with* the screen instead of snapping it away.
  func slotDidDisappear() {
    guard let slot, currentTarget === slot.view else { return }
    dismissKeyboard()
    if let coordinator = slot.transitionCoordinator, let hosting,
       let anchorRect = anchoredRectInWindow {
      overlay?.view.layoutIfNeeded()
      transitionFollower.follow(
        content: hosting.view, tracking: slot.view, during: coordinator,
        anchorRect: anchorRect, mode: .departure,
        remeasureAnchor: { [weak self] in self?.remeasurePlacementForFollow() })
    }
  }

  func teardown() {
    transitionFollower.onStop = nil  // No point re-solving placement for a portal going away.
    transitionFollower.stop()
    PortalRegistry.shared.unregisterPortal(self)
    guard let hosting else { return }
    hosting.willMove(toParent: nil)
    NSLayoutConstraint.deactivate(placementConstraints)
    hosting.view.removeFromSuperview()
    hosting.removeFromParent()
    self.hosting = nil
  }

  // MARK: - PortalObserving

  func hostAvailabilityDidChange(for hostName: String) {
    guard hostName == portalHostName else { return }
    // Note availability *before* re-syncing: if the host vanished (its screen was popped) the
    // content falls back to the local slot and we dismiss any keyboard it was holding. This is the
    // end-of-transition backstop; ``hostWillDisappear(coordinator:)`` handles the same at the start.
    let hostVanished = PortalRegistry.shared.host(named: hostName) == nil
    sync()
    if hostVanished {
      dismissKeyboard()
    }
  }

  func hostWillDisappear(coordinator: UIViewControllerTransitionCoordinator?) {
    // The host's screen is *beginning* to leave. Dismiss any keyboard the content holds now (at the
    // start), not when the host finally unregisters at the end — the responder lives in the overlay,
    // so nothing else will. If the exit is animated, slide the content out *with* the screen by
    // following the host until the transition finishes (then the host unregisters and we fall back).
    dismissKeyboard()
    guard let coordinator, let hosting,
          let host = portalHostName.flatMap({ PortalRegistry.shared.host(named: $0) }),
          currentTarget === host,
          let anchorRect = anchoredRectInWindow else { return }
    overlay?.view.layoutIfNeeded()
    transitionFollower.follow(
      content: hosting.view, tracking: host, during: coordinator,
      anchorRect: anchorRect, mode: .departure,
      remeasureAnchor: { [weak self] in self?.remeasurePlacementForFollow() })
  }

  func setPortalRemoved(_ removed: Bool) {
    isRemoved = removed
    hosting?.view.isHidden = removed
    if removed {
      transitionFollower.stop()
    }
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
