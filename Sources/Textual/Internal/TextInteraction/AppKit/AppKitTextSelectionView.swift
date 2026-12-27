#if TEXTUAL_ENABLE_TEXT_SELECTION && canImport(AppKit) && !targetEnvironment(macCatalyst)
  import SwiftUI

  // MARK: - Overview
  //
  // `AppKitTextSelectionView` renders selection highlights for a single text fragment.
  //
  // The view reads the shared `TextSelectionModel` and the fragment's `TextLayoutBox` from the
  // environment, asks the model for the part of the current selection in this fragment, and paints it
  // in a `Canvas` behind the text.

  struct AppKitTextSelectionView: View {
    @Environment(TextSelectionModel.self) private var textSelectionModel: TextSelectionModel?
    @Environment(\.textLayoutBox) private var box

    var body: some View {
      let selectionRects = box.flatMap { textSelectionModel?.selectionRects(in: $0) } ?? []

      if selectionRects.isEmpty {
        Color.clear
      } else {
        Canvas { context, _ in
          for selectionRect in selectionRects {
            context.fill(
              Path(selectionRect.rect.integral),
              with: .color(.init(nsColor: .selectedTextBackgroundColor))
            )
          }
        }
      }
    }
  }
#endif
