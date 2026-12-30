# scinfu-SwiftSoup

A fork of [scinfu/SwiftSoup](https://github.com/scinfu/SwiftSoup) 2.15.1: its API over rule.codes' packages. Not affiliated with scinfu.

The original is the work of scinfu, under the MIT licence, and is available at the link above. Its code in this fork keeps that licence and its notice (`LICENSE-MIT`). rule.codes' own code is under the AGPL 3.0 only, so the package as a whole is under the AGPL 3.0 (`LICENSE`), or under the [commercial licence](https://rule.codes/licence), which is not on sale yet.

The API of Nabil Chatbi's [SwiftSoup](https://github.com/scinfu/SwiftSoup) 2.15.1, over the HTML parser of rule.codes' [whatwg-html](https://github.com/rule-codes/whatwg-html).

Code that is written against the original builds against this package when its manifest changes the lines below. The module is still `SwiftSoup`. HTML is read as the HTML Standard says, which the original does not always do: see [What differs from SwiftSoup](#what-differs-from-swiftsoup).

| The original's name | What gives it here |
|---|---|
| Reading HTML: `SwiftSoup.parse`, `parseBodyFragment`, `Parser.htmlParser()` | `WHATWG.HTML.Parser` of whatwg-html, with the place of each node in the source |
| `Entities`: the named character references of `EscapeMode.base` and `EscapeMode.extended` | `WHATWG.HTML.NamedCharacterReference` of whatwg-html |
| The character that a numeric reference such as `&#128;` stands for | `WHATWG.HTML.Tokenizer.Reference.character(numbered:)` of whatwg-html |
| `Document.quirksMode()`, as the doctype decides it | `WHATWG.HTML.Token.Doctype.mode` of whatwg-html |
| The locks | `NSLock` of Foundation |
| `Document`, `Element`, `Node` and the other classes of the tree, the XML parser, the selectors, `Cleaner` and `Whitelist` | The original's code |

```swift
// The original
.package(url: "https://github.com/scinfu/SwiftSoup.git", from: "2.15.1")
.product(name: "SwiftSoup", package: "SwiftSoup")

// This fork
.package(url: "https://github.com/rule-forks/scinfu-SwiftSoup", branch: "main")
.product(name: "SwiftSoup", package: "scinfu-SwiftSoup")
```

On Apple platforms the manifest also declares at least version 27 for each platform it builds for, because this package does:

```swift
platforms: [.macOS("27.0"), .iOS("27.0")]
```

SwiftPM names a package by the last part of its URL, so the `package:` name changes in every product the manifest takes from it. A target that takes the original by the name `"SwiftSoup"` alone also changes to `.product(…)` as above: SwiftPM accepts the short name only where the package has the product's name.

Where another dependency still takes the original, the root package also sets a mirror, with the original's URL exactly as that dependency writes it, `.git` included:

```sh
swift package config set-mirror --original https://github.com/scinfu/SwiftSoup.git --mirror https://github.com/rule-forks/scinfu-SwiftSoup
```

This works for a dependency that writes `.product(name: "SwiftSoup", package: "SwiftSoup")`. It does not work for one that writes `"SwiftSoup"` alone, because SwiftPM then finds no package of that name; that dependency must change its manifest first. Without a mirror SwiftPM refuses two packages with the same module.

A scratch package on Linux with Swift 6.4.4 proved the dependency, product and mirror lines on 24 December 2026.

On Apple platforms a mirror helps only where the package that takes the original declares version 27 too: SwiftPM refuses a package that depends on one with a higher minimum version than its own. Most libraries declare a lower one, and such a library needs a fork of its own before it can stand beside this one there. Linux has no such limit.

Name the branch `main`: there are no version tags until rule.codes' packages have theirs. It builds with Swift 6.4 for Linux and for macOS, iOS, tvOS, watchOS and visionOS 27. The original's CocoaPods and Carthage files are not here: use the Swift package.

No rule.codes package depends on this one.

## What differs from SwiftSoup

The public API is the same. What differs is how incorrect or unusual HTML is read: the HTML Standard decides here, so a page gives the tree that a browser gives. The XML parser is the original's and did not change.

| | This fork | The original |
|---|---|---|
| 1. A slash at the end of an HTML tag | Does not close it: after `<script />`, `<div />` or `<foo />` what follows lands inside | Closes it |
| 2. `<title>` or `<textarea>` without an end tag | Takes the rest of the page as its text | Stops at the next tag |
| 3. `<noscript>` in the head | Holds real elements; content that may not stand there moves to the body | Keeps it as text |
| 4. Other elements in `<select>` | Stay | Are dropped |
| 5. CR LF and CR in the source | Become a line feed in text and attribute values | Stay |
| 6. `<!---x-->` | The comment `-x` | The comment `x` |
| 7. A null character in text | Is dropped | Stays |
| 8. `A=` and `a=` on one tag, with the case of names preserved | The first stays | Both stay |
| 9. Feeding single tokens to the HTML parser, or changing its open elements or the page while it reads | A token throws an error, and other changes have no effect on the parsing | Works |
| 10. The inside of the original's HTML parser, which only its tests reach | Is gone | Is there |
| 11. The repair of other broken HTML | As the standard says: `<image>` is read as `<img>`, a stray `</br>` a line break, and a button in a button closes the first | Differs in places |
| 12. The list of parse errors | Has the standard's names and can have another length | Has the original's messages |
| 13. Writing a page back after an edit | Keeps more of it as it was written, such as the quotes around attributes | Writes more of it anew |

For a file that is really XML, such as one that closes tags with a slash, use `Parser.xmlParser()`.

`Tests/Same Input` gives this package and SwiftSoup the same pages, selectors, edits and XML documents, made from a seed, and compares what comes out (`rule codes fork input`, which also runs in this package's check). Each difference it finds has one of these causes, under the row above:

- input `a slash at the end of a tag`: row 1.
- input `a title or textarea without an end tag`: row 2.
- input `a noscript element`: row 3.
- input `a select element`: row 4, also where a fragment is read inside `<select>` or HTML is added to one.
- input `a carriage return`: row 5.
- input `a comment that starts with three hyphens`: row 6.
- input `a null character`: row 7; in a comment or an attribute it becomes U+FFFD.
- input `an attribute name in capitals`: row 8, also where a second `<body>` or a broken tag adds `Class` or `HREF`, which the original keeps in capitals.
- input `a second html or body tag`: row 11, its attributes join the first one's as the standard says.
- input `a frameset tag`: row 11.
- input `an image tag`: row 11.
- input `a character reference that names no character`: row 11, such as `&#0;`, which gives U+FFFD.
- input `white space before the body`: row 11, the standard drops it or keeps it in the head.
- input `markup that breaks the rules of HTML`: row 11, such as an element without its end tag, text in a table, or a block inside `<a>` or `<nobr>`.
- input `text at the end of the page`: row 13, text with `<` or `&` that runs to the end is written anew.
- input `a page written back as its source has it`: row 13.

Rows 9, 10 and 12 have no input: a program reaches neither the inside of the parser nor the messages of the parse errors through the public API.

These tests of the original fail because of rows 1 to 10. No expectation in them is changed. No test of the original covers rows 11 to 13.

- test `SwiftSoupTests.DocumentTest.testHtmlAndXmlSyntax`: a slash does not close an HTML tag (row 1).
- test `SwiftSoupTests.HtmlParserTest.testHandlesKnownEmptyBlocks`: a slash does not close an HTML tag (row 1).
- test `SwiftSoupTests.HtmlParserTest.testHandlesKnownEmptyNoFrames`: a slash does not close an HTML tag (row 1).
- test `SwiftSoupTests.HtmlParserTest.testHandlesKnownEmptyStyle`: a slash does not close an HTML tag (row 1).
- test `SwiftSoupTests.HtmlParserTest.testHandlesKnownEmptyTitle`: a slash does not close an HTML tag (row 1).
- test `SwiftSoupTests.HtmlParserTest.testHandlesUnknownNamespaceTags`: a slash does not close an HTML tag (row 1).
- test `SwiftSoupTests.HtmlParserTest.testParsesUnterminatedTextarea`: an unclosed `<title>` or `<textarea>` takes the rest of the page (row 2).
- test `SwiftSoupTests.ParserComplexityTest.testRcdataRepeatedLessThanAlphaParsesLinearly`: an unclosed `<title>` or `<textarea>` takes the rest of the page (row 2).
- test `SwiftSoupTests.RcdataMixedCaseEndTagTest.testMissingAndUnrelatedClosingTagsRetainLegacyRecovery`: an unclosed `<title>` or `<textarea>` takes the rest of the page (row 2).
- test `SwiftSoupTests.DocumentTest.testNormalisesStructure`: `<noscript>` in the head holds elements (row 3).
- test `SwiftSoupTests.HtmlParserTest.testNoImagesInNoScriptInHead`: `<noscript>` in the head holds elements (row 3).
- test `SwiftSoupTests.HtmlParserTest.testParsesUnterminatedOption`: `<select>` may hold other elements (row 4).
- test `SwiftSoupTests.AttributeParseTest.testhandlesNewLinesAndReturns`: line ends become line feeds (row 5).
- test `SwiftSoupTests.PreservedTextWhitespaceTest.testLeadingLineFeedsSurviveRebuiltHTML`: line ends become line feeds (row 5).
- test `SwiftSoupTests.HtmlParserTest.testCommentStartDashDash`: `<!---x-->` is the comment `-x` (row 6).
- test `SwiftSoupTests.TextNodeOriginalHTMLTests.testSourceRangesOnlyCoverMappedInput`: null characters in text are dropped (row 7).
- test `SwiftSoupTests.BrowserParityTest.testCasePreservingHTMLAndXMLKeepDistinctNames`: names that differ only in case are one attribute (row 8).
- test `SwiftSoupTests.HtmlStackTrackingTest.testParagraphScopeAfterRenamingAnOpenElement`: a program cannot steer the parser while it reads (row 9).
- test `SwiftSoupTests.MutationCompatibilityTest.testFragmentContextSetupCanChangeTheOpenStack`: a program cannot steer the parser while it reads (row 9).
- test `SwiftSoupTests.MutationCompatibilityTest.testSettingsCallbackCanRenameAnOpenBoundaryDuringPrivateParse`: a program cannot steer the parser while it reads (row 9).
- compile `Tests/SwiftSoupTests/FormattingStackLookupTest.swift`: calls the original's HTML parser from the inside (rows 9 and 10). Its failing tests: `testFormattingMarkersAndStackMembershipStayIndependent`, `testMembershipMatchesIdentityForEmptyAndDeepStacks`, `testPublicStackReplacementAndDuplicateReferencesAreObserved`, `testRenamedOrReparentedMembersRemainMembers`.
- compile `Tests/SwiftSoupTests/FragmentIndexConstructionTest.swift`: calls the original's HTML parser from the inside (rows 9 and 10). Its failing tests: `testManualCharacterInsertionAfterFragmentReturnInvalidatesTextPredicates`, `testManualInsertionAfterFragmentReturnCrossesAnImpliedTbody`, `testManualInsertionAfterFragmentReturnKeepsForeignOwnerDispatch`, `testManualProcessingAfterFragmentReturnInvalidatesWarmedIndexes`, `testManualProcessingAfterFragmentReturnKeepsForeignOwnerDispatch`.
- compile `Tests/SwiftSoupTests/FragmentSourceAppendTest.swift`: calls the original's HTML parser from the inside (rows 9 and 10). Its failing tests: `testFreshFragmentAppendMatchesPublicInsertionState`, `testPublicManualStackEditsKeepForeignOwnerDispatch`, `testStructuralChangeWithEmptyStackIsANoop`, `testStructuralDirtyingMatchesReferenceAcrossCoverageAndExistingFlags`, `testWarmedIndexesAndTextCachesStillInvalidate`.
- compile `Tests/SwiftSoupTests/HtmlScopeRegressionTest.swift`: calls the original's HTML parser from the inside (rows 9 and 10). Its failing tests: `testManualRenameIntoBoundaryAndDirectStackEdits`, `testManualRenameWithoutInterveningStackTruncation`, `testParserReuseResetsTrackingAfterManualMutation`, `testPrivateFragmentParsingKeepsParagraphInsideScopeBoundary`, `testPrivateTrackingMatchesCanonicalScopeAcrossEveryBoundary`.
- compile `Tests/SwiftSoupTests/ParserDepthLimitTest.swift`: calls the original's HTML parser from the inside (rows 9 and 10). Its failing tests: `testDirectOpenStackPushEnforcesThe512ElementBound`, `testFormattingDuplicatesCanReplaceAtMixedEntryLimit`, `testFormattingMarkersHaveTheSame512EntryBound`, `testFosterInsertionDepthFailureRestoresParserState`.
- compile `Tests/SwiftSoupTests/ParserStackAndXmlComplexityTest.swift`: calls the original's HTML parser from the inside (rows 9 and 10). Its failing tests: `testPreserveCaseStackTrackingAndXmlExternalStackMutationAreSafe`.

`Tests/SwiftSoupTests/RemovedParser.swift` is this fork's own: it declares the members that are gone, so that these six files compile and their other tests run. A test that calls one of them fails.

## Notice

The names, the tests, `CHANGELOG.md` and the code marked above as the original's are under the MIT licence of Jonathan Hedley (jsoup) and Nabil Chatbi (the Swift port), in `LICENSE-MIT`. `Sources/LRUCache.swift` is Nick Lockwood's, under the MIT licence too. Each file that comes from the original keeps its header.

## License

- rule.codes' own code: the AGPL 3.0 only (`LICENSE`), or the [commercial licence](https://rule.codes/licence), which is not on sale yet.
- The original's code: the MIT licence (`LICENSE-MIT`).
