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

    private struct Element {
      let role: NSAccessibility.Role?
      let label: String
      let frame: CGRect
    }

    @Test(arguments: [
      ("Text ![First](https://example.com/1.png) text", ["First"]),
      (
        "Text ![First](https://example.com/1.png) text ![Second](https://example.com/2.png)",
        ["First", "Second"]
      ),
    ])
    func imagesHaveLabelsAndTheirOwnSize(markdown: String, labels: [String]) async throws {
      let images = try await elements(of: markdown).filter { $0.role == .image }
      #expect(images.map(\.label) == labels)
      #expect(images.allSatisfy { $0.frame.size == CGSize(width: 40, height: 30) })
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func imageIsWhereItIsDrawn(layoutDirection: LayoutDirection) async throws {
      let elements = try await elements(
        of: "Text ![First](https://example.com/1.png)", layoutDirection: layoutDirection)
      let text = try #require(elements.first { $0.role == .staticText })
      let image = try #require(elements.first { $0.role == .image })
      #expect(text.frame.width > 60)
      #expect(abs(image.frame.maxX - text.frame.maxX) <= 1)
    }

    @Test(arguments: [("Text", 0), ("Text ![](https://example.com/1.png) text", 30)])
    func textWithoutDescribedImagesHasNoOtherElements(
      markdown: String, minimumHeight: CGFloat
    ) async throws {
      let elements = try await elements(of: markdown)
      #expect(elements.map(\.role) == [.staticText])
      #expect(elements.allSatisfy { $0.frame.height >= minimumHeight })
    }

    private func elements(
      of markdown: String, layoutDirection: LayoutDirection = .leftToRight
    ) async throws -> [Element] {
      let view = NSHostingView(
        rootView: StructuredText(markdown: markdown)
          .textual.imageAttachmentLoader(Loader())
          .frame(width: 320, height: 200)
          .environment(\.layoutDirection, layoutDirection)
      )
      let window = NSWindow(
        contentRect: CGRect(x: 0, y: 0, width: 320, height: 200), styleMask: .borderless,
        backing: .buffered, defer: false
      )
      window.contentView = view

      // SwiftUI only builds the accessibility tree once an assistive app asks for it. The setting is
      // shared by the process and stays on, because turning it off would break tests that run in parallel.
      let enhancedUserInterface = NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface")
      NSApplication.shared.accessibilitySetValue(true, forAttribute: enhancedUserInterface)

      // The images are loaded and laid out once the elements stay the same
      var previous: [CGRect] = []
      var unchanged = 0
      for _ in 0..<100 where unchanged < 10 {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(50))
        let frames = descendants(of: view).map(\.frame)
        unchanged = !frames.isEmpty && frames == previous ? unchanged + 1 : 0
        previous = frames
      }
      return descendants(of: view)
    }

    private func descendants(of element: AnyObject) -> [Element] {
      (element.accessibilityChildren?() ?? []).flatMap { child in
        let child = child as AnyObject
        let element = Element(
          role: child.accessibilityRole?(),
          label: child.accessibilityLabel?() ?? "",
          frame: child.accessibilityFrame?() ?? .zero
        )
        return [element] + descendants(of: child)
      }
    }
  }
#endif
