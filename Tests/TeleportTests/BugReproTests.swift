#if canImport(UIKit)
import Testing
import SwiftUI
import UIKit
@testable import Teleport

@MainActor
@Suite("Reported bugs", .serialized)
struct BugReproTests {

  private func pump(_ seconds: TimeInterval = 0.4) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
  }

  // MARK: - Bug 1: touch passthrough

  @Test("UIKit: empty areas of teleported content pass touches through to the background")
  func uikitContentPassesThrough() {
    let window = makeTestWindow()
    let background = UIControl(frame: window.bounds)
    window.addSubview(background)

    let host = PortalHostView(name: "bug.uikit")
    host.frame = window.bounds
    window.addSubview(host)

    let portal = PortalView(hostName: "bug.uikit")
    window.addSubview(portal)
    let dot = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
    portal.contentView.addSubview(dot)
    window.layoutIfNeeded()

    // A tap in the empty center should reach the background, not the host/content.
    let center = CGPoint(x: window.bounds.midX, y: window.bounds.midY)
    #expect(window.hitTest(center, with: nil) === background)
    // A tap on the actual content still hits the content.
    #expect(window.hitTest(CGPoint(x: 20, y: 20), with: nil) === dot)

    host.removeFromSuperview()
  }

  @Test("SwiftUI: interactive content stays hittable while empty areas pass through")
  func swiftUIOverlayPassesThrough() {
    let control = UIControl()
    let root = ZStack {
      Portal(hostName: "bug.swiftui") {
        MarkerRepresentable(view: control).frame(width: 80, height: 40)
      }
      PortalHost("bug.swiftui")
    }
    let window = makeTestWindow()
    window.rootViewController = UIHostingController(rootView: root)
    window.makeKeyAndVisible()
    pump()

    let host = PortalRegistry.shared.host(named: "bug.swiftui")
    #expect(host != nil)
    if let host {
      let overlay = PortalRegistry.shared.overlayController(forSlotView: host)
      #expect(overlay != nil)
      if let overlay {
        window.layoutIfNeeded()
        // The interactive content sits over the host's center and still receives touches.
        let hostCenter = host.convert(CGPoint(x: host.bounds.midX, y: host.bounds.midY), to: overlay.view)
        #expect(overlay.view.hitTest(hostCenter, with: nil) === control)
        // A point well away from the 80x40 content passes through the box-none overlay.
        let away = CGPoint(x: hostCenter.x + 150, y: hostCenter.y)
        #expect(overlay.view.hitTest(away, with: nil) == nil)
      }
    }

    window.rootViewController = UIViewController()
    pump()
  }

  // MARK: - Bug 2: state preservation

  @Test("SwiftUI: teleporting never rebuilds the content (state is preserved)")
  func teleportDoesNotRebuildContent() {
    let counter = MakeCounter()
    let model = TeleportProbeModel()
    let window = makeTestWindow()
    window.rootViewController = UIHostingController(rootView: TeleportProbe(model: model, counter: counter))
    window.makeKeyAndVisible()
    pump()

    let initial = counter.makes
    #expect(initial == 1)

    // Teleport in, out, and back in.
    model.inHost = true
    pump()
    model.inHost = false
    pump()
    model.inHost = true
    pump()

    // If the content were recreated on any teleport, `makes` would have grown and state lost.
    #expect(counter.makes == initial)

    window.rootViewController = UIViewController()
    pump()
  }
}
#endif
