import SwiftUI
import Testing

@testable import Textual

private struct TestAttachment: Textual.Attachment {
  let description: String
  var selectionStyle: AttachmentSelectionStyle = .object

  var body: some View {
    Color.red
  }

  func sizeThatFits(_: ProposedViewSize, in _: TextEnvironmentValues) -> CGSize {
    CGSize(width: 40, height: 30)
  }
}

struct AttachmentAccessibilityElementTests {
  private func element(
    _ description: String, selectionStyle: AttachmentSelectionStyle = .object
  ) -> AttachmentAccessibilityElement? {
    AttachmentAccessibilityElement(
      id: 0,
      attachment: AnyAttachment(
        TestAttachment(description: description, selectionStyle: selectionStyle)),
      bounds: .zero
    )
  }

  @Test func labelIsTheDescription() {
    #expect(element("A bean")?.label == "A bean")
  }

  @Test(arguments: ["", " \n", "\u{FFFC}", " \u{FFFC} "])
  func attachmentWithoutDescriptionHasNoElement(description: String) {
    #expect(element(description) == nil)
  }

  @Test func onlyObjectAttachmentsAreImages() {
    #expect(element("A bean", selectionStyle: .object)?.isImage == true)
    #expect(element("smile", selectionStyle: .text)?.isImage == false)
  }
}

#if os(macOS)
  import AppKit

  @MainActor
  struct AttachmentAccessibilityTests {
    private struct Loader: AttachmentLoader {
      func attachment(
        for _: URL, text: String, environment _: ColorEnvironmentValues
      ) async throws -> TestAttachment {
        TestAttachment(description: text)
      }
    }

    private struct Element: Equatable {
      let label: String
      let size: CGSize
    }

    @Test(arguments: [
      ("Text ![First](https://example.com/1.png) text", ["First"]),
      (
        "Text ![First](https://example.com/1.png) text ![Second](https://example.com/2.png)",
        ["First", "Second"]
      ),
      ("Text ![](https://example.com/1.png) text", []),
      ("Text", []),
    ])
    func imagesHaveLabelsAndTheirOwnBounds(markdown: String, labels: [String]) async throws {
      let view = NSHostingView(
        rootView: StructuredText(markdown: markdown)
          .textual.imageAttachmentLoader(Loader())
          .frame(width: 320, height: 200)
      )
      let window = NSWindow(
        contentRect: CGRect(x: 0, y: 0, width: 320, height: 200), styleMask: .borderless,
        backing: .buffered, defer: false
      )
      window.contentView = view
      // SwiftUI only builds the accessibility tree once an assistive app asks for it
      NSApplication.shared.accessibilitySetValue(
        true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))

      var images: [Element] = []
      for _ in 0..<20 {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        images = self.images(in: view)
        if !labels.isEmpty, images.count == labels.count { break }
      }

      #expect(images.map(\.label) == labels)
      #expect(images.allSatisfy { $0.size == CGSize(width: 40, height: 30) })
    }

    private func images(in element: AnyObject) -> [Element] {
      let children = (element.accessibilityChildren?() ?? []).flatMap {
        images(in: $0 as AnyObject)
      }
      guard element.accessibilityRole?() == .image else {
        return children
      }
      let label = element.accessibilityLabel?() ?? ""
      let size = element.accessibilityFrame?().size ?? .zero
      return [Element(label: label, size: size)] + children
    }
  }
#endif
