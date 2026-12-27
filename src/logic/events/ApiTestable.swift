import Foundation

/// AltTab's API for other programs, without the parts that touch windows: docs/api.md is its description.
/// A request is a JSON object, `{"v": 1, "op": "focus", "window": 1234}`.
enum ApiRequest: Equatable {
    case hello
    case windows
    case focus(UInt32)
    case close(UInt32)
    case minimize(UInt32)
    case deminimize(UInt32)
    /// What the switcher shows from now on; nil is everything.
    case filter(WindowFilter?)

    static let version = 1
    static let ops = ["hello", "windows", "focus", "close", "minimize", "deminimize", "filter"]

    struct Failure: Error, Equatable {
        /// For programs; `message` is for people.
        enum Code: String, Codable {
            case badRequest, unsupportedVersion, unknownOp, unknownWindow, refused
        }

        let code: Code
        let message: String
    }

    static func parse(_ json: String) throws -> ApiRequest {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any] else {
            throw Failure(code: .badRequest, message: "not a JSON object")
        }
        guard let version = object["v"] as? Int, version >= 1 else { throw Failure(code: .badRequest, message: "\"v\" is missing") }
        guard version <= Self.version else { throw Failure(code: .unsupportedVersion, message: "this AltTab knows version \(Self.version)") }
        guard let op = object["op"] as? String else { throw Failure(code: .badRequest, message: "\"op\" is missing") }
        func window() throws -> UInt32 {
            guard let id = (object["window"] as? Int).flatMap(UInt32.init(exactly:)) else { throw Failure(code: .badRequest, message: "\"window\" must be a window id") }
            return id
        }
        switch op {
        case "hello": return .hello
        case "windows": return .windows
        case "focus": return .focus(try window())
        case "close": return .close(try window())
        case "minimize": return .minimize(try window())
        case "deminimize": return .deminimize(try window())
        case "filter": return .filter(try filter(object["filter"]))
        default: throw Failure(code: .unknownOp, message: "no op \"\(op)\"; this AltTab has \(ops.joined(separator: ", "))")
        }
    }

    /// `{"attribute": "project", "only": ["A"]}`, `{"attribute": "project", "except": ["A"]}`, or null.
    private static func filter(_ raw: Any?) throws -> WindowFilter? {
        guard let raw else { throw Failure(code: .badRequest, message: "\"filter\" is missing; null shows everything") }
        if raw is NSNull { return nil }
        let object = raw as? [String: Any], only = object?["only"] as? [String], except = object?["except"] as? [String]
        guard let attribute = object?["attribute"] as? String, !attribute.isEmpty, (only == nil) != (except == nil), let values = only ?? except, !values.isEmpty else {
            throw Failure(code: .badRequest, message: "\"filter\" needs \"attribute\" and either \"only\" or \"except\" with at least one value")
        }
        return WindowFilter(attribute: attribute, values: Set(values), isInverted: except != nil)
    }
}

/// A filter as the API writes it.
struct ApiFilter: Codable, Equatable {
    let attribute: String
    var only: [String]?
    var except: [String]?

    init(_ filter: WindowFilter) {
        attribute = filter.attribute
        if filter.isInverted { except = filter.values.sorted() } else { only = filter.values.sorted() }
    }
}
