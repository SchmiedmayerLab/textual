#if TEXTUAL_ENABLE_TEXT_SELECTION && os(macOS)
  import SwiftUI
  import Testing

  @testable import Textual

  /// Changes text on screen and checks that the selection keeps up with it.
  @MainActor
  @Suite(.serialized)
  struct TextSelectionUpdateTests {
    @Observable
    fileprivate final class Content {
      var markdown = ""
      var truncationMode = Text.TruncationMode.tail
    }

    @Test func selectionSurvivesReplacingAnotherFragment() async throws {
      let content = Content()
      content.markdown = "Stable\n\n# One"
      let host = try await SelectionHost { Document(content: content) }
      try host.select(prefixOfLength: 6)

      // A heading gets a new identity with its text, so SwiftUI replaces its fragment.
      content.markdown = "Stable\n\n# Another"
      try await host.settle()
      #expect(try host.selectedText == "Stable")

      let model = try host.model
      #expect(
        model.text(in: TextRange(start: model.startPosition, end: model.endPosition)).hasSuffix(
          "Another"))
    }

    @Test func clearedTextIsNoLongerSelectable() async throws {
      let content = Content()
      content.markdown = "[secret](https://example.com)"
      let host = try await SelectionHost { InlineText(content: content) }

      content.markdown = ""
      try await host.settle()
      #expect(try !host.model.hasText)
    }

    @Test func linksFollowTheTruncationMode() async throws {
      let content = Content()
      content.markdown = "[aaaaaaaaaaaa](https://a.example)[bbbbbbbbbbbb](https://b.example)"
      let host = try await SelectionHost {
        InlineText(content: content)
          .font(.system(size: 13).monospaced())
          .lineLimit(1)
          .frame(width: 66)
      }
      let point = CGPoint(x: 30, y: 8)
      #expect(try host.model.url(for: point)?.host() == "a.example")

      content.truncationMode = .head
      try await host.settle()
      #expect(try host.model.url(for: point)?.host() == "b.example")
    }

    @Test func anAppsRendererDoesNotChangeWhatIsSelectable() async throws {
      let content = Content()
      content.markdown = (0..<8).map { "line \($0)" }.joined(separator: "  \n")
      let host = try await SelectionHost {
        InlineText(content: content).textRenderer(HeightLimitingRenderer(height: 50))
      }
      try host.selectAll()
      #expect(try host.selectedText?.contains("line 7") == true)
    }

    @Test func aTextAtTheSizeLimitSettles() async throws {
      let content = Content()
      content.markdown = (0..<600).map { "line \($0)" }.joined(separator: "  \n")
      let counter = HeightLimitingRenderer.Counter()
      let host = try await SelectionHost {
        ScrollView {
          InlineText(content: content)
            .textRenderer(HeightLimitingRenderer(height: 1000, counter: counter))
        }
      }
      try await host.settle()

      // The fragment changes how it draws once. It used to do so until SwiftUI stopped it.
      #expect(counter.layoutCount < 60)
    }
  }

  private struct Document: View {
    let content: TextSelectionUpdateTests.Content

    var body: some View {
      StructuredText(markdown: content.markdown)
    }
  }

  private struct InlineText: View {
    let content: TextSelectionUpdateTests.Content

    var body: some View {
      Textual.InlineText(markdown: content.markdown)
        .truncationMode(content.truncationMode)
    }
  }

  /// A renderer as an app could set it around a text: it gives the text another size.
  private struct HeightLimitingRenderer: TextRenderer {
    final class Counter: @unchecked Sendable {
      var layoutCount = 0
    }

    let height: CGFloat
    var counter = Counter()

    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
      counter.layoutCount += 1
      let size = text.sizeThatFits(proposal)
      return CGSize(width: size.width, height: min(size.height, height))
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
      for line in layout {
        context.draw(line)
      }
    }
  }
#endif
