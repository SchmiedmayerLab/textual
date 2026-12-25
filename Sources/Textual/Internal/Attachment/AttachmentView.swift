import SwiftUI

// MARK: - Overview
//
// `AttachmentView` draws attachment bodies at the positions reported by SwiftUI's `Text.Layout`.
//
// The `Text` pipeline reserves space for attachments using placeholders; the overlay draws the
// real SwiftUI views on top of those placeholders. Drawing uses a `Canvas` so attachment views can
// be resolved once as symbols and efficiently drawn into each run's `typographicBounds`.
//
// Selection integration:
// On macOS, when text selection is enabled, object-style attachments are dimmed when they fall
// inside the selected range. Inline-style attachments (for example, emoji) are not dimmed.
//
// Accessibility:
// Neither the placeholders nor the drawing of a `Canvas` is accessible. The canvas therefore has an
// accessibility child for each attachment that has a description, at the bounds of its run.

struct AttachmentView: View {
  #if TEXTUAL_ENABLE_TEXT_SELECTION && canImport(AppKit)
    @Environment(TextSelectionModel.self) private var textSelectionModel: TextSelectionModel?
  #endif
  private let attachments: Set<AnyAttachment>
  private let origin: CGPoint
  private let layout: Text.Layout

  init(
    attachments: Set<AnyAttachment>,
    origin: CGPoint,
    layout: Text.Layout
  ) {
    self.attachments = attachments
    self.origin = origin
    self.layout = layout
  }

  var body: some View {
    Canvas { context, _ in
      context.translateBy(x: origin.x, y: origin.y)
      for (lineIndex, line) in zip(layout.indices, layout) {
        for (runIndex, run) in zip(line.indices, line) {
          guard
            let attachment = run.attachment,
            let symbol = context.resolveSymbol(id: attachment)
          else {
            continue
          }

          context.opacity = opacity(
            for: attachment,
            lineIndex: lineIndex,
            runIndex: runIndex
          )

          context.draw(symbol, in: run.typographicBounds.rect)
        }
      }
    } symbols: {
      ForEach(Array(attachments), id: \.self) { attachment in
        attachment.body
          .tag(attachment)
      }
    }
    .accessibilityChildren {
      ZStack(alignment: .topLeading) {
        ForEach(accessibilityElements) { element in
          Color.clear
            .frame(width: element.bounds.width, height: element.bounds.height)
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: element.label))
            .accessibilityAddTraits(element.isImage ? .isImage : [])
            .offset(x: element.bounds.minX, y: element.bounds.minY)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      // The bounds are absolute, like the drawing of the canvas
      .environment(\.layoutDirection, .leftToRight)
      // Without a container, a single child takes on the bounds of the canvas
      .accessibilityElement(children: .contain)
    }
    .accessibilityHidden(accessibilityElements.isEmpty)
  }

  private var accessibilityElements: [AttachmentAccessibilityElement] {
    layout.flatMap { line in
      line.compactMap { run in
        run.attachment.map { ($0, run.typographicBounds.rect) }
      }
    }
    .enumerated()
    .compactMap { index, run in
      AttachmentAccessibilityElement(
        id: index,
        attachment: run.0,
        bounds: run.1.offsetBy(dx: origin.x, dy: origin.y)
      )
    }
  }

  private func opacity(
    for attachment: AnyAttachment,
    lineIndex: Int,
    runIndex: Int
  ) -> CGFloat {
    #if TEXTUAL_ENABLE_TEXT_SELECTION && canImport(AppKit)
      guard
        attachment.selectionStyle == .object,
        let textSelectionModel,
        let selectedRange = textSelectionModel.selectedRange,
        let layoutIndex = textSelectionModel.layoutIndex(of: layout)
      else {
        return 1
      }

      let position = TextPosition(
        indexPath: .init(run: runIndex, line: lineIndex, layout: layoutIndex),
        affinity: .downstream
      )

      return selectedRange.contains(position) ? 0.5 : 1
    #else
      1
    #endif
  }
}

struct AttachmentAccessibilityElement: Identifiable {
  let id: Int
  let label: String
  let isImage: Bool
  let bounds: CGRect

  /// Creates the element of an attachment, or `nil` if the attachment has no description to read.
  init?(id: Int, attachment: AnyAttachment, bounds: CGRect) {
    // The text of an image without alternative text is the object replacement character
    let label = attachment.description
      .replacingOccurrences(of: "\u{FFFC}", with: "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !label.isEmpty else {
      return nil
    }

    self.id = id
    self.label = label
    self.isImage = attachment.selectionStyle == .object
    self.bounds = bounds
  }
}
