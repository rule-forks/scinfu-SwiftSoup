import Foundation
import SwiftSoup

Same(
    make: { random in Page(&random) },
    show: { page in page.shown },
    causes: Page.causes,
    operations: [
        ("read", { page in try Reading.tree(page.document()) }),
        ("text", { page in try Reading.text(page.document()) }),
        ("select", { page in try Reading.found(page.selectors, in: page.document()) }),
        ("write", { page in try Reading.written(page.output, page.document()) }),
        ("read again", { page in try Reading.again(page) }),
        ("edit", { page in try Reading.edited(page) }),
        ("fragment", { page in try Reading.fragment(page) }),
        ("clean", { page in try Cleaning.all(page) }),
    ]
).run()
