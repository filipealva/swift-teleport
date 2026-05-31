#if canImport(UIKit)
import Testing
import SwiftUI
import UIKit
@testable import Teleport

@MainActor
@Suite("SwiftUI integration", .serialized)
struct SwiftUIIntegrationTests {

  /// Spins the main run loop so SwiftUI can commit its view tree and the bridge can settle.
  private func pump(_ seconds: TimeInterval = 0.4) {
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
  }

  @Test("A SwiftUI PortalHost registers while mounted and unregisters when removed")
  func hostRegistration() {
    let window = makeTestWindow()
    window.rootViewController = UIHostingController(rootView: PortalHost("su.host"))
    window.makeKeyAndVisible()
    pump()
    #expect(PortalRegistry.shared.isHostAvailable("su.host") == true)

    window.rootViewController = UIViewController()
    pump()
    #expect(PortalRegistry.shared.isHostAvailable("su.host") == false)
  }

  @Test("A SwiftUI Portal positions its content over the resolved host")
  func portalTracksHost() {
    let marker = UIView()
    let root = ZStack {
      Portal(hostName: "su.teleport") {
        MarkerRepresentable(view: marker).frame(width: 20, height: 20)
      }
      PortalHost("su.teleport")
    }
    let window = makeTestWindow()
    window.rootViewController = UIHostingController(rootView: root)
    window.makeKeyAndVisible()
    pump()

    let host = PortalRegistry.shared.host(named: "su.teleport")
    #expect(host != nil)
    #expect(marker.window === window)  // content is live and on screen

    if let host {
      window.layoutIfNeeded()
      // The content is centered over the host (default alignment), tracking its frame.
      let hostCenter = host.convert(CGPoint(x: host.bounds.midX, y: host.bounds.midY), to: window)
      let markerCenter = marker.convert(CGPoint(x: marker.bounds.midX, y: marker.bounds.midY), to: window)
      #expect(abs(hostCenter.x - markerCenter.x) < 1)
      #expect(abs(hostCenter.y - markerCenter.y) < 1)
    }

    window.rootViewController = UIViewController()
    pump()
  }
}
#endif
