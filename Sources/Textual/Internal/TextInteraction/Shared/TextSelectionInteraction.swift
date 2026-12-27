import SwiftUI

// MARK: - Overview
//
// `TextSelectionInteraction` manages the text selection model lifecycle for multiple `Text` fragments.
//
// Selection is opt-in through the `textSelection` environment value. When enabled, the modifier
// collects the fragments' `TextLayoutBox`es and hands them to a `TextSelectionModel`, which builds its
// layout collection from them, placing each fragment by its origin in this interaction's container. An
// isolated interaction, such as a scrollable code block's, keeps its fragments to itself. The model is
// then passed to the platform-specific implementation (`PlatformTextSelectionInteraction`), which
// presents the appropriate selection UI for macOS or iOS. This separation keeps model management in
// shared code while platform interactions remain independent.

struct TextSelectionInteraction: ViewModifier {
  #if TEXTUAL_ENABLE_TEXT_SELECTION
    @Environment(\.textSelection) private var textSelection
    @Environment(\.textSelectionContainers) private var enclosingContainers
    @Environment(TextSelectionCoordinator.self) private var coordinator: TextSelectionCoordinator?

    @State private var model = TextSelectionModel()
    @State private var container = TextSelectionContainerID()
  #endif

  private let isIsolated: Bool

  /// Creates the interaction. An isolated one keeps its fragments from the interactions around it.
  init(isolated: Bool = false) {
    self.isIsolated = isolated
  }

  func body(content: Content) -> some View {
    #if TEXTUAL_ENABLE_TEXT_SELECTION
      if textSelection.allowsSelection {
        content
          .environment(
            \.textSelectionContainers, (isIsolated ? [] : enclosingContainers) + [container]
          )
          .coordinateSpace(.named(container))
          .overlayPreferenceValue(TextLayoutBoxKey.self) { boxes in
            Color.clear
              .onChange(of: boxes, initial: true) {
                model.setCoordinator(coordinator)
                model.setLayoutBoxes(boxes, in: container)
              }
          }
          .transformPreference(TextLayoutBoxKey.self) { [isIsolated] value in
            if isIsolated {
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
  }
#endif
