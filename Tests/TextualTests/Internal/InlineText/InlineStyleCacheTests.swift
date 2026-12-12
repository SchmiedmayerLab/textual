import SwiftUI
import Testing

@testable import Textual

@MainActor
struct InlineStyleCacheTests {
  private var code: AttributedString {
    var code = AttributedString("let x = 1")
    code.inlinePresentationIntent = .code
    return code
  }

  @Test func stylesOnTheFirstRead() {
    let cache = InlineStyleCache()
    let output = cache.output(
      for: code,
      style: InlineStyle().code(.fontScale(0.8)),
      environment: TextEnvironmentValues()
    )
    #expect(output != code)
  }

  @Test func reusesTheOutputForTheSameInputs() {
    let cache = InlineStyleCache()
    let style = InlineStyle().code(.fontScale(0.8))
    let first = cache.output(for: code, style: style, environment: TextEnvironmentValues())
    let second = cache.output(for: code, style: style, environment: TextEnvironmentValues())
    #expect(first == second)
  }

  @Test func restylesWhenTheStyleChanges() {
    let cache = InlineStyleCache()
    let small = cache.output(
      for: code,
      style: InlineStyle().code(.fontScale(0.8)),
      environment: TextEnvironmentValues()
    )
    let large = cache.output(
      for: code,
      style: InlineStyle().code(.fontScale(1.2)),
      environment: TextEnvironmentValues()
    )
    #expect(small != large)
  }
}
