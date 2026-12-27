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
      let host = try await Host(markdown: markdown)
      host.selectFirstText()

      let highlight = try await host.highlight()
      #expect(highlight.origin == .zero)
      #expect(abs(highlight.height - host.lineHeight) <= 1)
    }

    @Test(arguments: texts) func highlightStaysWhenTheWindowIsResized(markdown: String) async throws
    {
      let host = try await Host(markdown: markdown)
      host.selectFirstText()
      let highlight = try await host.highlight()

      for width in [390, 301, 420] {
        try await host.resize(toWidth: CGFloat(width))
        #expect(try await host.highlight() == highlight, "at a width of \(width)")
      }
    }

    @Test func textCanBeSelectedAfterTheWindowWasResized() async throws {
      let host = try await Host(markdown: "Plain words")
      try await host.resize(toWidth: 390)
      host.selectFirstText()

      #expect(try await host.highlight().origin == .zero)
    }

    @Test func highlightFollowsTheTextWhenItWraps() async throws {
      let host = try await Host(markdown: "Words that need a second line once the window is narrow")
      host.selectFirstText()
      let oneLine = try await host.highlight()

      try await host.resize(toWidth: 200)
      _ = try await host.highlight { $0.width < 200 && $0.height >= oneLine.height * 2 - 1 }
    }
  }

  /// A window with three copies of a text in a lazy stack.
  @MainActor
  private final class Host {
    private struct HighlightNotFound: Error {
      let found: CGRect?
    }

    private let window: NSWindow
    private let view: NSView

    init(markdown: String) async throws {
      let content = ScrollView {
        LazyVStack(alignment: .leading, spacing: 20) {
          ForEach(0..<3, id: \.self) { _ in
            StructuredText(markdown: markdown)
          }
        }
      }
      .textual.textSelection(.enabled)

      view = NSHostingView(rootView: content)
      window = NSWindow(
        contentRect: CGRect(x: 0, y: 0, width: 420, height: 200), styleMask: .borderless,
        backing: .buffered, defer: false
      )
      window.isReleasedWhenClosed = false
      window.contentView = view
      window.orderFrontRegardless()
      try await settle()
    }

    isolated deinit {
      window.close()
    }

    var lineHeight: CGFloat {
      model.map { $0.caretRect(for: $0.startPosition).height } ?? 0
    }

    func selectFirstText() {
      guard let model else { return }
      model.selectedRange = TextRange(start: model.startPosition, end: model.endPosition)
    }

    func resize(toWidth width: CGFloat) async throws {
      window.setContentSize(CGSize(width: width, height: 200))
      try await settle()
    }

    /// The highlighted area in points from the top left, once there is one that meets the condition.
    func highlight(where condition: (CGRect) -> Bool = { _ in true }) async throws -> CGRect {
      var found: CGRect?
      for _ in 0..<40 {
        found = try highlightedArea()
        if let found, condition(found) {
          return found
        }
        try await Task.sleep(for: .milliseconds(25))
      }
      throw HighlightNotFound(found: found)
    }

    private var model: TextSelectionModel? {
      func interactionViews(in view: NSView) -> [NSTextInteractionView] {
        view.subviews.flatMap(interactionViews)
          + [view as? NSTextInteractionView].compactMap(\.self)
      }
      return interactionViews(in: view)
        .min { $0.convert(CGPoint.zero, to: view).y < $1.convert(CGPoint.zero, to: view).y }?
        .model
    }

    private func settle() async throws {
      try await Task.sleep(for: .milliseconds(150))
    }

    private func highlightedArea() throws -> CGRect? {
      let image = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
      view.cacheDisplay(in: view.bounds, to: image)

      // The view renders without a background, and its small text never gets fully opaque.
      let scale = CGFloat(image.pixelsWide) / image.size.width
      var area = CGRect.null
      for y in 0..<image.pixelsHigh {
        for x in 0..<image.pixelsWide where (image.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.99
        {
          area = area.union(CGRect(x: x, y: y, width: 1, height: 1))
        }
      }
      return area.isNull
        ? nil : area.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
    }
  }
#endif
