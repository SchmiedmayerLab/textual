#if TEXTUAL_ENABLE_TEXT_SELECTION
  import SwiftUI

  // MARK: - Overview
  //
  // `overlayTextLayoutCollection` overlays the `TextLayoutCollection` of the text fragments below a
  // view, read from their `TextLayoutBox`es. The view acts as a selection container, so the fragments
  // also record their origins in it. Tests use it to inspect the layouts the selection system works
  // with.

  extension View {
    /// Overlays the layouts of the text fragments below this view, placed in it.
    ///
    /// The closure gets a function that makes the collection from what the fragments' boxes hold when it is called.
    func overlayTextLayoutCollection<Overlay: View>(
      @ViewBuilder content: @escaping (@escaping () -> any TextLayoutCollection) -> Overlay
    ) -> some View {
      modifier(TextLayoutCollectionOverlay(overlay: content))
    }
  }

  private struct TextLayoutCollectionOverlay<Overlay: View>: ViewModifier {
    @Environment(\.textSelectionContainers) private var enclosingContainers
    @State private var container = TextSelectionContainerID()

    let overlay: (@escaping () -> any TextLayoutCollection) -> Overlay

    func body(content: Content) -> some View {
      content
        .environment(\.textSelectionContainers, enclosingContainers + [container])
        .coordinateSpace(.named(container))
        .overlayPreferenceValue(TextLayoutBoxKey.self) { boxes in
          overlay { LiveTextLayoutCollection(boxes: boxes, container: container) }
        }
    }
  }
#endif
