import Foundation
import Testing

@testable import Textual

@MainActor
struct MarkupParseCacheTests {
  @Test func reusesTheParseForTheSameMarkupAndParser() {
    let cache = MarkupParseCache()
    let parser = CountingParser()

    #expect(cache.attributedString(for: "one", parser: parser) == AttributedString("one"))
    #expect(cache.attributedString(for: "one", parser: parser) == AttributedString("one"))
    #expect(parser.parseCount == 1)

    #expect(cache.attributedString(for: "two", parser: parser) == AttributedString("two"))
    #expect(parser.parseCount == 2)
  }

  @Test func reparsesWhenTheParserChanges() {
    let cache = MarkupParseCache()
    let plain = cache.attributedString(for: "$x$", parser: .markdown())
    let math = cache.attributedString(for: "$x$", parser: .markdown(syntaxExtensions: [.math]))
    #expect(plain != math)
  }

  @Test func reparsesWhenAnEmojiChangesItsImage() throws {
    let cache = MarkupParseCache()
    let old = try #require(URL(string: "https://example.com/old.png"))
    let new = try #require(URL(string: "https://example.com/new.png"))

    for url in [old, new] {
      let output = cache.attributedString(
        for: ":dog:",
        parser: .markdown(syntaxExtensions: [.emoji([Emoji(shortcode: "dog", url: url)])])
      )
      #expect(output.runs.compactMap(\.textual.emojiURL) == [url])
    }
  }

  @Test func parsersWithTheSameConfigurationShareAKey() {
    #expect(
      AttributedStringMarkdownParser.markdown().cacheKey
        == AttributedStringMarkdownParser.markdown().cacheKey)
    #expect(
      AttributedStringMarkdownParser.markdown().cacheKey
        != AttributedStringMarkdownParser.inlineMarkdown().cacheKey)
    #expect(
      AttributedStringMarkdownParser.markdown(syntaxExtensions: [.math]).cacheKey
        != AttributedStringMarkdownParser.markdown().cacheKey
    )
  }
}

/// Returns the markup as is and counts how often it was asked to parse.
private final class CountingParser: MarkupParser {
  private(set) var parseCount = 0

  func attributedString(for input: String) throws -> AttributedString {
    parseCount += 1
    return AttributedString(input)
  }
}
