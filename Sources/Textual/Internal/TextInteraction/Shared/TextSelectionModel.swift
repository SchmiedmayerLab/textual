#if TEXTUAL_ENABLE_TEXT_SELECTION
  import ConcurrencyExtras
  import SwiftUI

  // MARK: - Overview
  //
  // `TextSelectionModel` is the shared state object that backs selection and interaction.
  //
  // Platform views (AppKit/UIKit) mutate `selectedRange` in response to gestures and editing
  // commands. The model delegates layout-specific work to a `TextLayoutCollection`, which can be
  // rebuilt at any time as SwiftUI resolves new `Text.Layout` values. When the layout collection
  // changes, the model attempts to reconcile the current selection into the new layout so the
  // selection stays stable across updates.

  @Observable
  final class TextSelectionModel {
    var selectedRange: TextRange? {
      willSet {
        selectionWillChange?()
      }
      didSet {
        if selectedRange != nil {
          coordinator?.modelDidSelectText(self)
        }
        selectionDidChange?()
      }
    }

    @ObservationIgnored
    var selectionWillChange: (() -> Void)?

    @ObservationIgnored
    var selectionDidChange: (() -> Void)?

    @ObservationIgnored
    private var layoutCollection: any TextLayoutCollection

    /// Changes with `layoutCollection`, which itself is not observed: only the views that draw a selection have
    /// to follow it.
    private var layoutVersion = 0

    @ObservationIgnored
    private weak var coordinator: TextSelectionCoordinator?

    @ObservationIgnored
    private var layoutBoxes: [TextLayoutBox] = []

    @ObservationIgnored
    private var container: TextSelectionContainerID?

    @ObservationIgnored
    private var isLayoutBoxUpdateScheduled = false

    init(
      layoutCollection: any TextLayoutCollection = EmptyTextLayoutCollection(),
      coordinator: TextSelectionCoordinator? = nil
    ) {
      self.layoutCollection = layoutCollection
      setCoordinator(coordinator)
    }

    func setLayoutCollection(_ layoutCollection: any TextLayoutCollection) {
      guard !layoutCollection.isEqual(to: self.layoutCollection) else {
        return
      }

      let oldLayoutCollection = self.layoutCollection
      self.layoutCollection = layoutCollection
      layoutVersion += 1

      guard
        let selectedRange,
        layoutCollection.needsPositionReconciliation(with: oldLayoutCollection)
      else {
        return
      }

      // Try to reconcile the selected text range
      self.selectedRange = layoutCollection.reconcileRange(
        selectedRange,
        from: oldLayoutCollection
      )
    }

    func setLayoutBoxes(_ layoutBoxes: [TextLayoutBox], in container: TextSelectionContainerID) {
      guard layoutBoxes != self.layoutBoxes || container != self.container else {
        return
      }
      self.layoutBoxes = layoutBoxes
      self.container = container
      for box in layoutBoxes {
        box.addObserver(self)
      }
      updateLayoutCollection()
    }

    private func updateLayoutCollection() {
      guard let container else {
        return
      }
      // A fragment that was just added is measured a moment later. Without it, the collection would have a
      // fragment less until then, and the selection would not survive that.
      guard selectedRange == nil || layoutBoxes.allSatisfy(\.isMeasured) else {
        return
      }
      setLayoutCollection(LiveTextLayoutCollection(boxes: layoutBoxes, container: container))
    }

    func setCoordinator(_ coordinator: TextSelectionCoordinator?) {
      if self.coordinator === coordinator {
        return
      }

      self.coordinator = coordinator
      coordinator?.register(self)
    }

    func url(for point: CGPoint) -> URL? {
      layoutCollection.url(for: point)
    }

    func layoutIndex(of box: TextLayoutBox) -> Int? {
      layoutCollection.index(of: box)
    }
  }

  extension TextSelectionModel: TextLayoutBoxObserver {
    @MainActor
    func layoutBoxDidChange() {
      // Several fragments usually change in the same pass; rebuild once for all of them.
      guard !isLayoutBoxUpdateScheduled else {
        return
      }
      isLayoutBoxUpdateScheduled = true
      let model = UncheckedSendable(self)
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          model.value.isLayoutBoxUpdateScheduled = false
          model.value.updateLayoutCollection()
        }
      }
    }
  }

  extension TextSelectionModel {
    var hasText: Bool {
      layoutCollection.stringLength > 0
    }

    var startPosition: TextPosition {
      layoutCollection.startPosition
    }

    var endPosition: TextPosition {
      layoutCollection.endPosition
    }

    func attributedText(in range: TextRange) -> NSAttributedString {
      layoutCollection.attributedText(in: range)
    }

    func text(in range: TextRange) -> String {
      attributedText(in: range).string
    }

    func position(from position: TextPosition, offset: Int) -> TextPosition? {
      layoutCollection.position(from: position, offset: offset)
    }

    func offset(from: TextPosition, to: TextPosition) -> Int {
      layoutCollection.characterIndex(at: to) - layoutCollection.characterIndex(at: from)
    }

    func firstRect(for range: TextRange) -> CGRect {
      layoutCollection.firstRect(for: range)
    }

    func caretRect(for position: TextPosition) -> CGRect {
      layoutCollection.caretRect(for: position)
    }

    func selectionRects(for range: TextRange) -> [TextSelectionRect] {
      layoutCollection.selectionRects(for: range)
    }

    /// The rectangles of the current selection in one fragment, relative to the fragment.
    ///
    /// A view that calls this in its body follows both the selection and the layouts it is drawn on.
    func selectionRects(in box: TextLayoutBox) -> [TextSelectionRect] {
      guard let selectedRange else {
        return []
      }
      _ = layoutVersion
      return layoutCollection.selectionRects(for: selectedRange, in: box)
    }

    func closestPosition(to point: CGPoint) -> TextPosition? {
      layoutCollection.closestPosition(to: point)
    }

    func closestPosition(to point: CGPoint, within range: TextRange) -> TextPosition? {
      guard let position = closestPosition(to: point) else { return nil }
      if position <= range.start { return range.start }
      if position >= range.end { return range.end }
      return position
    }

    func isPositionAtBlockBoundary(_ position: TextPosition) -> Bool {
      layoutCollection.isPositionAtBlockBoundary(position)
    }

    func positionAbove(_ position: TextPosition, anchor: TextPosition) -> TextPosition? {
      layoutCollection.positionAbove(position, anchor: anchor)
    }

    func positionBelow(_ position: TextPosition, anchor: TextPosition) -> TextPosition? {
      layoutCollection.positionBelow(position, anchor: anchor)
    }

    func characterRange(at point: CGPoint) -> TextRange? {
      layoutCollection.characterRange(at: point)
    }

    func blockStart(for position: TextPosition) -> TextPosition? {
      layoutCollection.blockStart(for: position)
    }

    func blockEnd(for position: TextPosition) -> TextPosition? {
      layoutCollection.blockEnd(for: position)
    }

    func blockRange(for position: TextPosition) -> TextRange? {
      layoutCollection.blockRange(for: position)
    }

    @available(macOS 10.0, *)
    @available(iOS, unavailable)
    @available(visionOS, unavailable)
    func wordRange(for position: TextPosition) -> TextRange? {
      layoutCollection.wordRange(for: position)
    }

    @available(macOS 10.0, *)
    @available(iOS, unavailable)
    @available(visionOS, unavailable)
    func nextWord(from position: TextPosition) -> TextPosition? {
      layoutCollection.nextWord(from: position)
    }

    @available(macOS 10.0, *)
    @available(iOS, unavailable)
    @available(visionOS, unavailable)
    func previousWord(from position: TextPosition) -> TextPosition? {
      layoutCollection.previousWord(from: position)
    }
  }
#endif
