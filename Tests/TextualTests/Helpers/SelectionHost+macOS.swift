#if TEXTUAL_ENABLE_TEXT_SELECTION && os(macOS)
  import AppKit
  import SwiftUI
  import Testing

  @testable import Textual

  /// Shows views with selectable text in a window, and works with the topmost text.
  @MainActor
  final class SelectionHost {
    struct TimedOut: Error {
      let expected: String
      let found: String
    }

    private let window: NSWindow
    private let view: NSView

    init(@ViewBuilder content: () -> some View) async throws {
      view = NSHostingView(rootView: content().textual.textSelection(.enabled))
      window = NSWindow(
        contentRect: CGRect(x: 0, y: 0, width: 420, height: 200), styleMask: .borderless,
        backing: .buffered, defer: false
      )
      window.isReleasedWhenClosed = false
      window.contentView = view
      window.orderFrontRegardless()
      try await wait(for: "text", found: { "none" }, until: { topmostModel?.hasText == true })
    }

    isolated deinit {
      window.close()
    }

    /// The selection model of the topmost text.
    var model: TextSelectionModel {
      get throws { try #require(topmostModel) }
    }

    private var topmostModel: TextSelectionModel? {
      func interactionViews(in view: NSView) -> [NSTextInteractionView] {
        view.subviews.flatMap(interactionViews)
          + [view as? NSTextInteractionView].compactMap(\.self)
      }
      return interactionViews(in: view)
        .min { $0.convert(CGPoint.zero, to: view).y < $1.convert(CGPoint.zero, to: view).y }?
        .model
    }

    var lineHeight: CGFloat {
      get throws {
        let model = try model
        return model.caretRect(for: model.startPosition).height
      }
    }

    var selectedText: String? {
      get throws {
        let model = try model
        return model.selectedRange.map(model.text(in:))
      }
    }

    func selectAll() throws {
      let model = try model
      model.selectedRange = TextRange(start: model.startPosition, end: model.endPosition)
    }

    func select(prefixOfLength length: Int) throws {
      let model = try model
      let end = try #require(model.position(from: model.startPosition, offset: length))
      model.selectedRange = TextRange(start: model.startPosition, end: end)
    }

    func resize(toWidth width: CGFloat) async throws {
      window.setContentSize(CGSize(width: width, height: 200))
      try await settle()
    }

    /// Lets SwiftUI finish the updates it has started.
    func settle() async throws {
      for _ in 0..<10 {
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(16))
      }
    }

    /// The highlighted area in points from the top left, once there is one that meets the condition.
    func highlight(where condition: (CGRect) -> Bool = { _ in true }) async throws -> CGRect {
      var area: CGRect?
      try await wait(for: "highlight", found: { "\(String(describing: area))" }) {
        area = try highlightedArea()
        return area.map(condition) ?? false
      }
      return try #require(area)
    }

    private func wait(
      for expected: String, found: () -> String, until condition: () throws -> Bool
    ) async throws {
      let deadline = ContinuousClock.now + .seconds(10)
      while try !condition() {
        guard ContinuousClock.now < deadline else {
          throw TimedOut(expected: expected, found: found())
        }
        view.layoutSubtreeIfNeeded()
        view.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(16))
      }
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
      return area.isNull ? nil : area.applying(CGAffineTransform(scaleX: 1 / scale, y: 1 / scale))
    }
  }
#endif
