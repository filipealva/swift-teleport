#if canImport(UIKit)
import Testing
import UIKit
@testable import Teleport

@MainActor
@Suite("PortalHostView", .serialized)
struct PortalHostViewTests {

  // MARK: - Registration lifecycle

  @Test("A host only registers while mounted in a window")
  func registersOnlyWhenInWindow() {
    let host = PortalHostView(name: "host.window")
    // Not in a window yet — not available.
    #expect(PortalRegistry.shared.isHostAvailable("host.window") == false)

    let window = makeTestWindow()
    window.addSubview(host)
    #expect(PortalRegistry.shared.isHostAvailable("host.window") == true)

    host.removeFromSuperview()
    #expect(PortalRegistry.shared.isHostAvailable("host.window") == false)
  }

  // MARK: - Box-none hit testing

  @Test("Empty areas of a host are transparent to touches")
  func boxNoneEmpty() {
    let host = PortalHostView(name: "host.empty")
    host.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    #expect(host.hitTest(CGPoint(x: 50, y: 50), with: nil) == nil)
  }

  @Test("A host forwards touches to its content")
  func boxNoneForwardsToContent() {
    let host = PortalHostView(name: "host.content")
    host.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    let content = UIView(frame: host.bounds)
    host.addSubview(content)
    #expect(host.hitTest(CGPoint(x: 50, y: 50), with: nil) === content)
  }
}
#endif
