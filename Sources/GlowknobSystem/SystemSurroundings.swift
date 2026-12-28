import AppKit
import CoreAudio
package import GlowknobInterface

@MainActor
package final class SystemSurroundings: Surroundings {
  package init() {}

  package var pointed: UInt32? {
    let place = NSEvent.mouseLocation
    return NSScreen.screens.first { NSMouseInRect(place, $0.frame, false) }?.number
  }

  package var soundDisplay: String? {
    let system = AudioObjectID(kAudioObjectSystemObject)
    var device = AudioObjectID(kAudioObjectUnknown)
    guard Self.read(kAudioHardwarePropertyDefaultOutputDevice, of: system, into: &device) else {
      return nil
    }
    var kind: UInt32 = 0
    guard Self.read(kAudioDevicePropertyTransportType, of: device, into: &kind),
      [kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort].contains(kind),
      !Self.hasVolume(device)
    else { return nil }
    var name: Unmanaged<CFString>?
    guard Self.read(kAudioObjectPropertyName, of: device, into: &name) else { return nil }
    // SAFETY: the call hands over a reference, which is taken here.
    return unsafe name?.takeRetainedValue() as String?
  }

  private static func hasVolume(_ device: AudioObjectID) -> Bool {
    var address = AudioObjectPropertyAddress(
      mSelector: kAudioDevicePropertyVolumeScalar, mScope: kAudioDevicePropertyScopeOutput,
      mElement: kAudioObjectPropertyElementMain)
    // SAFETY: the call only reads the address.
    return unsafe AudioObjectHasProperty(device, &address)
  }

  @safe private static func read<Value>(
    _ property: AudioObjectPropertySelector, of object: AudioObjectID, into value: inout Value
  ) -> Bool {
    var address = AudioObjectPropertyAddress(
      mSelector: property, mScope: kAudioObjectPropertyScopeGlobal,
      mElement: kAudioObjectPropertyElementMain)
    var size = UInt32(MemoryLayout<Value>.size)
    // SAFETY: the call is told the size of the value and writes no more than that.
    return withUnsafeMutablePointer(to: &value) {
      unsafe AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) == noErr
    }
  }
}
