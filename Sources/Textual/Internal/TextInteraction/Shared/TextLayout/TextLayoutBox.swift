#if TEXTUAL_ENABLE_TEXT_SELECTION
  import SwiftUI

  // MARK: - Overview
  //
  // `TextLayoutBox` carries a fragment's `Text.Layout` to the selection system.
  //
  // `Text.LayoutKey` anchors each layout to the window, so inside a scroll view its value changes on every
  // scrolled frame, and SwiftUI lays out every fragment on screen again for as long as something reads it.
  // `TextLayoutReader` therefore reads it from a hidden copy of the text, which exists only until the layout for
  // the current text and size has arrived in the fragment's box.
  //
  // The fragment itself draws through `TextDrawing`, a text renderer that changes nothing about the text but makes
  // SwiftUI draw it with far less memory and less work per scrolled frame. The layout a renderer gets is no
  // substitute for the copy's: for text whose glyphs can reach past their lines, such as italics or emoji, SwiftUI
  // shifts it by the room it reserves for them.
  //
  // The fragment also records where it sits in each selection container around it, so a container nested in
  // another one and the outer one both place it correctly. The boxes reach `TextSelectionInteraction` through
  // `TextLayoutBoxKey`, a preference that changes only when fragments come or go. When a box's layout or origins
  // change, it tells the selection models that read it, which rebuild their layout collections.

  /// A fragment's current layout, and the fragment's origin in each selection container around it.
  ///
  /// Only the main thread touches a box. It is `Sendable` because preference values have to be.
  final class TextLayoutBox: @unchecked Sendable, Equatable {
    private(set) var layout: Text.Layout?

    /// Whether the fragment has a layout or is known to need none. A fragment that was just added has not.
    private(set) var isMeasured = false

    private var origins: [TextSelectionContainerID: CGPoint] = [:]

    /// The selection models that read this box.
    private var observers: [WeakObserver] = []

    /// The layout and the fragment's origin in `container`, once the fragment has been laid out and placed.
    func layout(in container: TextSelectionContainerID) -> (layout: Text.Layout, origin: CGPoint)? {
      guard let layout, let origin = origins[container] else {
        return nil
      }
      return (layout, origin)
    }

    func setLayout(_ layout: Text.Layout) {
      guard layout != self.layout else { return }
      self.layout = layout
      isMeasured = true
      notifyObservers()
    }

    /// Records that the fragment has no width, so there is nothing to lay out.
    func setHasNoWidth() {
      guard !isMeasured || layout != nil else { return }
      layout = nil
      isMeasured = true
      notifyObservers()
    }

    func setOrigins(_ origins: [TextSelectionContainerID: CGPoint]) {
      guard origins != self.origins else { return }
      self.origins = origins
      notifyObservers()
    }

    func addObserver(_ observer: any TextLayoutBoxObserver) {
      observers.removeAll { $0.value == nil }
      if !observers.contains(where: { $0.value === observer }) {
        observers.append(WeakObserver(value: observer))
      }
    }

    private func notifyObservers() {
      // Never call into a model while SwiftUI updates the view graph.
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          for observer in self.observers {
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

  /// Publishes a fragment's layout and origins to the selection system through its ``TextLayoutBox``.
  struct TextLayoutPublisher: ViewModifier {
    /// The longest side, in pixels, of a fragment that draws through a text renderer.
    ///
    /// SwiftUI draws such a fragment into one texture and leaves it blank if the GPU has none that large. The
    /// limit is 8,192 pixels in Simulator and 16,384 on an M5 Mac. This leaves room for what SwiftUI adds around
    /// the text.
    private static let maximumRenderedLength: CGFloat = 8000

    private struct Geometry: Equatable {
      let size: CGSize
      let origins: [CGPoint]
      let displayScale: CGFloat
    }

    @Environment(\.displayScale) private var displayScale
    @Environment(\.textSelectionContainers) private var containers
    @State private var size = CGSize.zero
    /// The text that was too large to draw through a renderer, if the fragment draws without one.
    ///
    /// The size alone cannot tell when the fragment may use one again: without `TextDrawing`, a renderer that the
    /// app set around the text applies and can make it smaller. The fragment would switch back and forth.
    @State private var oversizedText: Text?

    let text: Text
    let box: TextLayoutBox

    func body(content: Content) -> some View {
      Group {
        if oversizedText != nil {
          content
        } else {
          content
            .textRenderer(TextDrawing())
            // SwiftUI runs a renderer again whenever the text's position changes. In a lazy stack that follows a
            // growing row, that is every text on screen, for every change.
            .geometryGroup()
        }
      }
      .background(alignment: .topLeading) {
        // The copy draws nothing, but a renderer that the app set around the text could give it another size.
        if oversizedText != nil {
          TextLayoutReader(text: text, size: size, box: box)
        } else {
          TextLayoutReader(text: text, size: size, box: box)
            .textRenderer(TextDrawing())
        }
      }
      .onGeometryChange(
        for: Geometry.self,
        of: { [containers, displayScale] proxy in
          Geometry(
            size: proxy.size,
            origins: containers.map { proxy.frame(in: .named($0)).origin },
            displayScale: displayScale
          )
        }
      ) { geometry in
        size = geometry.size
        if size.width == 0 {
          box.setHasNoWidth()
        }
        updateOversizedText(size: geometry.size, displayScale: geometry.displayScale)
        let origins = geometry.origins.map { $0.pixelAligned(displayScale: geometry.displayScale) }
        box.setOrigins(Dictionary(zip(containers, origins), uniquingKeysWith: { $1 }))
      }
      .onChange(of: text) {
        updateOversizedText(size: size, displayScale: displayScale)
      }
      .preference(key: TextLayoutBoxKey.self, value: [box])
    }

    private func updateOversizedText(size: CGSize, displayScale: CGFloat) {
      if max(size.width, size.height) * displayScale > Self.maximumRenderedLength {
        oversizedText = text
      } else if let oversizedText, oversizedText != text {
        self.oversizedText = nil
      }
    }
  }

  /// Draws a text the way SwiftUI does.
  private struct TextDrawing: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
      for line in layout {
        context.draw(line)
      }
    }
  }

  extension CGPoint {
    /// The point SwiftUI draws text at whose frame starts here: it draws on whole pixels.
    fileprivate func pixelAligned(displayScale: CGFloat) -> CGPoint {
      CGPoint(
        x: (x * displayScale + 0.5).rounded(.down) / displayScale,
        y: (y * displayScale + 0.5).rounded(.down) / displayScale
      )
    }
  }

  /// Lays out a hidden copy of a text behind it, once for every change that can move its lines.
  private struct TextLayoutReader: View {
    /// What a layout depends on. Settings that also change the text's size, such as the line spacing, are not
    /// listed.
    private struct Input: Equatable {
      let text: Text
      let size: CGSize
      let environment: TextEnvironmentValues
      let alignment: TextAlignment
      let layoutDirection: LayoutDirection
      let lineLimit: Int?
      let truncationMode: Text.TruncationMode
      let allowsTightening: Bool
      let minimumScaleFactor: CGFloat
      let displayScale: CGFloat
    }

    @Environment(\.textEnvironment) private var environment
    @Environment(\.multilineTextAlignment) private var alignment
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.lineLimit) private var lineLimit
    @Environment(\.truncationMode) private var truncationMode
    @Environment(\.allowsTightening) private var allowsTightening
    @Environment(\.minimumScaleFactor) private var minimumScaleFactor
    @Environment(\.displayScale) private var displayScale

    @State private var readInput: Input?

    let text: Text
    let size: CGSize
    let box: TextLayoutBox

    var body: some View {
      let input = Input(
        text: text,
        size: size,
        environment: environment,
        alignment: alignment,
        layoutDirection: layoutDirection,
        lineLimit: lineLimit,
        truncationMode: truncationMode,
        allowsTightening: allowsTightening,
        minimumScaleFactor: minimumScaleFactor,
        displayScale: displayScale
      )
      // Without a width there is nothing to lay out, and the box has dropped the layout it had.
      if input != readInput || box.layout == nil, size.width > 0 {
        text
          .hidden()
          .accessibilityHidden(true)
          .onPreferenceChange(Text.LayoutKey.self) { value in
            MainActor.assumeIsolated {
              if let layout = value.first?.layout {
                box.setLayout(layout)
                readInput = input
              }
            }
          }
          // The fragment's overlays read the layout of the text itself.
          .transformPreference(Text.LayoutKey.self) { $0 = [] }
      }
    }
  }

  /// Identifies a selection container: the coordinate space its fragments' origins are measured in.
  struct TextSelectionContainerID: Hashable, Sendable {
    private let id = UUID()
  }

  extension EnvironmentValues {
    /// The selection containers around a view, outermost first.
    @Entry var textSelectionContainers: [TextSelectionContainerID] = []

    /// The box of the fragment a view belongs to, when text selection is enabled.
    @Entry var textLayoutBox: TextLayoutBox?
  }
#endif
