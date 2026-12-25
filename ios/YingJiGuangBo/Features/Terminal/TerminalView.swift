import SwiftUI

struct TerminalView: View {
    let initialAreaCode: String

    @State private var searchText = ""
    @State private var stateFilter = ""
    @State private var resTypeFilter = ""
    @State private var areaCodeFilter = ""
    @State private var areaNameFilter = ""
    @State private var areaOptions: [OptionItem] = []
    @State private var typeOptions: [OptionItem] = []

    @State private var list: [J] = []
    @State private var total = 0
    @State private var page = 1
    @State private var loading = false
    @State private var finished = false
    @State private var loadedRaw = 0
    @State private var scrappedFound = 0
    @State private var didInit = false

    @State private var showAreaPicker = false
    @State private var detailItem: J?

    private let pageSize = 20

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField("输入终端名称/编码搜索", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .onSubmit { reload() }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color(hex: 0xF2F3F5))
                    .clipShape(Capsule())
                Button {
                    reload()
                } label: {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Theme.primary)
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 4)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        Button("全部") { stateFilter = ""; reload() }
                        Button("在线") { stateFilter = "1"; reload() }
                        Button("离线") { stateFilter = "2"; reload() }
                    } label: {
                        filterChip(stateText, stateFilter.isEmpty)
                    }
                    Menu {
                        Button("全部") { resTypeFilter = ""; reload() }
                        ForEach(typeOptions) { o in
                            Button(o.text) { resTypeFilter = o.id; reload() }
                        }
                    } label: {
                        filterChip(resTypeText, resTypeFilter.isEmpty)
                    }
                    Button {
                        showAreaPicker = true
                    } label: {
                        filterChip(areaNameFilter.isEmpty ? "区域" : areaNameFilter, areaNameFilter.isEmpty)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    if loading && list.isEmpty {
                        ProgressView().padding(.top, 60)
                    } else if list.isEmpty {
                        EmptyHint(text: "暂无终端")
                    } else {
                        ForEach(Array(list.enumerated()), id: \.offset) { idx, t in
                            terminalRow(t)
                                .onAppear {
                                    if idx == list.count - 1 && !finished && !loading {
                                        Task { await loadMore() }
                                    }
                                }
                        }
                        if finished && !list.isEmpty {
                            Text("没有更多了").font(.system(size: 12)).foregroundColor(Theme.text3).padding(.vertical, 12)
                        }
                    }
                }
                .padding(.bottom, 20)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .ecNavigationBar("终端管理")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { Task { await reloadAll() } } label: { Image(systemName: "arrow.clockwise") }
            }
        }
        .sheet(isPresented: $showAreaPicker) {
            SinglePickerSheet(title: "选择区域", options: [OptionItem(id: "", text: "全部")] + areaOptions) { o in
                areaCodeFilter = o.id
                areaNameFilter = o.id.isEmpty ? "" : o.text
                reload()
            }
        }
        .sheet(item: Binding(
            get: { detailItem.map { AnySheetItem(value: $0) } },
            set: { if $0 == nil { detailItem = nil } }
        )) { item in
            TerminalDetailSheet(t: item.value)
                .presentationDetents([.medium, .large])
        }
        .task {
            if !didInit {
                didInit = true
                if !initialAreaCode.isEmpty { areaCodeFilter = initialAreaCode; areaNameFilter = initialAreaCode }
                await loadOptions()
                await reloadAll()
            }
        }
    }

    private var stateText: String {
        switch stateFilter {
        case "1": return "在线"
        case "2": return "离线"
        default: return "状态"
        }
    }

    private var resTypeText: String {
        if resTypeFilter.isEmpty { return "类型" }
        return typeOptions.first { $0.id == resTypeFilter }?.text ?? "类型"
    }

    private func filterChip(_ text: String, _ isDefault: Bool) -> some View {
        HStack(spacing: 4) {
            Text(text).font(.system(size: 13)).foregroundColor(isDefault ? Theme.text2 : Theme.primary)
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundColor(isDefault ? Theme.text3 : Theme.primary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isDefault ? Color(hex: 0xF2F3F5) : Theme.primary.opacity(0.1))
        .clipShape(Capsule())
    }

    private func terminalRow(_ t: J) -> some View {
        Button {
            detailItem = t
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(t.strOr("ebrdtName", t.str("ebrdtCode")))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.text1)
                        .lineLimit(1)
                    Spacer()
                    let online = t.int("state") == 1
                    TagView(online ? "在线" : "离线", online ? Theme.ok : Theme.danger)
                }
                HStack {
                    Text("编码 \(t.str("ebrdtCode"))").font(.system(size: 12)).foregroundColor(Theme.text3).lineLimit(1)
                    Spacer()
                    Text(t.strOr("resTypeName", t.str("resType"))).font(.system(size: 12)).foregroundColor(Theme.text3)
                }
                HStack {
                    Text(t.str("areaName")).font(.system(size: 12)).foregroundColor(Theme.text3)
                    Spacer()
                    if !t.str("lastBeep").isEmpty {
                        Text("心跳 \(t.str("lastBeep"))").font(.system(size: 12)).foregroundColor(Theme.text3)
                    }
                }
            }
            .padding(12)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - 数据

    private func loadOptions() async {
        do {
            async let typeRes = ApiClient.shared.findSubResourceType("0300")
            async let areaRes = ApiClient.shared.getSubAreasTree()
            let (tr, ar) = try await (typeRes, areaRes)
            let types = tr.arr("data").filter { t in
                let p = t.str("parentResTypeCode")
                return p.isEmpty || p == "0300"
            }
            typeOptions = types.map { OptionItem(id: $0.str("resTypeCode"), text: $0.strOr("resTypeName", $0.str("resTypeCode"))) }
            let tree = TreeNode.parse(ar.arr("data"))
            areaOptions = TreeNode.flattenAll(tree).map { OptionItem(id: $0.id, text: $0.text) }
        } catch {
            // 选项加载失败不阻塞列表
        }
    }

    private func reloadAll() async {
        await loadOptions()
        reload()
    }

    private func reload() {
        list = []
        page = 1
        total = 0
        loadedRaw = 0
        scrappedFound = 0
        finished = false
        loading = true
        Task { await loadMore() }
    }

    private func loadMore() async {
        if loading && !list.isEmpty { return }
        loading = true
        defer { loading = false }
        do {
            let info: [String: String] = [
                "ebrdtName": searchText.trimmingCharacters(in: .whitespaces),
                "state": stateFilter,
                "resType": resTypeFilter,
                "areaCode": areaCodeFilter
            ]
            let res = try await ApiClient.shared.findEbrdt(page: page, rows: pageSize, info: info)
            let rows = res.arr("rows")
            let backendTotal = res.int("total")
            let kept = rows.filter { !Scrapped.codes.contains($0.str("ebrdtCode")) }
            loadedRaw += rows.count
            scrappedFound += rows.count - kept.count
            list.append(contentsOf: kept)
            total = max(0, backendTotal - scrappedFound)
            finished = loadedRaw >= backendTotal || rows.isEmpty
            page += 1
        } catch {
            finished = true
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }
}

// MARK: - 终端详情

struct TerminalDetailSheet: View {
    let t: J

    @Environment(\.dismiss) private var dismiss
    @State private var confirmKind: String?
    @State private var sending = false

    private var online: Bool { t.int("state") == 1 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(t.strOr("ebrdtName", t.str("ebrdtCode")))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Theme.text1)
                    Spacer()
                    TagView(online ? "在线" : "离线", online ? Theme.ok : Theme.danger)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 8)

                VStack(spacing: 0) {
                    InfoRow(label: "终端编码", value: t.str("ebrdtCode"))
                    InfoRow(label: "物理编码", value: t.str("physicsCode"))
                    InfoRow(label: "终端类型", value: t.strOr("resTypeName", t.str("resType")))
                    InfoRow(label: "所属平台", value: t.str("platformName"))
                    InfoRow(label: "所属区域", value: t.str("areaName"))
                    InfoRow(label: "经度", value: t.str("longitude"))
                    InfoRow(label: "纬度", value: t.str("latitude"))
                    InfoRow(label: "心跳时间", value: t.str("lastBeep"))
                    InfoRow(label: "安装时间", value: t.str("installationTime"))
                    InfoRow(label: "回传方式", value: t.str("isReback"))
                }
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 12)

                HStack(spacing: 12) {
                    Button("信息上报") { confirmKind = "info" }
                        .buttonStyle(SecondaryButton())
                    Button("状态上报") { confirmKind = "state" }
                        .buttonStyle(SecondaryButton())
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
            }
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .alert(item: Binding(
            get: { confirmKind.map { ConfirmKind(name: $0) } },
            set: { if $0 == nil { confirmKind = nil } }
        )) { kind in
            Alert(
                title: Text(kind.name == "info" ? "信息上报" : "状态上报"),
                message: Text("确认对终端 \(t.strOr("ebrdtName", t.str("ebrdtCode"))) 执行\(kind.name == "info" ? "信息" : "状态")上报？"),
                primaryButton: .default(Text("确定")) { Task { await send(kind.name) } },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    private func send(_ kind: String) async {
        let code = t.str("ebrdtCode")
        do {
            let res = kind == "info"
                ? try await ApiClient.shared.sendInfo(codes: code)
                : try await ApiClient.shared.sendState(codes: code)
            if res.int("status") == 200 {
                toast("操作成功")
            } else {
                toast(res.strOr("message", "操作失败"))
            }
        } catch {
            toast(error.localizedDescription)
        }
    }
}

struct ConfirmKind: Identifiable {
    let name: String
    var id: String { name }
}
