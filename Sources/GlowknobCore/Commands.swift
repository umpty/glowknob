/// What can be asked of a display over its cable, by the number that DDC/CI gives it.
package enum Feature: UInt8, Sendable, CaseIterable {
  case brightness = 0x10
  case contrast = 0x12
  case volume = 0x62
  case input = 0x60

  /// The part of the range below which nobody is sent. A display at its lowest light or contrast may show nothing, and
  /// then nobody can find the way back.
  package var floor: Double {
    switch self {
    case .brightness: 0.1
    case .contrast: 0.3
    case .volume, .input: 0
    }
  }
}

package struct Reading: Sendable, Equatable {
  package var value: UInt16
  package let most: UInt16

  package init(value: UInt16, most: UInt16) {
    self.value = value
    self.most = most
  }

  package var share: Double { most == 0 ? 0 : min(1, Double(value) / Double(most)) }

  /// The share after a change that is at least one step of the display, which may have few.
  package func share(changedBy change: Double) -> Double {
    guard most > 0, change != 0 else { return share }
    let wanted = Double(value(at: share + change))
    let least = Double(value) + (change < 0 ? -1 : 1)
    return min(1, max(0, (change < 0 ? min(wanted, least) : max(wanted, least)) / Double(most)))
  }

  /// The lowest value that is ever sent. It is rounded up, so a display with a range of 1 to 4 does not get 0.
  package func floorValue(_ feature: Feature) -> UInt16 {
    guard feature.floor > 0, most > 0 else { return 0 }
    return min(most, UInt16((Double(most) * feature.floor - 1e-9).rounded(.up)))
  }

  /// Where the lowest value that is sent lies in the range.
  package func floorShare(_ feature: Feature) -> Double {
    most == 0 ? 0 : Double(floorValue(feature)) / Double(most)
  }

  package func value(at share: Double) -> UInt16 {
    UInt16((Double(most) * min(1, max(0, share))).rounded())
  }
}

package enum Reply: Sendable, Equatable {
  case reading(Reading)
  /// The display understood the question and does not have this.
  case unsupported
  /// Nothing, or something that is no answer to the question.
  case silent
}

/// The inputs that a display of today can have, by the number that DDC/CI gives them.
package enum Input: UInt16, Sendable, CaseIterable {
  case displayPort1 = 0x0f
  case displayPort2 = 0x10
  case hdmi1 = 0x11
  case hdmi2 = 0x12
  case usbC = 0x1b

  /// Some displays put something of their own into the upper half.
  package init?(answer: UInt16) { self.init(rawValue: answer & 0xff) }

  package var name: String {
    switch self {
    case .displayPort1: "DisplayPort 1"
    case .displayPort2: "DisplayPort 2"
    case .hdmi1: "HDMI 1"
    case .hdmi2: "HDMI 2"
    case .usbC: "USB-C"
    }
  }
}

/// The messages of DDC/CI. The bytes leave out the address that the cable adds.
package enum Commands {
  private static let display: UInt8 = 0x6e
  private static let host: UInt8 = 0x51
  private static let answerSeed: UInt8 = 0x50
  private static let lengthFlag: UInt8 = 0x80
  private static let ask: UInt8 = 0x01
  private static let answer: UInt8 = 0x02
  private static let change: UInt8 = 0x03
  package static let replyLength = 11

  package static func ask(_ feature: Feature) -> [UInt8] { message([ask, feature.rawValue]) }

  package static func change(_ feature: Feature, to value: UInt16) -> [UInt8] {
    message([change, feature.rawValue, UInt8(value >> 8), UInt8(value & 0xff)])
  }

  private static func message(_ body: [UInt8]) -> [UInt8] {
    let bytes = [lengthFlag | UInt8(body.count)] + body
    return bytes + [bytes.reduce(display ^ host, ^)]
  }

  /// Displays answer with zeros, with an older answer or with an echo, so every byte that is known is compared.
  package static func reply(_ bytes: [UInt8], to feature: Feature) -> Reply {
    guard bytes.count >= replyLength, bytes[0] == display,
      // Some displays put the address of the host where the length belongs, and still count the length.
      bytes[1] == lengthFlag | 8 || bytes[1] == host, bytes[2] == answer,
      bytes[4] == feature.rawValue,
      bytes[2..<10].reduce(answerSeed ^ display ^ (lengthFlag | 8), ^) == bytes[10]
    else { return .silent }
    switch bytes[3] {
    case 0:
      return .reading(
        Reading(
          value: UInt16(bytes[8]) << 8 | UInt16(bytes[9]),
          most: UInt16(bytes[6]) << 8 | UInt16(bytes[7])))
    case 1: return .unsupported
    default: return .silent
    }
  }
}

/// The cable to one display.
package protocol Wire: Sendable {
  func send(_ bytes: [UInt8]) -> Bool
  func receive(_ count: Int) -> [UInt8]?
}

/// Talks to one display, one message after the other, with the pauses that DDC/CI asks for.
package actor Conversation {
  private static let beforeMessage = Duration.milliseconds(50)
  private static let beforeAnswer = Duration.milliseconds(50)
  private static let attempts = 3

  private let wire: any Wire
  private let pause: @Sendable (Duration) async -> Void
  private var last: Task<Void, Never>?

  package init(
    _ wire: any Wire,
    pause: @escaping @Sendable (Duration) async -> Void = { try? await Task.sleep(for: $0) }
  ) {
    self.wire = wire
    self.pause = pause
  }

  package func ask(_ feature: Feature) async -> Reply {
    await inTurn {
      for _ in 0..<Self.attempts {
        await self.pause(Self.beforeMessage)
        guard await self.send(Commands.ask(feature)) else { continue }
        await self.pause(Self.beforeAnswer)
        guard let bytes = await self.receive() else { continue }
        let reply = Commands.reply(bytes, to: feature)
        if reply != .silent { return reply }
      }
      return .silent
    }
  }

  package func change(_ feature: Feature, to value: UInt16) async -> Bool {
    await inTurn {
      await self.pause(Self.beforeMessage)
      return await self.send(Commands.change(feature, to: value))
    }
  }

  // The driver may take its time, so it is called away from the threads that everybody shares.
  @concurrent private nonisolated func send(_ bytes: [UInt8]) async -> Bool { wire.send(bytes) }
  @concurrent private nonisolated func receive() async -> [UInt8]? {
    wire.receive(Commands.replyLength)
  }

  /// A question and its answer belong together, also while this waits between the two.
  private func inTurn<Result: Sendable>(_ work: @escaping @Sendable () async -> Result) async
    -> Result
  {
    let before = last
    let task = Task {
      await before?.value
      return await work()
    }
    last = Task { _ = await task.value }
    return await task.value
  }
}
