#if os(iOS) && !targetEnvironment(macCatalyst)
  import SwiftUI
  import Testing
  import SnapshotTesting

  import Textual

  @MainActor
  struct TextLayoutCollectionTests {
    @Test func simpleInlineTextLayout() {
      let view = InlineText(markdown: "Hello world!")
        .padding(.horizontal)

      assertSnapshot(of: view, as: .textLayoutCollection())
    }

    @Test func multilineInlineTextLayout() {
      let view = InlineText(markdown: "Hello\nworld!")
        .padding(.horizontal)

      assertSnapshot(of: view, as: .textLayoutCollection())
    }

    @Test func multilineWithNewlinesInlineTextLayout() {
      let view = InlineText(markdown: "Hello\n\nworld!")
        .padding(.horizontal)

      assertSnapshot(of: view, as: .textLayoutCollection())
    }

    @Test func twoParagraphsBidiStructuredTextLayout() {
      let view = StructuredText(
        markdown: """
          This is a **sample** paragraph with a [link](https://example.com) and \u{2067}مرحبا\u{2069}.

          Another *sample* paragraph with `code` and \u{2067}كيف حالك؟\u{2069}.
          """
      ).padding()

      assertSnapshot(of: view, as: .textLayoutCollection())
    }

    @Test func nestedSelectionContainerFragmentIsPlacedInTheOuterOne() {
      // The paragraph's `InlineText` is a selection container of its own; the outer collection still places
      // "Inner" where it is in the outer container, 40 points in from "Outer".
      let view = StructuredText(markdown: "Outer")
        .textual.paragraphStyle(NestedInlineTextParagraphStyle())
        .padding(.horizontal)

      assertSnapshot(of: view, as: .textLayoutCollection())
    }
  }

  private struct NestedInlineTextParagraphStyle: StructuredText.ParagraphStyle {
    func makeBody(configuration: Configuration) -> some View {
      VStack(alignment: .leading) {
        configuration.label
        InlineText(markdown: "Inner")
          .padding(.leading, 40)
      }
    }
  }
#endif
