import Foundation

/// 平台接口返回的非强类型 JSON 字典（字段名随源系统，用字典+取值助手更稳）
typealias J = [String: Any]

extension Dictionary where Key == String, Value == Any {
    func str(_ k: String) -> String {
        guard let v = self[k], !(v is NSNull) else { return "" }
        if let s = v as? String { return s }
        if let b = v as? Bool { return b ? "true" : "false" }
        if let n = v as? NSNumber {
            let d = n.doubleValue
            if d == d.rounded() && abs(d) < 9_000_000_000_000_000 {
                return String(n.int64Value)
            }
            return n.stringValue
        }
        return ""
    }

    func strOr(_ k: String, _ fallback: String) -> String {
        let s = str(k)
        return s.isEmpty ? fallback : s
    }

    func int(_ k: String) -> Int {
        guard let v = self[k], !(v is NSNull) else { return 0 }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) ?? Int(Double(s) ?? 0) }
        return 0
    }

    func intOrNil(_ k: String) -> Int? {
        guard let v = self[k], !(v is NSNull) else { return nil }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) }
        return nil
    }

    func double(_ k: String) -> Double {
        guard let v = self[k], !(v is NSNull) else { return 0 }
        if let n = v as? NSNumber { return n.doubleValue }
        if let s = v as? String { return Double(s) ?? 0 }
        return 0
    }

    func bool(_ k: String) -> Bool {
        guard let v = self[k] else { return false }
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = v as? String { return s == "true" || s == "1" }
        return false
    }

    func arr(_ k: String) -> [J] {
        guard let raw = self[k] as? [Any] else { return [] }
        return raw.compactMap { $0 as? J }
    }

    func obj(_ k: String) -> J {
        if let d = self[k] as? J { return d }
        return [:]
    }

    func has(_ k: String) -> Bool {
        guard let v = self[k] else { return false }
        return !(v is NSNull)
    }
}

/// 树节点（区域树、事件类型树、媒资节目树通用）
struct TreeNode: Identifiable, Hashable {
    let id: String
    let text: String
    let children: [TreeNode]
    /// 节点原始字段（媒资文件等需要 fileName/filePath/fileSize/showFlag 等）
    let raw: J

    static func == (lhs: TreeNode, rhs: TreeNode) -> Bool {
        lhs.id == rhs.id && lhs.text == rhs.text && lhs.children.count == rhs.children.count
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(text)
    }

    /// 把后端树转成 TreeNode（text 优先 text，其次 name/areaName；id 优先 id，其次 code/areaCode）
    static func parse(_ nodes: [J]) -> [TreeNode] {
        nodes.map { n in
            let id = n.strOr("id", n.strOr("areaCode", n.strOr("resTypeCode", n.str("code"))))
            let text = n.strOr("text", n.strOr("areaName", n.strOr("name", n.str("label"))))
            let kids = parse(n.arr("children"))
            return TreeNode(id: id, text: text, children: kids, raw: n)
        }
    }

    /// 展平所有叶子/全部节点
    func flatten(includeSelf: Bool = true, acc: inout [TreeNode]) {
        if includeSelf { acc.append(self) }
        for c in children { c.flatten(includeSelf: includeSelf, acc: &acc) }
    }

    static func flattenAll(_ nodes: [TreeNode]) -> [TreeNode] {
        var acc: [TreeNode] = []
        for n in nodes { n.flatten(includeSelf: true, acc: &acc) }
        return acc
    }
}

/// 把树转成「id -> 名称」和「子节点列表」
enum TreeUtil {
    static func nameMap(_ nodes: [TreeNode]) -> [String: String] {
        var m: [String: String] = [:]
        for n in TreeNode.flattenAll(nodes) { m[n.id] = n.text }
        return m
    }

    /// 收集媒资文件节点（有 fileName 的节点为文件，否则下钻 children）
    static func collectFiles(_ nodes: [TreeNode], acc: inout [TreeNode]) {
        for n in nodes {
            if !n.raw.str("fileName").isEmpty {
                acc.append(n)
            } else if !n.children.isEmpty {
                collectFiles(n.children, acc: &acc)
            }
        }
    }
}
