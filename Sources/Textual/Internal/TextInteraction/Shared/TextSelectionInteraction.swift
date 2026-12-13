import SwiftUI

// MARK: - Overview
//
// `TextSelectionInteraction` manages the text selection model lifecycle for multiple `Text` fragments.
//
// Selection is opt-in through the `textSelection` environment value. When enabled, the modifier
// collects the fragments' `TextLayoutBox`es and hands them to a `TextSelectionModel`, which builds its
// layout collection from them. Each fragment belongs to the nearest interaction above it: an
// interaction inside another one keeps its fragments from the outer one. The model is then passed to
// the platform-specific implementation (`PlatformTextSelectionInteraction`), which presents the
// appropriate selection UI for macOS or iOS. This separation keeps model management in shared code
// while platform interactions remain independent.

struct TextSelectionInteraction: ViewModifier {
  #if TEXTUAL_ENABLE_TEXT_SELECTION
    @Environment(\.textSelection) private var textSelection
    @Environment(\.isInsideTextSelectionInteraction) private var isNested
    @Environment(TextSelectionCoordinator.self) private var coordinator: TextSelectionCoordinator?

    @State private var model = TextSelectionModel()
  #endif

  func body(content: Content) -> some View {
    #if TEXTUAL_ENABLE_TEXT_SELECTION
      if textSelection.allowsSelection {
        content
          .environment(\.isInsideTextSelectionInteraction, true)
          .coordinateSpace(.textSelectionContainer)
          .overlayPreferenceValue(TextLayoutBoxKey.self) { boxes in
            Color.clear
              .onChange(of: boxes, initial: true) {
                model.setCoordinator(coordinator)
                model.setLayoutBoxes(boxes)
              }
          }
          // An interaction inside another keeps its fragments: their origins are measured against it.
          .transformPreference(TextLayoutBoxKey.self) { value in
            if isNested {
              value = []
            }
          }
          .modifier(PlatformTextSelectionInteraction(model: model))
      } else {
        content
      }
    #else
      content
    #endif
  }
}

#if TEXTUAL_ENABLE_TEXT_SELECTION
  extension EnvironmentValues {
    @available(tvOS, unavailable)
    @available(watchOS, unavailable)
    @usableFromInline
    @Entry var textSelection: any TextSelectability.Type = DisabledTextSelectability.self

    @Entry var isInsideTextSelectionInteraction = false
  }
#endif
