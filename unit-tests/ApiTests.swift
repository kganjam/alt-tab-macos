import XCTest

final class ApiTests: XCTestCase {
    private func failure(_ json: String) -> ApiRequest.Failure.Code? {
        do { _ = try ApiRequest.parse(json); return nil } catch { return (error as? ApiRequest.Failure)?.code }
    }

    func testEveryOpIsRead() throws {
        XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "hello"}"#), .hello)
        XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "windows", "later": true}"#), .windows, "what a later client adds is ignored")
        XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "focus", "window": 1234}"#), .focus(1234))
        XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "close", "window": 1}"#), .close(1))
        XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "minimize", "window": 2}"#), .minimize(2))
        XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "deminimize", "window": 3}"#), .deminimize(3))
        for op in ApiRequest.ops { XCTAssertNotEqual(failure(#"{"v": 1, "op": "\#(op)"}"#), .unknownOp, op) }
    }

    func testFilters() throws {
        XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "filter", "filter": null}"#), .filter(nil))
        XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "filter", "filter": {"attribute": "project", "only": ["A", "B"]}}"#),
            .filter(WindowFilter(attribute: "project", values: ["A", "B"], isInverted: false)))
        XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "filter", "filter": {"attribute": "project", "except": ["A"]}}"#),
            .filter(WindowFilter(attribute: "project", values: ["A"], isInverted: true)))
        for bad in [#"{}"#, #"{"attribute": "project"}"#, #"{"attribute": "project", "only": []}"#, #"{"only": ["A"]}"#, #"{"attribute": "", "only": ["A"]}"#,
                    #"{"attribute": "project", "only": ["A"], "except": ["B"]}"#, #"{"attribute": "project", "only": [1]}"#, #""A""#] {
            XCTAssertEqual(failure(#"{"v": 1, "op": "filter", "filter": \#(bad)}"#), .badRequest, bad)
        }
        XCTAssertEqual(failure(#"{"v": 1, "op": "filter"}"#), .badRequest, "a forgotten filter must not show everything")
    }

    func testBadRequestsSayWhy() throws {
        XCTAssertEqual(failure("--list"), .badRequest)
        XCTAssertEqual(failure("[]"), .badRequest)
        XCTAssertEqual(failure(#"{"op": "hello"}"#), .badRequest)
        XCTAssertEqual(failure(#"{"v": 1}"#), .badRequest)
        XCTAssertEqual(failure(#"{"v": 2, "op": "hello"}"#), .unsupportedVersion)
        XCTAssertEqual(failure(#"{"v": 1, "op": "explode"}"#), .unknownOp)
        for window in ["-1", "\"7\"", "4294967296", "1.5"] { XCTAssertEqual(failure(#"{"v": 1, "op": "focus", "window": \#(window)}"#), .badRequest, window) }
        XCTAssertEqual(failure(#"{"v": 1, "op": "focus"}"#), .badRequest)
    }

    func testAFilterIsWrittenAsItIsRead() throws {
        for filter in [WindowFilter(attribute: "project", values: ["B", "A"], isInverted: false), WindowFilter(attribute: "machine", values: ["C"], isInverted: true)] {
            let json = String(data: try JSONEncoder().encode(ApiFilter(filter)), encoding: .utf8)!
            XCTAssertEqual(try ApiRequest.parse(#"{"v": 1, "op": "filter", "filter": \#(json)}"#), .filter(filter), json)
        }
    }
}
