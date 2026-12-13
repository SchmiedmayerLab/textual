#if TEXTUAL_ENABLE_TEXT_SELECTION
  import SwiftUI

  // MARK: - Overview
  //
  // `overlayTextLayoutCollection` adapts SwiftUI’s `Text.Layout` preference values into a
  // `TextLayoutCollection` that the selection system can query.
  //
  // The collection includes each anchored layout plus the geometry needed to convert anchors into
  // concrete origins. Platform interactions and selection rendering use the collection for hit
  // testing, position mapping, and selection rectangle computation.

  extension View {
    /// Overlays the layouts of the text fragments below this view.
    ///
    /// The collection reads the fragments' boxes when it is first used, so it holds what they drew by then.
    func overlayTextLayoutCollection(
      @ViewBuilder content: @escaping (any TextLayoutCollection) -> some View
    ) -> some View {
      coordinateSpace(.textSelectionContainer)
        .overlayPreferenceValue(TextLayoutBoxKey.self) { boxes in
          content(LiveTextLayoutCollection(boxes: boxes))
        }
    }
  }
#endif
