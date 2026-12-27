#if TEXTUAL_ENABLE_TEXT_SELECTION && os(macOS)
  import AppKit
  import SwiftUI
  import Testing

  @testable import Textual

  /// Shows selectable text in a window and looks for the highlight in the rendered pixels.
  @MainActor
  @Suite(.serialized)
  struct TextSelectionHighlightTests {
    /// SwiftUI draws the glyphs of all but the first with extra room around the text.
    nonisolated static let texts = [
      "Plain words", "Some *italic* words", "Accents: Ẩ Å", "\u{2067}مرحبا\u{2069} words",
    ]

    @Test(arguments: texts) func highlightCoversTheSelectedText(markdown: String) async throws {
      let host = try await SelectionHost.lazyStack(markdown: markdown)
      try host.selectAll()

      let highlight = try await host.highlight()
      #expect(highlight.origin == .zero)
      #expect(abs(highlight.height - (try host.lineHeight)) <= 1)
    }

    @Test(arguments: texts) func highlightStaysWhenTheWindowIsResized(markdown: String) async throws
    {
      let host = try await SelectionHost.lazyStack(markdown: markdown)
      try host.selectAll()
      let highlight = try await host.highlight()

      for width in [390, 301, 420] {
        try await host.resize(toWidth: CGFloat(width))
        #expect(try await host.highlight() == highlight, "at a width of \(width)")
      }
    }

    @Test func textCanBeSelectedAfterTheWindowWasResized() async throws {
      let host = try await SelectionHost.lazyStack(markdown: "Plain words")
      try await host.resize(toWidth: 390)
      try host.selectAll()

      #expect(try await host.highlight().origin == .zero)
    }

    @Test func highlightFollowsTheTextWhenItWraps() async throws {
      let host = try await SelectionHost.lazyStack(
        markdown: "Words that need a second line once the window is narrow"
      )
      try host.selectAll()
      let oneLine = try await host.highlight()

      try await host.resize(toWidth: 200)
      _ = try await host.highlight { $0.width < 200 && $0.height >= oneLine.height * 2 - 1 }
    }
  }

  extension SelectionHost {
    /// Three copies of a text in a lazy stack; the first one is the host's text.
    fileprivate static func lazyStack(markdown: String) async throws -> SelectionHost {
      try await SelectionHost {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 20) {
            ForEach(0..<3, id: \.self) { _ in
              StructuredText(markdown: markdown)
            }
          }
        }
      }
    }
  }
#endif
