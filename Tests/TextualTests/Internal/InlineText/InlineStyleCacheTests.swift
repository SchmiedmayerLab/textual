import ConcurrencyExtras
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
    let counter = CountingProperty()
    let style = InlineStyle().code(counter)

    _ = cache.output(for: code, style: style, environment: TextEnvironmentValues())
    _ = cache.output(for: code, style: style, environment: TextEnvironmentValues())
    #expect(counter.applyCount.value == 1)

    _ = cache.output(for: code + code, style: style, environment: TextEnvironmentValues())
    #expect(counter.applyCount.value == 2)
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

/// Counts how often a style applies it, without changing any attributes.
private struct CountingProperty: TextProperty {
  let applyCount = LockIsolated(0)

  func apply(in attributes: inout AttributeContainer, environment: TextEnvironmentValues) {
    applyCount.withValue { $0 += 1 }
  }

  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.applyCount === rhs.applyCount
  }

  func hash(into hasher: inout Hasher) {
    hasher.combine(ObjectIdentifier(applyCount))
  }
}
