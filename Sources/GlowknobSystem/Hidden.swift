import CoreGraphics
import Foundation
import IOKit

/// Functions of macOS that Apple does not describe. Each is looked up while running, and what needs it is left out when
/// it is not there. SIP and the rights of the user stay as they are.
enum Hidden {
  typealias DisplayInfo = @convention(c) (UInt32) -> Unmanaged<CFDictionary>?
  typealias CreateService =
    @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
  typealias Transfer =
    @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
  typealias CanChangeLight = @convention(c) (UInt32) -> Bool
  typealias GetLight = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
  typealias SetLight = @convention(c) (UInt32, Float) -> Int32

  private static let frameworks = "/System/Library/Frameworks"
  private static let ioKit = "\(frameworks)/IOKit.framework/IOKit"
  private static let services =
    "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices"

  // SAFETY: the types are those that every program of this kind has used since macOS 11, and nothing here is called when
  // the name is gone.
  static let displayInfo = unsafe find(
    "CoreDisplay_DisplayCreateInfoDictionary",
    in: "\(frameworks)/CoreDisplay.framework/CoreDisplay",
    as: DisplayInfo.self)
  static let createService = unsafe find(
    "IOAVServiceCreateWithService", in: ioKit, as: CreateService.self)
  static let write = unsafe find("IOAVServiceWriteI2C", in: ioKit, as: Transfer.self)
  static let read = unsafe find("IOAVServiceReadI2C", in: ioKit, as: Transfer.self)
  static let canChangeLight = unsafe find(
    "DisplayServicesCanChangeBrightness", in: services, as: CanChangeLight.self)
  static let getLight = unsafe find("DisplayServicesGetBrightness", in: services, as: GetLight.self)
  static let setLight = unsafe find("DisplayServicesSetBrightness", in: services, as: SetLight.self)

  @unsafe private static func find<Function>(
    _ name: String, in library: String, as type: Function.Type
  ) -> Function? {
    guard let handle = unsafe dlopen(library, RTLD_LAZY), let symbol = unsafe dlsym(handle, name)
    else { return nil }
    return unsafe unsafeBitCast(symbol, to: type)
  }
}
