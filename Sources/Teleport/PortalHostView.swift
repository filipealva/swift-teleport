#if canImport(UIKit)
import UIKit

/// A named destination that receives content teleported by ``PortalView`` or ``Portal``.
///
/// While mounted in a window, a host registers itself in the ``PortalRegistry`` under its
/// `name`. It is a transparent, "box-none" container: touches on empty areas pass through
/// to the views beneath it, while teleported content stays interactive.
///
/// - Note: Two hosts active under the same name at once is undefined — the most recently
///   registered one wins (matching react-native-teleport). Use unique names.
@MainActor
public final class PortalHostView: UIView {
  /// The registry name this host is reachable by. Setting it re-registers the host.
  public var name: String? {
    didSet {
      guard name != oldValue else { return }
      updateRegistration()
    }
  }

  /// Identity token so the registry can guard against a stale host evicting a newer one.
  private let token = PortalInstanceID()
  private var registeredName: String?

  /// Creates a host, optionally pre-named.
  public init(name: String? = nil) {
    super.init(frame: .zero)
    self.name = name
    backgroundColor = .clear
    updateRegistration()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  deinit {
    // Backstop: balance registration even if the view is released without a clean
    // window-removal (UIView dealloc happens on the main thread).
    MainActor.assumeIsolated {
      if let registeredName {
        PortalRegistry.shared.unregisterHost(name: registeredName, token: token)
      }
    }
  }

  // MARK: - Registration

  public override func didMoveToWindow() {
    super.didMoveToWindow()
    updateRegistration()
  }

  /// A host is "available" while it has a name and is mounted in a window.
  private func updateRegistration() {
    let shouldRegister = window != nil && name != nil

    if shouldRegister {
      if registeredName != name {
        if let registeredName {
          PortalRegistry.shared.unregisterHost(name: registeredName, token: token)
        }
        if let name {
          PortalRegistry.shared.registerHost(self, name: name, token: token)
        }
        registeredName = name
      }
    } else if let registeredName {
      PortalRegistry.shared.unregisterHost(name: registeredName, token: token)
      self.registeredName = nil
    }
  }

  // MARK: - Box-none hit testing

  public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let hit = super.hitTest(point, with: event)
    // Transparent to touches on empty areas; teleported subviews still receive them.
    return hit === self ? nil : hit
  }
}
#endif
