import Testing

@testable import Glowknob

@Test func greetsByName() {
  #expect(greet("world") == "hello, world")
}
