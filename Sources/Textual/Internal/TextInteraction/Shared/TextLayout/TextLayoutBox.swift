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
  // fragment's box, and records where the fragment sits in each selection container around it, so a container
  // nested in another one and the outer one both place it correctly. The boxes reach `TextSelectionInteraction`
  // through `TextLayoutBoxKey`, a preference that changes only when fragments come or go. When a box's layout or
  // origins change, it tells the selection models that read it, which rebuild their layout collections.
  //
  // SwiftUI draws nothing for a fragment that is too large to draw through a text renderer, such as a long code
  // block. Such a fragment draws without one and reads its layout from `Text.LayoutKey`, paying for a layout on
  // every scrolled frame.

  /// The latest layout a fragment drew, and the fragment's origin in each selection container around it.
  final class TextLayoutBox: @unchecked Sendable, Equatable {
    private let lock = NSLock()
    private var drawnLayout: Text.Layout?
    private var drawnOrigins: [TextSelectionContainerID: CGPoint] = [:]

    /// The selection models that read this box.
    private var observers: [WeakObserver] = []

    /// The layout and the fragment's origin in `container`, once the fragment has been drawn and placed.
    func layout(in container: TextSelectionContainerID) -> (layout: Text.Layout, origin: CGPoint)? {
      lock.withLock {
        guard let drawnLayout, let origin = drawnOrigins[container] else {
          return nil
        }
        return (drawnLayout, origin)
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
        notifyObservers()
      }
    }

    func setOrigins(_ origins: [TextSelectionContainerID: CGPoint]) {
      let changed = lock.withLock {
        guard drawnOrigins != origins else { return false }
        drawnOrigins = origins
        return true
      }
      if changed {
        notifyObservers()
      }
    }

    func addObserver(_ observer: any TextLayoutBoxObserver) {
      lock.withLock {
        observers.removeAll { $0.value == nil }
        if !observers.contains(where: { $0.value === observer }) {
          observers.append(WeakObserver(value: observer))
        }
      }
    }

    private func notifyObservers() {
      // Never call into a model while SwiftUI draws or updates the view graph.
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          for observer in self.lock.withLock({ self.observers }) {
            observer.value?.layoutBoxDidChange()
          }
        }
      }
    }

    static func == (lhs: TextLayoutBox, rhs: TextLayoutBox) -> Bool {
      lhs === rhs
    }

    private struct WeakObserver {
      weak var value: (any TextLayoutBoxObserver)?
    }
  }

  protocol TextLayoutBoxObserver: AnyObject {
    @MainActor func layoutBoxDidChange()
  }

  /// The boxes of the fragments below a view, in drawing order.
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
    @Environment(\.textSelectionContainers) private var containers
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
        for: [CGPoint].self,
        of: { proxy in containers.map { proxy.frame(in: .named($0)).origin } }
      ) { origins in
        // SwiftUI draws the text on whole pixels, which the frame does not report.
        func pixelAligned(_ value: CGFloat) -> CGFloat {
          (value * displayScale + 0.5).rounded(.down) / displayScale
        }
        let alignedOrigins = origins.map { CGPoint(x: pixelAligned($0.x), y: pixelAligned($0.y)) }
        box.setOrigins(Dictionary(zip(containers, alignedOrigins), uniquingKeysWith: { $1 }))
      }
      .preference(key: TextLayoutBoxKey.self, value: [box])
    }
  }

  /// Identifies a selection container: the coordinate space its fragments' origins are measured in.
  struct TextSelectionContainerID: Hashable, Sendable {
    private let id = UUID()
  }

  extension EnvironmentValues {
    /// The selection containers around a view, outermost first.
    @Entry var textSelectionContainers: [TextSelectionContainerID] = []
  }
#endif
