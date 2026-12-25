import SwiftUI

/// 多选树（区域选择）：勾选父节点会连带勾选全部子节点；确认返回按树顺序排列的 id 与名称
struct TreePickerSheet: View {
    let title: String
    let options: [TreeNode]
    let initial: Set<String>
    let defaultExpandDepth: Int
    let onConfirm: ([String], [String]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String> = []
    @State private var expanded: Set<String> = []

    init(
        title: String,
        options: [TreeNode],
        initial: Set<String> = [],
        defaultExpandDepth: Int = 1,
        onConfirm: @escaping ([String], [String]) -> Void
    ) {
        self.title = title
        self.options = options
        self.initial = initial
        self.defaultExpandDepth = defaultExpandDepth
        self.onConfirm = onConfirm
    }

    private struct Row: Identifiable {
        let id: String
        let node: TreeNode
        let depth: Int
    }

    private var rows: [Row] {
        var out: [Row] = []
        func walk(_ nodes: [TreeNode], _ depth: Int) {
            for n in nodes {
                out.append(Row(id: "\(depth)-\(n.id)", node: n, depth: depth))
                if expanded.contains(n.id) {
                    walk(n.children, depth + 1)
                }
            }
        }
        walk(options, 0)
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.text1)
                Spacer()
                Button("清空") { selected.removeAll() }.font(.system(size: 13)).foregroundColor(Theme.primary)
                Button("全选") { selectAll() }.font(.system(size: 13)).foregroundColor(Theme.primary)
                Button(expanded.isEmpty ? "展开" : "收起") { toggleExpandAll() }.font(.system(size: 13)).foregroundColor(Theme.text2)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider()

            if options.isEmpty {
                EmptyHint(text: "暂无区域数据")
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(rows) { r in
                            nodeRow(r)
                        }
                    }
                }
            }

            Divider()
            Button("确定（已选 \(selected.count) 项）") {
                var ids: [String] = []
                var texts: [String] = []
                collect(options, &ids, &texts)
                onConfirm(ids, texts)
                dismiss()
            }
            .buttonStyle(PrimaryButton())
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Theme.bg)
        .onAppear {
            selected = initial
            expanded.removeAll()
            expandToDepth(options, defaultExpandDepth)
        }
    }

    @ViewBuilder
    private func nodeRow(_ r: Row) -> some View {
        let hasChildren = !r.node.children.isEmpty
        let checked = selected.contains(r.node.id)
        let indet = isIndeterminate(r.node)
        HStack(spacing: 8) {
            if hasChildren {
                Button {
                    if expanded.contains(r.node.id) { expanded.remove(r.node.id) } else { expanded.insert(r.node.id) }
                } label: {
                    Image(systemName: expanded.contains(r.node.id) ? "chevron.down" : "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.text3)
                        .frame(width: 20, height: 28)
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.frame(width: 20, height: 1)
            }
            Button {
                setChecked(r.node, !checked)
            } label: {
                Image(systemName: checked ? "checkmark.square.fill" : (indet ? "minus.square.fill" : "square"))
                    .font(.system(size: 18))
                    .foregroundColor(checked || indet ? Theme.primary : Color(hex: 0xC8C9CC))
            }
            .buttonStyle(.plain)
            Text(r.node.text)
                .font(.system(size: 14))
                .foregroundColor(Theme.text1)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.leading, CGFloat(r.depth) * 16 + 10)
        .padding(.trailing, 12)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .overlay(Divider().padding(.leading, CGFloat(r.depth) * 16 + 10), alignment: .bottom)
    }

    private func setChecked(_ node: TreeNode, _ on: Bool) {
        if on { selected.insert(node.id) } else { selected.remove(node.id) }
        for c in node.children { setChecked(c, on) }
    }

    private func selectAll() {
        for n in options { setChecked(n, true) }
    }

    private func collect(_ nodes: [TreeNode], _ ids: inout [String], _ texts: inout [String]) {
        for n in nodes {
            if selected.contains(n.id) {
                ids.append(n.id)
                texts.append(n.text)
            }
            collect(n.children, &ids, &texts)
        }
    }

    private func expandToDepth(_ nodes: [TreeNode], _ depth: Int) {
        if depth < 0 { return }
        for n in nodes where !n.children.isEmpty {
            expanded.insert(n.id)
            expandToDepth(n.children, depth - 1)
        }
    }

    private func toggleExpandAll() {
        let allFlat = TreeNode.flattenAll(options).filter { !$0.children.isEmpty }
        let allExpanded = allFlat.allSatisfy { expanded.contains($0.id) }
        expanded.removeAll()
        if !allExpanded {
            for n in allFlat { expanded.insert(n.id) }
        } else {
            expandToDepth(options, defaultExpandDepth)
        }
    }

    private func allDescSelected(_ node: TreeNode) -> Bool {
        if node.children.isEmpty { return selected.contains(node.id) }
        return node.children.allSatisfy { allDescSelected($0) }
    }

    private func anyDescSelected(_ node: TreeNode) -> Bool {
        if selected.contains(node.id) { return true }
        return node.children.contains { anyDescSelected($0) }
    }

    private func isIndeterminate(_ node: TreeNode) -> Bool {
        if node.children.isEmpty || selected.contains(node.id) { return false }
        let all = allDescSelected(node)
        let any = node.children.contains { anyDescSelected($0) }
        return !all && any
    }
}

/// 级联单选（事件类型树）：逐级下钻，点叶子节点后回调 id + 路径文本
struct CascaderSheet: View {
    let title: String
    let nodes: [TreeNode]
    let onSelect: (_ id: String, _ pathText: String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var path: [TreeNode] = []

    private var current: [TreeNode] {
        path.last?.children ?? nodes
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if !path.isEmpty {
                    Button {
                        path.removeLast()
                    } label: {
                        Image(systemName: "chevron.left").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.primary)
                        Text("返回").font(.system(size: 14)).foregroundColor(Theme.primary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text(path.isEmpty ? title : (path.map { $0.text }.joined(separator: " / ")))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.text1)
                    .lineLimit(1)
                Spacer()
                Button("关闭") { dismiss() }.font(.system(size: 14)).foregroundColor(Theme.text3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            Divider()
            if current.isEmpty {
                EmptyHint(text: "暂无可选项")
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(current) { n in
                            Button {
                                if n.children.isEmpty {
                                    let full = (path.map { $0.text } + [n.text]).joined(separator: " / ")
                                    onSelect(n.id, full)
                                    dismiss()
                                } else {
                                    path.append(n)
                                }
                            } label: {
                                HStack {
                                    Text(n.text).font(.system(size: 14)).foregroundColor(Theme.text1)
                                    Spacer()
                                    if !n.children.isEmpty {
                                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0xC8C9CC))
                                    }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 13)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .background(Color.white)
                            .overlay(Divider().padding(.leading, 14), alignment: .bottom)
                        }
                    }
                }
            }
        }
        .background(Theme.bg)
    }
}

struct OptionItem: Identifiable, Hashable {
    let id: String
    let text: String
    var extra: String = ""
}

/// 单选列表（级别、通道、播出方式等）
struct SinglePickerSheet: View {
    let title: String
    let options: [OptionItem]
    let onSelect: (OptionItem) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.text1)
                Spacer()
                Button("关闭") { dismiss() }.font(.system(size: 14)).foregroundColor(Theme.text3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            Divider()
            if options.isEmpty {
                EmptyHint(text: "暂无可选项")
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(options) { o in
                            Button {
                                onSelect(o)
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(o.text).font(.system(size: 14)).foregroundColor(Theme.text1)
                                        if !o.extra.isEmpty {
                                            Text(o.extra).font(.system(size: 12)).foregroundColor(Theme.text3)
                                        }
                                    }
                                    Spacer()
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .background(Color.white)
                            .overlay(Divider().padding(.leading, 14), alignment: .bottom)
                        }
                    }
                }
            }
        }
        .background(Theme.bg)
    }
}

/// 多选列表（媒资/节目多选，可试听）
struct MultiPickerSheet: View {
    let title: String
    let options: [TreeNode]
    let initial: Set<String>
    var onPreview: ((TreeNode) -> Void)? = nil
    let onConfirm: (Set<String>) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String> = []

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(Theme.text1)
                Spacer()
                Button("关闭") { dismiss() }.font(.system(size: 14)).foregroundColor(Theme.text3)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            Divider()
            AudioBar()
            if options.isEmpty {
                EmptyHint(text: "暂无资源")
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(options) { m in
                            let on = selected.contains(m.id)
                            HStack(spacing: 10) {
                                Button {
                                    if on { selected.remove(m.id) } else { selected.insert(m.id) }
                                } label: {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 20))
                                        .foregroundColor(on ? Theme.primary : Color(hex: 0xC8C9CC))
                                }
                                .buttonStyle(.plain)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(m.raw.strOr("fileName", m.text))
                                        .font(.system(size: 14))
                                        .foregroundColor(Theme.text1)
                                        .lineLimit(1)
                                    let size = m.raw.int("fileSize")
                                    if size > 0 {
                                        Text(Fmt.size(size)).font(.system(size: 12)).foregroundColor(Theme.text3)
                                    }
                                }
                                Spacer()
                                if let onPreview = onPreview {
                                    Button {
                                        let path = m.raw.strOr("filePathShow", m.raw.str("filePath"))
                                        if let p = Self.audioPath(from: m.raw) {
                                            onPreview(m)
                                            AudioController.shared.toggle(path: p, title: m.raw.strOr("fileName", m.text))
                                        } else {
                                            _ = path
                                            toast("无音频可试听")
                                        }
                                    } label: {
                                        Image(systemName: "play.circle").font(.system(size: 22)).foregroundColor(Theme.primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                            .background(on ? Theme.primary.opacity(0.06) : Color.white)
                            .overlay(Divider().padding(.leading, 14), alignment: .bottom)
                        }
                    }
                }
            }
            Divider()
            Button("确定（已选 \(selected.count) 项）") {
                onConfirm(selected)
                dismiss()
            }
            .buttonStyle(PrimaryButton())
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Theme.bg)
        .onAppear { selected = initial }
    }

    /// 从媒资节点提取可访问的音频路径：
    /// 1) filePathShow（如 /AuxFile/MEDIA/1/x.MP3）→ /emergency + 路径
    /// 2) filePath 里 "AuxFile\..." 片段 → /emergency/AuxFile/...
    static func audioPath(from raw: J) -> String? {
        let show = raw.str("filePathShow")
        if show.hasPrefix("/") {
            return "/emergency" + show
        }
        let full = raw.str("filePath")
        if let r = full.range(of: "AuxFile", options: [.caseInsensitive]) {
            let sub = String(full[r.lowerBound...]).replacingOccurrences(of: "\\", with: "/")
            return "/emergency/" + sub
        }
        return nil
    }
}

/// 从后端裸路径（如 D:\...\data\AuxFile\MEDIA\1\x.mp3）提取 /emergency/AuxFile/... 可访问路径
func auxPathFromRaw(_ raw: String) -> String? {
    guard !raw.isEmpty, let r = raw.range(of: "AuxFile", options: [.caseInsensitive]) else { return nil }
    let sub = String(raw[r.lowerBound...]).replacingOccurrences(of: "\\", with: "/")
    return "/emergency/" + sub
}
