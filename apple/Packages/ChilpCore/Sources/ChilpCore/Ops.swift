import Foundation

public enum Ops {
    static func cleanName(_ n: String) -> String {
        let collapsed = n.split(separator: " ").joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard let first = collapsed.first else { return "" }
        return String(first).uppercased() + collapsed.dropFirst()
    }

    static func sortGrouped(_ items: [Item]) -> [Item] {
        // stable sort by section rank
        items.enumerated().sorted { a, b in
            let ra = Sections.rank(a.element.section), rb = Sections.rank(b.element.section)
            return ra == rb ? a.offset < b.offset : ra < rb
        }.map { $0.element }
    }

    /// Apply a list of ops. Anything that refers to an item that does not exist,
    /// or would lose items, is rejected rather than guessed. The model is untrusted input.
    public static func apply(_ ops: [Op], to state: ListState, history: [ListState] = []) -> OpResult {
        var cur = state
        var applied: [Op] = []
        var rejected: [Rejection] = []
        var hist = history

        func snapshot() {
            hist.append(cur)
            if hist.count > 50 { hist.removeFirst() }
        }

        for op in ops {
            switch op {
            case .add(let newItems):
                if newItems.isEmpty { rejected.append(Rejection(op: op, reason: "nothing to add")); break }
                snapshot()
                for raw in newItems {
                    let name = cleanName(raw.name)
                    if name.isEmpty { continue }
                    if let i = cur.items.firstIndex(where: { Fuzzy.similarity(name, $0.name) == 1 }) {
                        if let q = raw.qty, !q.isEmpty { cur.items[i].qty = q }
                        cur.items[i].checked = false
                        continue
                    }
                    var item = Item(name: name, qty: (raw.qty?.isEmpty == false) ? raw.qty : nil)
                    if cur.grouped { item.section = Sections.sectionFor(name) }
                    cur.items.append(item)
                }
                if cur.grouped { cur.items = sortGrouped(cur.items) }
                applied.append(op)

            case .check(let refs), .uncheck(let refs), .remove(let refs):
                var targets: [Item] = []
                var problems: [String] = []
                for ref in refs {
                    let r = Fuzzy.resolveItem(ref, in: cur.items)
                    if let it = r.item { targets.append(it) }
                    else if !r.ambiguous.isEmpty { problems.append("\"\(ref)\" could be " + r.ambiguous.map { $0.name }.joined(separator: " or ")) }
                    else { problems.append("\"\(ref)\" is not on the list") }
                }
                if targets.isEmpty { rejected.append(Rejection(op: op, reason: problems.isEmpty ? "no items" : problems.joined(separator: "; "))); break }
                snapshot()
                let ids = Set(targets.map { $0.id })
                switch op {
                case .remove: cur.items.removeAll { ids.contains($0.id) }
                case .check: for i in cur.items.indices where ids.contains(cur.items[i].id) { cur.items[i].checked = true }
                default: for i in cur.items.indices where ids.contains(cur.items[i].id) { cur.items[i].checked = false }
                }
                let names = targets.map { $0.name }
                switch op {
                case .check: applied.append(.check(names))
                case .uncheck: applied.append(.uncheck(names))
                default: applied.append(.remove(names))
                }
                if !problems.isEmpty { rejected.append(Rejection(op: op, reason: problems.joined(separator: "; "))) }

            case .rename(let from, let to, let qty):
                let r = Fuzzy.resolveItem(from, in: cur.items)
                guard let it = r.item, let i = cur.items.firstIndex(where: { $0.id == it.id }) else {
                    rejected.append(Rejection(op: op, reason: "\"\(from)\" is not on the list")); break
                }
                snapshot()
                cur.items[i].name = cleanName(to)
                if let qty, !qty.isEmpty { cur.items[i].qty = qty }
                if cur.grouped { cur.items[i].section = Sections.sectionFor(cur.items[i].name); cur.items = sortGrouped(cur.items) }
                applied.append(op)

            case .move(let ref, let to):
                let r = Fuzzy.resolveItem(ref, in: cur.items)
                guard let it = r.item else { rejected.append(Rejection(op: op, reason: "\"\(ref)\" is not on the list")); break }
                snapshot()
                let rest = cur.items.filter { $0.id != it.id }
                cur.items = to == .top ? [it] + rest : rest + [it]
                cur.grouped = false
                applied.append(op)

            case .regroup(let by):
                snapshot()
                let before = cur.items.count
                if by == .section {
                    cur.items = sortGrouped(cur.items.map { var c = $0; c.section = Sections.sectionFor($0.name); return c })
                    cur.grouped = true
                } else {
                    cur.items = cur.items.map { var c = $0; c.section = nil; return c }
                    cur.grouped = false
                }
                if cur.items.count != before { // the contract, even if it cannot happen here
                    cur = hist.removeLast()
                    rejected.append(Rejection(op: op, reason: "regroup would lose items")); break
                }
                applied.append(op)

            case .clear:
                snapshot()
                cur.items = []
                applied.append(op)

            case .undo:
                guard let prev = hist.popLast() else { rejected.append(Rejection(op: op, reason: "nothing to undo")); break }
                cur = prev
                applied.append(op)

            case .noop:
                applied.append(op)
            }
        }
        return OpResult(state: cur, applied: applied, rejected: rejected, history: hist)
    }

    /// One change to a list, said back in a few words.
    public static func told(_ op: Op) -> String? {
        func few(_ n: [String]) -> String {
            switch n.count {
            case 0: return ""
            case 1: return n[0]
            case 2: return n[0] + " and " + n[1]
            default: return n[0] + ", " + n[1] + " and \(n.count - 2) more"
            }
        }
        switch op {
        case .add(let items): return "Added " + few(items.map { $0.name })
        case .check(let n): return "Ticked " + few(n)
        case .uncheck(let n): return "Unticked " + few(n)
        case .remove(let n): return "Removed " + few(n)
        case .rename(let a, let b, _): return "Changed \(a) to \(b)"
        case .move(let item, let to): return "Moved \(item) to the \(to.rawValue)"
        case .regroup(let by): return by == .section ? "Sorted the list" : "Back in spoken order"
        case .clear: return "Cleared the list"
        case .undo, .noop: return nil
        }
    }

    /// Compact text form of the list for the model prompt.
    public static func listForPrompt(_ state: ListState) -> String {
        if state.items.isEmpty { return "(empty)" }
        return state.items.enumerated().map { n, i in
            "\(n + 1). \(i.checked ? "[x]" : "[ ]") \(i.name)" + (i.qty.map { " (\($0))" } ?? "")
        }.joined(separator: "\n")
    }
}
