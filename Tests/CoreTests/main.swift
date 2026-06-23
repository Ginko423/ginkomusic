import Foundation

await runTests(
    musicDomainTests + libraryCoreTests + playerCoreTests
        + storageAndSourceTests + presentationTests + persistenceTests
)
