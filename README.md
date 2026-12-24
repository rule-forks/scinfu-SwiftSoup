# scinfu-SwiftSoup

Building this package gives a work under the AGPL 3.0 (`LICENSE`) or under rule.codes' commercial licence, sold at https://rule.codes.

A fork of `scinfu/SwiftSoup`. Not affiliated with `scinfu`.

The API of Nabil Chatbi's [SwiftSoup](https://github.com/scinfu/SwiftSoup) 2.15.1, with the tables and rules of the HTML Standard from rule.codes' [whatwg-html](https://github.com/rule-codes/whatwg-html).

Code that is written against the original builds against this package when its manifest changes the lines below. The module is still `SwiftSoup`, and the original's own tests pass against it, unchanged.

| The original's name | What gives it here |
|---|---|
| `Entities`: the named character references of `EscapeMode.base` and `EscapeMode.extended` | `WHATWG.HTML.Tokenizer.Reference` of whatwg-html |
| The character that a numeric reference such as `&#128;` stands for | The same type, `character(numbered:)` |
| `Document.quirksMode()`, as the doctype decides it | `WHATWG.HTML.Token.Doctype.mode` of whatwg-html |
| The spelling of SVG and MathML names, such as `foreignObject` and `viewBox` | `WHATWG.HTML.Parser.Foreign` of whatwg-html |
| The locks | `NSLock` of Foundation |
| `Document`, `Element`, `Node` and the other classes of the tree, the HTML and XML parsers, the selectors, `Cleaner` and `Whitelist` | The original's code |

The parser is the original's because its behaviour is part of its API. It departs from the HTML Standard where its tests ask for that: it closes `<script />` and `<title />`, keeps the case of names when `ParseSettings` asks for it, remembers whether an attribute had a value, writes unchanged nodes back as they stood in the source, and lets a caller go on with the parser's open elements through `Parser.getTreeBuilder()`. For a parser that follows the standard, use whatwg-html itself.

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

Name the branch `main`: there are no version tags until rule.codes' packages have theirs. It builds with Swift 6.4 for Linux and for macOS, iOS, tvOS, watchOS and visionOS 27. The original's CocoaPods and Carthage files are not here: use the Swift package.

No rule.codes package depends on this one.

## License

This package's own code is under AGPL 3.0 only, in `LICENSE`. rule.codes sells a commercial licence for it at https://rule.codes. The names, the tests, `CHANGELOG.md` and the code marked above as the original's are under the MIT licence of Jonathan Hedley (jsoup) and Nabil Chatbi (the Swift port), in `LICENSE-MIT`. `Sources/LRUCache.swift` is Nick Lockwood's, under the MIT licence too. Each file that comes from the original keeps its header.
