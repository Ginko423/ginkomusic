import Foundation

struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

func expect(
    _ condition: @autoclosure () -> Bool,
    _ message: String,
    file: StaticString = #fileID,
    line: UInt = #line
) throws {
    guard condition() else {
        throw TestFailure(description: "\(file):\(line): \(message)")
    }
}

struct TestCase: Sendable {
    let name: String
    let body: @Sendable () async throws -> Void
}

func runTests(_ tests: [TestCase]) async {
    var failed = 0
    for test in tests {
        do {
            try await test.body()
            print("PASS \(test.name)")
        } catch {
            failed += 1
            print("FAIL \(test.name): \(error)")
        }
    }
    print("\(tests.count - failed)/\(tests.count) tests passed")
    if failed > 0 {
        exit(1)
    }
}
