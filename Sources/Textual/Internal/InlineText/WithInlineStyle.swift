import SwiftUI

// MARK: - Overview
//
// `WithInlineStyle` applies an `InlineStyle` to an `AttributedString` before it reaches the
// rendering pipeline.
//
// The input `AttributedString` is expected to carry inline semantics using standard Foundation
// attributes:
// - `inlinePresentationIntent` identifies spans like code, emphasis, strong, and strikethrough.
// - `link` identifies URLs.
//
// The view reads `InlineStyle` and `TextEnvironmentValues` from the environment, then produces a
// styled copy of the attributed string by merging attributes into each matching span.
//
// Styling is derived in `body` and recomputed only when the input, style, or environment snapshot
// changes.

struct WithInlineStyle<Content: View>: View {
  @Environment(\.inlineStyle) private var style
  @Environment(\.textEnvironment) private var environment

  @State private var cache = InlineStyleCache()

  private let input: AttributedString
  private let content: (AttributedString) -> Content

  init(
    _ input: AttributedString,
    @ViewBuilder content: @escaping (AttributedString) -> Content
  ) {
    self.input = input
    self.content = content
  }

  var body: some View {
    content(cache.output(for: input, style: style, environment: environment))
  }
}

/// Memoizes the styled copy of an attributed string so `WithInlineStyle` can derive it directly in
/// `body`, instead of seeding `@State` from appear events that a lazily materialized view may never
/// receive.
@MainActor
final class InlineStyleCache {
  private var key: Tuple<AttributedString, InlineStyle, TextEnvironmentValues>?
  private var output = AttributedString()

  func output(
    for input: AttributedString,
    style: InlineStyle,
    environment: TextEnvironmentValues
  ) -> AttributedString {
    let key = Tuple(input, style, environment)
    if key != self.key {
      self.key = key
      self.output = Self.resolve(attributedString: input, style: style, in: environment)
    }
    return output
  }

  private static func resolve(
    attributedString: AttributedString,
    style: InlineStyle,
    in environment: TextEnvironmentValues
  ) -> AttributedString {
    var output = attributedString

    for run in attributedString.runs {
      var attributes = AttributeContainer()

      if let intent = run.inlinePresentationIntent {
        if intent.contains(.code) {
          style.code.apply(in: &attributes, environment: environment)
        }

        if intent.contains(.emphasized) {
          style.emphasis.apply(in: &attributes, environment: environment)
        }

        if intent.contains(.stronglyEmphasized) {
          style.strong.apply(in: &attributes, environment: environment)
        }

        if intent.contains(.strikethrough) {
          style.strikethrough.apply(in: &attributes, environment: environment)
        }
      }

      if run.link != nil {
        style.link.apply(in: &attributes, environment: environment)
      }

      output[run.range].mergeAttributes(attributes, mergePolicy: .keepNew)
    }

    return output
  }
}
