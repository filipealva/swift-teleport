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

  // MARK: - Animated moves

  @Test("An animated teleport flies above everything else in the window")
  func animatedFlightRunsAboveWindowContent() {
    let window = makeTestWindow()
    window.makeKeyAndVisible()
    let host = PortalHostView(name: "pv.zorder")
    host.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
    window.addSubview(host)

    let portal = PortalView()
    portal.frame = CGRect(x: 20, y: 300, width: 100, height: 100)
    window.addSubview(portal)

    // Chrome layered above the feed — like sibling cards or a dimming view. The flight must
    // pass *over* it, not duck behind it.
    let chrome = UIView(frame: window.bounds)
    window.addSubview(chrome)
    window.layoutIfNeeded()

    portal.setHostName("pv.zorder", animated: true)
    #expect(portal.contentView.superview === window)
    #expect(window.subviews.last === portal.contentView)  // above the chrome, not behind it

    // The test runner has no render loop, so the flight can never complete here (animated settle
    // is exercised by the example app). End deterministically — the generation bump makes any
    // late completion inert.
    portal.setHostName(nil)
    #expect(portal.contentView.superview === portal)

    host.removeFromSuperview()
  }

  @Test("Interrupting an animated teleport with the reverse move settles locally")
  func interruptedFlightReversesCleanly() {
    let window = makeTestWindow()
    window.makeKeyAndVisible()
    let host = PortalHostView(name: "pv.interrupt")
    host.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
    window.addSubview(host)

    let portal = PortalView()
    portal.frame = CGRect(x: 20, y: 300, width: 100, height: 100)
    window.addSubview(portal)
    window.layoutIfNeeded()

    // Expand, then reverse mid-flight — the quick tap-tap of a shared-element card.
    portal.setHostName("pv.interrupt", animated: true)
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    portal.setHostName(nil, animated: true)
    #expect(portal.contentView.superview === window)  // the reverse flight took over
    #expect(window.subviews.last === portal.contentView)
    #expect(portal.hostName == nil)

    // End the chain with a non-animated move and verify the interrupted flights left no stale
    // state behind. (In an environment with a render loop, the pump also gives the two stale
    // completions a chance to misbehave — they must not re-parent the content.)
    portal.setHostName("pv.interrupt")
    #expect(portal.contentView.superview === host)
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    #expect(portal.contentView.superview === host)
    #expect(portal.contentView.frame == host.bounds)

    host.removeFromSuperview()
  }

  @Test("A move that supersedes an in-flight animated teleport wins; the stale flight must not settle")
  func supersededAnimatedMoveDoesNotSettle() {
    let window = makeTestWindow()
    let host = PortalHostView(name: "pv.race")
    host.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
    window.addSubview(host)

    let portal = PortalView()
    portal.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    window.addSubview(portal)
    window.layoutIfNeeded()

    // Start an animated flight into the host: the content is lifted into the window.
    portal.setHostName("pv.race", animated: true)
    #expect(portal.contentView.superview === window)

    // Supersede it mid-flight: the content must land locally now…
    portal.setHostName(nil)
    #expect(portal.contentView.superview === portal)

    // …and stay there once the stale flight's completion fires — it must not re-parent
    // the content back into the old host.
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    #expect(portal.contentView.superview === portal)

    host.removeFromSuperview()
  }

  // MARK: - Keyboard

  @Test("Losing the host dismisses a keyboard held by teleported content")
  func hostLossResignsFirstResponder() {
    let window = makeTestWindow()
    window.makeKeyAndVisible()

    let host = PortalHostView(name: "pv.keyboard")
    window.addSubview(host)

    let portal = PortalView(hostName: "pv.keyboard")
    window.addSubview(portal)

    let field = UITextField()
    portal.contentView.addSubview(field)
    #expect(portal.contentView.superview === host)

    #expect(field.becomeFirstResponder())
    #expect(field.isFirstResponder)

    // The host disappears (its screen was popped). The content falls back to the local slot —
    // which may be off-screen — so the first responder it carries must be resigned, otherwise the
    // keyboard is stranded (it lives in re-parented content, not in the popped controller).
    host.removeFromSuperview()
    #expect(portal.contentView.superview === portal)
    #expect(!field.isFirstResponder)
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
