#if canImport(UIKit)
import Testing
import UIKit
@testable import Teleport

@MainActor
@Suite("PortalView", .serialized)
struct PortalViewTests {

  // MARK: - Local fallback & migration

  @Test("Content renders locally when no host exists")
  func localFallback() {
    let window = makeTestWindow()
    let portal = PortalView(hostName: "pv.missing")
    window.addSubview(portal)
    #expect(portal.contentView.superview === portal)
  }

  @Test("Content migrates into a host that appears later, then snaps back")
  func migrateInAndOut() {
    let window = makeTestWindow()
    let portal = PortalView(hostName: "pv.migrate")
    window.addSubview(portal)
    #expect(portal.contentView.superview === portal)

    let host = PortalHostView(name: "pv.migrate")
    window.addSubview(host)
    #expect(portal.contentView.superview === host)

    host.removeFromSuperview()
    #expect(portal.contentView.superview === portal)
  }

  @Test("Teleporting preserves the same content view instance")
  func preservesInstance() {
    let window = makeTestWindow()
    let host = PortalHostView(name: "pv.identity")
    window.addSubview(host)

    let portal = PortalView(hostName: "pv.identity")
    window.addSubview(portal)
    let marker = UILabel()
    portal.contentView.addSubview(marker)

    #expect(portal.contentView.superview === host)
    // The same content view (and its subviews) survived the move.
    #expect(marker.superview === portal.contentView)

    host.removeFromSuperview()
    #expect(portal.contentView.superview === portal)
    #expect(marker.superview === portal.contentView)
  }

  // MARK: - setHostName

  @Test("setHostName teleports between hosts")
  func setHostNameMovesBetweenHosts() {
    let window = makeTestWindow()
    let a = PortalHostView(name: "pv.a")
    let b = PortalHostView(name: "pv.b")
    window.addSubview(a)
    window.addSubview(b)

    let portal = PortalView(hostName: "pv.a")
    window.addSubview(portal)
    #expect(portal.contentView.superview === a)

    portal.setHostName("pv.b")
    #expect(portal.hostName == "pv.b")
    #expect(portal.contentView.superview === b)

    portal.setHostName(nil)
    #expect(portal.contentView.superview === portal)

    a.removeFromSuperview()
    b.removeFromSuperview()
  }

  @Test("Content fills the host via pinned edges")
  func contentFillsHost() {
    let window = makeTestWindow()
    let host = PortalHostView(name: "pv.fill")
    host.frame = CGRect(x: 0, y: 0, width: 200, height: 120)
    window.addSubview(host)

    let portal = PortalView(hostName: "pv.fill")
    window.addSubview(portal)
    host.layoutIfNeeded()

    #expect(portal.contentView.frame == host.bounds)
    host.removeFromSuperview()
  }
}
#endif
