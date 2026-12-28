import Foundation

public struct Item: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var qty: String?
    public var checked: Bool
    public var section: String?

    public init(id: String = Item.newId(), name: String, qty: String? = nil, checked: Bool = false, section: String? = nil) {
        self.id = id; self.name = name; self.qty = qty; self.checked = checked; self.section = section
    }

    public static func newId() -> String { UUID().uuidString.lowercased() }
}

public struct ListState: Codable, Equatable, Sendable {
    public var title: String
    public var items: [Item]
    public var grouped: Bool

    public init(title: String = "Grocery list", items: [Item] = [], grouped: Bool = false) {
        self.title = title; self.items = items; self.grouped = grouped
    }
}

public struct NewItem: Equatable, Sendable {
    public var name: String
    public var qty: String?
    public init(name: String, qty: String? = nil) { self.name = name; self.qty = qty }
}

public enum MoveTarget: String, Codable, Sendable { case top, bottom }
public enum GroupBy: String, Codable, Sendable { case section = "section", flat = "none" }

/// The only thing the model is allowed to emit: a short list of operations.
public enum Op: Equatable, Sendable {
    case add([NewItem])
    case check([String])
    case uncheck([String])
    case remove([String])
    case rename(from: String, to: String, qty: String? = nil)
    case move(item: String, to: MoveTarget)
    case regroup(by: GroupBy)
    case clear
    case undo
    case noop(reason: String?)

    public var kind: String {
        switch self {
        case .add: return "add"
        case .check: return "check"
        case .uncheck: return "uncheck"
        case .remove: return "remove"
        case .rename: return "rename"
        case .move: return "move"
        case .regroup: return "regroup"
        case .clear: return "clear"
        case .undo: return "undo"
        case .noop: return "noop"
        }
    }
}

public struct Rejection: Equatable, Sendable {
    public var op: Op
    public var reason: String
}

public struct OpResult: Sendable {
    public var state: ListState
    public var applied: [Op]
    public var rejected: [Rejection]
    public var history: [ListState]
}

public enum Source: String, Codable, Sendable { case code, model }

public struct Timing: Codable, Sendable {
    public var sttMs: Int?
    public var routeMs: Int?
    public var modelMs: Int?
    public var totalMs: Int
    public var source: Source
    public init(sttMs: Int? = nil, routeMs: Int? = nil, modelMs: Int? = nil, totalMs: Int, source: Source) {
        self.sttMs = sttMs; self.routeMs = routeMs; self.modelMs = modelMs; self.totalMs = totalMs; self.source = source
    }
}
