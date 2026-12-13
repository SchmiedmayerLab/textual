#if TEXTUAL_ENABLE_TEXT_SELECTION
  import SwiftUI

  // MARK: - Overview
  //
  // `TextLayoutBox` carries a fragment's `Text.Layout` to the selection system without `Text.LayoutKey`.
  //
  // `Text.LayoutKey` anchors each layout to the window, so inside a scroll view its value changes on every
  // scrolled frame, and SwiftUI lays out every fragment on screen again to publish it. A text renderer sees a
  // fragment's layout only when SwiftUI draws the fragment, which scrolling does not do.
  //
  // While selection is enabled, each fragment draws through `TextLayoutCapture`, which keeps the layout in the
  // fragment's box, and records where the fragment sits in its selection container. The boxes reach
  // `TextSelectionInteraction` through `TextLayoutBoxKey`, a preference that changes only when fragments come or
  // go. When a box's layout or origin changes, it tells the selection model, which rebuilds its layout collection.
  //
  // SwiftUI draws nothing for a fragment that is too large to draw through a text renderer, such as a long code
  // block. Such a fragment draws without one and reads its layout from `Text.LayoutKey`, paying for a layout on
  // every scrolled frame.

  /// The latest layout a fragment drew, and the fragment's origin in its selection container.
  final class TextLayoutBox: @unchecked Sendable, Equatable {
    private let lock = NSLock()
    private var drawnLayout: Text.Layout?
    private var drawnOrigin: CGPoint?

    /// The selection model that reads this box. Only the main thread touches it.
    weak var observer: (any TextLayoutBoxObserver)?

    /// The layout and origin, once the fragment has been drawn and placed.
    var layout: (layout: Text.Layout, origin: CGPoint)? {
      lock.withLock {
        guard let drawnLayout, let drawnOrigin else {
          return nil
        }
        return (drawnLayout, drawnOrigin)
      }
    }

    /// Records a drawn layout. The renderer may call this off the main thread.
    func setLayout(_ layout: Text.Layout) {
      let changed = lock.withLock {
        guard drawnLayout != layout else { return false }
        drawnLayout = layout
        return true
      }
      if changed {
        notifyObserver()
      }
    }

    func setOrigin(_ origin: CGPoint) {
      let changed = lock.withLock {
        guard drawnOrigin != origin else { return false }
        drawnOrigin = origin
        return true
      }
      if changed {
        notifyObserver()
      }
    }

    private func notifyObserver() {
      // Never call into the model while SwiftUI draws or updates the view graph.
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          self.observer?.layoutBoxDidChange()
        }
      }
    }

    static func == (lhs: TextLayoutBox, rhs: TextLayoutBox) -> Bool {
      lhs === rhs
    }
  }

  protocol TextLayoutBoxObserver: AnyObject {
    @MainActor func layoutBoxDidChange()
  }

  /// The boxes of the fragments below a view, up to the nearest selection interaction, in drawing order.
  struct TextLayoutBoxKey: PreferenceKey {
    static let defaultValue: [TextLayoutBox] = []

    static func reduce(value: inout [TextLayoutBox], nextValue: () -> [TextLayoutBox]) {
      value.append(contentsOf: nextValue())
    }
  }

  /// Draws a fragment unchanged and keeps the layout it drew.
  struct TextLayoutCapture: TextRenderer {
    let box: TextLayoutBox

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
      box.setLayout(layout)
      for line in layout {
        context.draw(line)
      }
    }
  }

  /// Publishes a fragment's layout and origin to the selection system through a ``TextLayoutBox``.
  struct TextLayoutPublisher: ViewModifier {
    /// The longest side, in pixels, of a fragment that SwiftUI still draws through a text renderer.
    ///
    /// SwiftUI leaves a fragment drawn through a text renderer blank when a side is longer than this. In
    /// Simulator, text 8,147 pixels tall draws and text 8,201 pixels tall does not.
    private static let maximumRenderedLength: CGFloat = 8192

    @Environment(\.displayScale) private var displayScale
    @State private var box = TextLayoutBox()
    @State private var isTooLargeToRender = false

    func body(content: Content) -> some View {
      let displayScale = displayScale
      Group {
        if isTooLargeToRender {
          // Without a renderer, the layout comes from `Text.LayoutKey`, at the cost of a layout on every scrolled
          // frame. Only fragments this large pay it.
          content.onPreferenceChange(Text.LayoutKey.self) { [box] value in
            if let layout = value.first?.layout {
              box.setLayout(layout)
            }
          }
        } else {
          content.textRenderer(TextLayoutCapture(box: box))
        }
      }
      .onGeometryChange(
        for: Bool.self,
        of: { max($0.size.width, $0.size.height) * displayScale > Self.maximumRenderedLength }
      ) { isTooLarge in
        isTooLargeToRender = isTooLarge
      }
      .onGeometryChange(
        for: CGPoint.self,
        of: { $0.frame(in: .textSelectionContainer).origin }
      ) { origin in
        // SwiftUI draws the text on whole pixels, which the frame does not report.
        func pixelAligned(_ value: CGFloat) -> CGFloat {
          (value * displayScale + 0.5).rounded(.down) / displayScale
        }
        box.setOrigin(CGPoint(x: pixelAligned(origin.x), y: pixelAligned(origin.y)))
      }
      .preference(key: TextLayoutBoxKey.self, value: [box])
    }
  }

  extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    /// The space of the nearest view with a text selection interaction, where its layouts are placed.
    static var textSelectionContainer: NamedCoordinateSpace {
      .named("textSelectionContainer")
    }
  }
#endif
