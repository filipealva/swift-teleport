#if canImport(UIKit)
import Testing
import UIKit
@testable import Teleport

@MainActor
@Suite("PortalController", .serialized)
struct PortalControllerTests {

  @Test("usePortal targets the requested host, defaulting to root")
  func usePortalHostName() {
    #expect(usePortal("ctrl.x").hostName == "ctrl.x")
    #expect(usePortal().hostName == PortalRegistry.rootHostName)
  }

  @Test("The controller mirrors registry availability")
  func reflectsAvailability() {
    let controller = usePortal("ctrl.avail")
    #expect(controller.isHostAvailable == false)

    let window = makeTestWindow()
    let host = PortalHostView(name: "ctrl.avail")
    window.addSubview(host)
    #expect(controller.isHostAvailable == true)

    host.removeFromSuperview()
    #expect(controller.isHostAvailable == false)
  }

  @Test("Controller removePortal hides matching current portals")
  func removePortalThroughController() {
    let window = makeTestWindow()
    let host = PortalHostView(name: "ctrl.rm")
    window.addSubview(host)
    let portal = PortalView(name: "sheet", hostName: "ctrl.rm")
    window.addSubview(portal)

    usePortal("ctrl.rm").removePortal("sheet")
    #expect(portal.contentView.isHidden == true)

    host.removeFromSuperview()
  }
}
#endif
