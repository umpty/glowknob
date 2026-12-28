import Foundation
import GlowknobCore
import GlowknobSystem
import Testing

/// Real processes and pipes. The only display that is ever named is one that does not exist.
@MainActor
@Suite(.serialized)
struct TrialProcessTests {
  private static let nowhere = Wish(
    [
      Change(
        display: 0xdead,
        mode: Mode(id: 1, width: 1, height: 1, pixelWidth: 1, pixelHeight: 1, refreshRate: 60))
    ], seconds: 1)

  private static var program: URL {
    Bundle(for: Marker.self).bundleURL.deletingLastPathComponent().appending(path: "glowknob")
  }

  private final class Marker {}

  private func run(_ words: [String]) throws -> (status: Int32, output: String, errors: String) {
    let process = Process()
    let (output, errors) = (Pipe(), Pipe())
    process.executableURL = Self.program
    process.arguments = words
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = output
    process.standardError = errors
    try process.run()
    let texts = try [output, errors].map {
      String(decoding: try $0.fileHandleForReading.readToEnd() ?? Data(), as: UTF8.self)
    }
    process.waitUntilExit()
    return (process.terminationStatus, texts[0], texts[1])
  }

  @Test func theCommandSaysWhatItIs() throws {
    #expect(try run(["--version"]).output.wholeMatch(of: /\d+\.\d+\.\d+\n/) != nil)
    #expect(try run(["--help"]).output.hasPrefix("usage: glowknob"))
    for words in [["--what"], ["--version", "more"], ["try", "{}"]] {
      let answer = try run(words)
      #expect(answer.status == 2)
      #expect(answer.output.isEmpty && !answer.errors.isEmpty)
    }
  }

  @Test func aTrialOnNoDisplayIsRefused() throws {
    let answer = try run(try Self.nowhere.words)
    #expect(answer.status == 1)
    #expect(answer.output == "refused\n")
  }

  /// Starts `script` in the place of the program, and returns all that is heard until it ends.
  private func hear(_ script: String, answer: TrialAnswer? = nil) async throws -> [TrialNews?] {
    let folder = FileManager.default.temporaryDirectory.appending(
      path: "glowknob-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let program = folder.appending(path: "script")
    try "#!/bin/sh\n\(script)\n".write(to: program, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o700], ofItemAtPath: program.path(percentEncoded: false))
    return try await listen(to: program, answer: answer)
  }

  private func listen(to program: URL, answer: TrialAnswer? = nil) async throws -> [TrialNews?] {
    let (news, more) = AsyncStream.makeStream(of: TrialNews?.self)
    let running = try #require(
      SystemTrials(program: program).start(Self.nowhere) {
        more.yield($0)
        if $0 == nil { more.finish() }
      })
    if let answer { running.answer(answer) }
    var heard: [TrialNews?] = []
    for await one in news { heard.append(one) }
    return heard
  }

  @Test func hearsTheRealProgram() async throws {
    #expect(try await listen(to: Self.program) == [.refused, nil])
  }

  @Test func hearsEveryWordAndTheEnd() async throws {
    #expect(try await hear("echo on; echo noise; echo kept") == [.on, .kept, nil])
    #expect(try await hear("echo on; kill -9 $$") == [.on, nil])
  }

  @Test func passesTheAnswerOn() async throws {
    let echo = "read word; test \"$word\" = keep && echo kept || echo back"
    #expect(try await hear(echo, answer: .keep) == [.kept, nil])
    #expect(try await hear(echo, answer: .goBack) == [.back, nil])
  }

  @Test func aFrozenProcessCanBeEnded() async throws {
    let trials = SystemTrials(program: URL(filePath: "/bin/cat"))
    let (ends, end) = AsyncStream.makeStream(of: Void.self)
    let frozen = try #require(trials.start(Self.nowhere) { if $0 == nil { end.finish() } })
    frozen.kill()
    for await _ in ends {}
    frozen.kill()
  }

  @Test func anAnswerToSomebodyWhoIsGoneIsHarmless() async throws {
    let trials = SystemTrials(program: URL(filePath: "/usr/bin/true"))
    let (ends, end) = AsyncStream.makeStream(of: Void.self)
    let running = try #require(trials.start(Self.nowhere) { if $0 == nil { end.finish() } })
    for await _ in ends {}
    running.answer(.keep)
    running.answer(.goBack)
  }

  @Test func saysWhenThereIsNoProgram() {
    let trials = SystemTrials(program: URL(filePath: "/nowhere/glowknob"))
    #expect(trials.start(Self.nowhere) { _ in } == nil)
  }

  private func answer(to bytes: String?, closes: Bool = true) throws -> TrialAnswer {
    let pipe = Pipe()
    if let bytes { try pipe.fileHandleForWriting.write(contentsOf: Data(bytes.utf8)) }
    if closes { try pipe.fileHandleForWriting.close() }
    let machine = SystemTrialMachine(input: pipe.fileHandleForReading.fileDescriptor)
    return withExtendedLifetime(pipe) { machine.answer(within: 1) }
  }

  @Test func onlyTheWholeWordKeeps() throws {
    #expect(try answer(to: "keep\n") == .keep)
    #expect(try answer(to: "keep\n", closes: false) == .keep)
    for other in ["keep", "keeper\n", "\n", "Keep\n", String(repeating: "keep", count: 100)] {
      #expect(try answer(to: other) == .goBack)
    }
    #expect(try answer(to: nil) == .goBack)
  }

  @Test func silenceEnds() throws {
    let start = ContinuousClock.now
    #expect(try answer(to: nil, closes: false) == .silence)
    #expect(try answer(to: "kee", closes: false) == .silence)
    #expect(ContinuousClock.now - start >= .seconds(2))
  }
}
