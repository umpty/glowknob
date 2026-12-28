import CoreGraphics
import Foundation
package import GlowknobCore
import IOKit

/// The cables of a Mac with Apple silicon.
@MainActor
package final class SystemWires: Wires {
  package init() {}

  package func wire(to display: UInt32) -> (any Wire)? {
    guard CGDisplayIsBuiltin(display) == 0, let location = location(of: display) else { return nil }
    let services = Self.services()
    defer { for service in services { IOObjectRelease(service.entry) } }
    guard
      let place = Cable.end(
        for: location, among: services.map(\.end), externalDisplays: Self.externalDisplays)
    else { return nil }
    return SystemWire(services[place].entry)
  }

  /// Which end would be used, without opening it.
  package func path(to display: UInt32) -> String? {
    guard let location = location(of: display) else { return nil }
    let services = Self.services()
    defer { for service in services { IOObjectRelease(service.entry) } }
    return Cable.end(
      for: location, among: services.map(\.end), externalDisplays: Self.externalDisplays
    ).map { services[$0].end.path }
  }

  private func location(of display: UInt32) -> String? {
    // SAFETY: the call hands over a reference, which is taken here.
    let info = unsafe Hidden.displayInfo?(display)?.takeRetainedValue() as? [String: Any]
    return info?["IODisplayLocation"] as? String
  }

  private static var externalDisplays: Int {
    var list = [CGDirectDisplayID](repeating: 0, count: 32)
    var count: UInt32 = 0
    // SAFETY: the list has room for as many numbers as the call is told.
    guard unsafe CGGetOnlineDisplayList(32, &list, &count) == .success else { return 0 }
    return list.prefix(Int(count)).count { CGDisplayIsBuiltin($0) == 0 }
  }

  private static func services() -> [(entry: io_service_t, end: CableEnd)] {
    var iterator: io_iterator_t = 0
    // SAFETY: the call takes the dictionary and writes the iterator, which is released below.
    guard
      unsafe IOServiceGetMatchingServices(
        kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS
    else { return [] }
    defer { IOObjectRelease(iterator) }
    var result: [(io_service_t, CableEnd)] = []
    while case let entry = IOIteratorNext(iterator), entry != 0 {
      let place = property("Location", of: entry) as? String
      result.append(
        (entry, CableEnd(path: path(of: entry), isExternal: place == "External")))
    }
    return result
  }

  nonisolated static func property(_ name: String, of entry: io_registry_entry_t) -> Any? {
    // SAFETY: the call hands over a reference, which is taken here.
    unsafe IORegistryEntryCreateCFProperty(entry, name as CFString, nil, 0)?.takeRetainedValue()
  }

  private static func path(of entry: io_registry_entry_t) -> String {
    // SAFETY: the call hands over a reference, which is taken here.
    unsafe IORegistryEntryCopyPath(entry, kIOServicePlane)?.takeRetainedValue() as String? ?? ""
  }
}

private final class SystemWire: Wire {
  private static let usual: UInt32 = 0x37
  /// The chip behind the HDMI port of some Macs passes messages on from an address of its own.
  private static let behindConverter: UInt32 = 0xb7
  private static let converter = "AppleDCPMCDP29XX"
  private static let host: UInt32 = 0x51

  // SAFETY: it is never changed after `init`, and `Conversation` uses it for one message at a time.
  private nonisolated(unsafe) let service: CFTypeRef
  private let address: UInt32

  init?(_ entry: io_service_t) {
    // SAFETY: the call hands over a reference, which is taken here.
    guard let service = unsafe Hidden.createService?(nil, entry)?.takeRetainedValue(),
      unsafe Hidden.read != nil, unsafe Hidden.write != nil
    else { return nil }
    unsafe self.service = service
    var parent: io_registry_entry_t = 0
    // SAFETY: the call writes one entry, which is released below.
    let status = unsafe IORegistryEntryGetParentEntry(entry, kIOServicePlane, &parent)
    let maker =
      status == KERN_SUCCESS
      ? SystemWires.property("EPICProviderClass", of: parent) as? String : nil
    if status == KERN_SUCCESS { IOObjectRelease(parent) }
    address = maker == Self.converter ? Self.behindConverter : Self.usual
  }

  func send(_ bytes: [UInt8]) -> Bool {
    var bytes = bytes
    // SAFETY: the call reads as many bytes as it is told, and the list has them.
    return unsafe Hidden.write?(service, address, Self.host, &bytes, UInt32(bytes.count))
      == kIOReturnSuccess
  }

  func receive(_ count: Int) -> [UInt8]? {
    var bytes = [UInt8](repeating: 0, count: count)
    // SAFETY: the call writes at most as many bytes as it is told, and the list has room for them.
    let status = unsafe Hidden.read?(service, address, 0, &bytes, UInt32(count))
    return status == kIOReturnSuccess ? bytes : nil
  }
}

@MainActor
package final class SystemOwnLight: OwnLight {
  package init() {}

  package func level(of display: UInt32) -> Double? {
    guard let canChange = Hidden.canChangeLight, canChange(display),
      let get = unsafe Hidden.getLight,
      Hidden.setLight != nil
    else { return nil }
    var level: Float = -1
    // SAFETY: the call writes one number.
    guard unsafe get(display, &level) == 0, 0...1 ~= level else { return nil }
    return Double(level)
  }

  package func set(_ level: Double, on display: UInt32) -> Bool {
    guard let set = Hidden.setLight, set(display, Float(level)) == 0 else { return false }
    return true
  }
}
