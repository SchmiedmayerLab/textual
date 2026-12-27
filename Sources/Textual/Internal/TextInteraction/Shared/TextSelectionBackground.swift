import SwiftUI

// MARK: - Overview
//
// `TextSelectionBackground` draws selection highlights behind a `Text` fragment.
//
// The platform selection interaction stores a `TextSelectionModel` in the environment at fragment
// scope. The AppKit selection view asks it for the part of the selection in this fragment, which it
// identifies by the fragment's `TextLayoutBox`.

struct TextSelectionBackground: ViewModifier {
  func body(content: Content) -> some View {
    #if TEXTUAL_ENABLE_TEXT_SELECTION && canImport(AppKit) && !targetEnvironment(macCatalyst)
      content
        .background {
          AppKitTextSelectionView()
        }
    #else
      content
    #endif
  }
}
