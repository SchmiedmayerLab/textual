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
      var displayScale: CGFloat = 2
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

    @Test(arguments: ["\u{200B}", "&nbsp;"]) func textWithoutWidthDoesNotHoldUpOtherText(
      paragraph: String
    ) async throws {
      let content = Content()
      content.markdown = "Stable\n\n\(paragraph)"
      let host = try await SelectionHost { Document(content: content) }
      try host.select(prefixOfLength: 6)

      content.markdown = "Change\n\n\(paragraph)"
      try await host.settle()
      #expect(try host.selectedText == "Change")
    }

    /// Losing its links gives a fragment's inner views a new identity, but not the box that holds its layout.
    @Test(
      arguments: [
        "secret", "[secret](https://example.com)", "a [secret](https://example.com) *b*",
      ],
      ["", "\u{200B}"])
    func clearedTextIsNoLongerSelectable(before: String, after: String) async throws {
      let content = Content()
      content.markdown = before
      let host = try await SelectionHost { InlineText(content: content) }

      content.markdown = after
      try await host.settle()
      let model = try host.model
      let text = model.text(in: TextRange(start: model.startPosition, end: model.endPosition))
      #expect(!text.contains("secret"))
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
      content.markdown = lines(8)
      let host = try await SelectionHost {
        InlineText(content: content).textRenderer(HeightLimitingRenderer(height: 50))
      }
      try host.selectAll()
      #expect(try host.selectedText?.contains("line 7") == true)
    }

    @Test func aTextAtTheSizeLimitSettles() async throws {
      let content = Content()
      content.markdown = lines(600)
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

  extension TextSelectionUpdateTests {
    /// Which renderer applies shows in what is selectable: the app's makes the text too small for its last line.
    @Test func aShortTextAfterATooLargeOneDrawsLikeAnyOther() async throws {
      let content = Content()
      content.markdown = lines(600)
      let host = try await SelectionHost {
        ScrollView {
          InlineText(content: content).textRenderer(HeightLimitingRenderer(height: 50))
        }
      }

      content.markdown = lines(8)
      try await host.settle()
      try host.selectAll()
      #expect(try host.selectedText?.contains("line 7") == true)
    }

    /// SwiftUI rounds a text's width up to whole pixels, so only some texts keep their size at another scale.
    @Test(arguments: ["line", "a line", "one line", "every line"])
    func theSizeLimitFollowsTheDisplayScale(prefix: String) async throws {
      let content = Content()
      content.markdown = (0..<300).map { "\(prefix) \($0)" }.joined(separator: "  \n")
      content.displayScale = 1
      let host = try await SelectionHost {
        ScrollView {
          InlineText(content: content).textRenderer(HeightLimitingRenderer(height: 1000))
        }
      }
      try host.selectAll()
      #expect(try host.selectedText?.contains("line 299") == true)

      content.displayScale = 2
      try await host.settle()
      try host.selectAll()
      #expect(try host.selectedText?.contains("line 299") == false)
    }

    private func lines(_ count: Int) -> String {
      (0..<count).map { "line \($0)" }.joined(separator: "  \n")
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
        .environment(\.displayScale, content.displayScale)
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
