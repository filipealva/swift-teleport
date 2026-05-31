#if canImport(UIKit)
import Testing
import UIKit
@testable import Teleport

@MainActor
@Suite("PortalRegistry", .serialized)
struct PortalRegistryTests {

  // MARK: - Availability

  @Test("isHostAvailable reflects whether a host is mounted")
  func availabilityReflectsMount() {
    #expect(PortalRegistry.shared.isHostAvailable("reg.avail") == false)

    let window = makeTestWindow()
    let host = PortalHostView(name: "reg.avail")
    window.addSubview(host)
    #expect(PortalRegistry.shared.isHostAvailable("reg.avail") == true)

    host.removeFromSuperview()
    #expect(PortalRegistry.shared.isHostAvailable("reg.avail") == false)
  }

  @Test("host(named:) returns the live host while mounted")
  func hostLookup() {
    let window = makeTestWindow()
    let host = PortalHostView(name: "reg.lookup")
    window.addSubview(host)
    #expect(PortalRegistry.shared.host(named: "reg.lookup") === host)

    host.removeFromSuperview()
    #expect(PortalRegistry.shared.host(named: "reg.lookup") == nil)
  }

  // MARK: - Overlapping hosts

  @Test("Last writer wins and availability is reference counted")
  func lastWriterWinsWithRefCount() {
    let window = makeTestWindow()
    let first = PortalHostView(name: "reg.lww")
    window.addSubview(first)
    #expect(PortalRegistry.shared.host(named: "reg.lww") === first)

    let second = PortalHostView(name: "reg.lww")
    window.addSubview(second)
    #expect(PortalRegistry.shared.host(named: "reg.lww") === second)

    // The earlier host leaving must not evict the newer owner, and the name stays
    // available because two hosts were mounted.
    first.removeFromSuperview()
    #expect(PortalRegistry.shared.host(named: "reg.lww") === second)
    #expect(PortalRegistry.shared.isHostAvailable("reg.lww") == true)

    second.removeFromSuperview()
    #expect(PortalRegistry.shared.isHostAvailable("reg.lww") == false)
    #expect(PortalRegistry.shared.host(named: "reg.lww") == nil)
  }

  @Test("Renaming a host moves its registration")
  func hostRename() {
    let window = makeTestWindow()
    let host = PortalHostView(name: "reg.old")
    window.addSubview(host)
    #expect(PortalRegistry.shared.isHostAvailable("reg.old") == true)

    host.name = "reg.new"
    #expect(PortalRegistry.shared.isHostAvailable("reg.old") == false)
    #expect(PortalRegistry.shared.isHostAvailable("reg.new") == true)

    host.removeFromSuperview()
  }

  // MARK: - removePortal

  @Test("removePortal hides current instances but not future ones")
  func removePortalIsOneShot() {
    let window = makeTestWindow()
    let host = PortalHostView(name: "reg.rm")
    window.addSubview(host)

    let current = PortalView(name: "toast", hostName: "reg.rm")
    window.addSubview(current)
    #expect(current.contentView.isHidden == false)

    PortalRegistry.shared.removePortal(named: "toast", from: "reg.rm")
    #expect(current.contentView.isHidden == true)

    // A new portal with the same name mounted afterwards is unaffected.
    let future = PortalView(name: "toast", hostName: "reg.rm")
    window.addSubview(future)
    #expect(future.contentView.isHidden == false)

    host.removeFromSuperview()
  }

  @Test("removePortal only affects the matching (name, host) pair")
  func removePortalMatchesNameAndHost() {
    let window = makeTestWindow()
    let host = PortalHostView(name: "reg.rm2")
    window.addSubview(host)

    let toast = PortalView(name: "toast", hostName: "reg.rm2")
    let banner = PortalView(name: "banner", hostName: "reg.rm2")
    window.addSubview(toast)
    window.addSubview(banner)

    PortalRegistry.shared.removePortal(named: "toast", from: "reg.rm2")
    #expect(toast.contentView.isHidden == true)
    #expect(banner.contentView.isHidden == false)

    host.removeFromSuperview()
  }
}
#endif
