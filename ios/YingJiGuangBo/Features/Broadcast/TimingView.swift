import SwiftUI

struct TimingView: View {
    @State private var list: [J] = []
    @State private var page = 1
    @State private var loading = false
    @State private var finished = false
    @State private var loaded = false

    @State private var channels: [OptionItem] = []
    @State private var programFiles: [TreeNode] = []
    @State private var areaTree: [TreeNode] = []

    @State private var showAdd = false
    @State private var delItem: J?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Button {
                    showAdd = true
                } label: {
                    Label("新增定时节目", systemImage: "plus")
                }
                .buttonStyle(PrimaryButton())
                .padding(.horizontal, 12)
                .padding(.top, 10)

                if loading && list.isEmpty {
                    ProgressView().padding(.top, 40)
                } else if list.isEmpty && finished {
                    EmptyHint(text: "暂无定时节目")
                } else {
                    ForEach(Array(list.enumerated()), id: \.offset) { idx, t in
                        taskRow(t)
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
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .task {
            if !loaded {
                loaded = true
                await loadBase()
                reload()
            }
        }
        .sheet(isPresented: $showAdd) {
            AddTimingSheet(
                channels: channels,
                programFiles: programFiles,
                areaTree: areaTree,
                onSaved: { reload() }
            )
            .presentationDetents([.large])
        }
        .alert("删除定时节目", isPresented: Binding(
            get: { delItem != nil },
            set: { if !$0 { delItem = nil } }
        )) {
            Button("取消", role: .cancel) { delItem = nil }
            Button("确定") {
                if let t = delItem { delItem = nil; Task { await doDelete(t) } }
            }
        } message: {
            Text("确认删除「\(delItem?.str("programName") ?? "")」？")
        }
    }

    private func taskRow(_ t: J) -> some View {
        let useFlag = t.int("useFlag")
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(t.str("programName"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.text1)
                    .lineLimit(1)
                Spacer()
                TagView(useFlag == 1 ? "启用" : "停用", useFlag == 1 ? Theme.ok : Theme.text3)
            }
            HStack {
                Text(brdTypeText(t.str("brdType"))).font(.system(size: 12)).foregroundColor(Theme.text3)
                Spacer()
                Text("\(t.str("startTime")) ~ \(t.str("endTime"))").font(.system(size: 12)).foregroundColor(Theme.text3)
            }
            HStack {
                Text(weekText(t)).font(.system(size: 12)).foregroundColor(Theme.text3)
                Spacer()
                Text("音量 \(t.str("volume"))").font(.system(size: 12)).foregroundColor(Theme.text3)
            }
            HStack(spacing: 10) {
                Spacer()
                if !t.str("mediaFilePath").isEmpty {
                    Button("试听") { Task { await preview(t) } }.buttonStyle(SecondaryButton())
                }
                Button(useFlag == 1 ? "停用" : "启用") {
                    Task { await toggleState(t, to: useFlag == 1 ? 0 : 1) }
                }
                .buttonStyle(SecondaryButton(color: useFlag == 1 ? Theme.warn : Theme.ok))
                Button("删除") { delItem = t }.buttonStyle(SecondaryButton(color: Theme.danger))
            }
            .padding(.top, 2)
            AudioBar()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.top, 8)
    }

    private func brdTypeText(_ t: String) -> String {
        switch t {
        case "1": return "节目库播出"
        case "2": return "文转语播出"
        case "3": return "输入通道播出"
        default: return "未知"
        }
    }

    private func weekText(_ t: J) -> String {
        let flags: [(String, String)] = [
            ("sundayFlag", "日"), ("mondayFlag", "一"), ("tuesdayFlag", "二"), ("wednesdayFlag", "三"),
            ("thursdayFlag", "四"), ("fridayFlag", "五"), ("saturdayFlag", "六")
        ]
        let days = flags.filter { t.int($0.0) == 1 }.map { $0.1 }
        if days.isEmpty { return "未设置" }
        if days.count == 7 { return "每天" }
        return "周" + days.joined(separator: "/")
    }

    private func loadBase() async {
        do {
            async let ch = ApiClient.shared.findAllInChannel()
            async let pr = ApiClient.shared.mediaProgramTree()
            async let ar = ApiClient.shared.orgByMeContainEbrdtCode()
            let (chRes, prRes, arRes) = try await (ch, pr, ar)
            channels = chRes.arr("data").map { OptionItem(id: $0.str("id"), text: $0.strOr("text", $0.str("name"))) }
            var files: [TreeNode] = []
            TreeUtil.collectFiles(TreeNode.parse(prRes.arr("data")), acc: &files)
            programFiles = files
            areaTree = TreeNode.parse(arRes.arr("data"))
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func reload() {
        list = []
        page = 1
        finished = false
        loading = true
        Task { await loadMore() }
    }

    private func loadMore() async {
        if loading && !list.isEmpty { return }
        loading = true
        defer { loading = false }
        do {
            let res = try await ApiClient.shared.findDailyBrdTask(page: page, rows: 20)
            let rows = res.arr("rows")
            list.append(contentsOf: rows)
            finished = list.count >= res.int("total") || rows.isEmpty
            page += 1
        } catch {
            finished = true
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func toggleState(_ t: J, to flag: Int) async {
        do {
            let res = try await ApiClient.shared.updateState(taskId: t.str("taskId"), useFlag: flag)
            if res.int("status") == 1 {
                toast(flag == 1 ? "已启用" : "已停用")
                reload()
            } else {
                toast("操作失败")
            }
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func doDelete(_ t: J) async {
        do {
            let res = try await ApiClient.shared.delTimingInfo(t.str("taskId"))
            if res.int("status") == 1 {
                toast("已删除")
                reload()
            } else {
                toast("删除失败")
            }
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func preview(_ t: J) async {
        var candidates: [String] = []
        let path = t.str("mediaFilePath")
        if let res = try? await ApiClient.shared.findElementPrograms(path) {
            let rows = res.arr("rows")
            if let d = rows.first?.str("auxDigest"), !d.isEmpty {
                candidates.append("/emergency" + d)
            }
        }
        if let fb = auxPathFromRaw(path), !candidates.contains(fb) {
            candidates.append(fb)
        }
        guard !candidates.isEmpty else {
            toast("未找到音频")
            return
        }
        AudioController.shared.toggleCandidates(candidates, title: t.strOr("programName", "节目音频"))
    }
}

// MARK: - 新增定时节目

struct AddTimingSheet: View {
    let channels: [OptionItem]
    let programFiles: [TreeNode]
    let areaTree: [TreeNode]
    let onSaved: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var programName = ""
    @State private var programSource = "1"
    @State private var text = ""
    @State private var programIds: [String] = []
    @State private var programPaths: [String] = []
    @State private var channelId = ""
    @State private var areaCode = ""
    @State private var areaName = ""
    @State private var startDate = Date()
    @State private var endDate = Date().addingTimeInterval(600)
    @State private var volume: Double = 50
    @State private var week: Set<String> = []

    @State private var showSource = false
    @State private var showProgram = false
    @State private var showChannel = false
    @State private var showArea = false
    @State private var saving = false

    private let weekList: [(label: String, value: String)] = [
        ("日", "0"), ("一", "1"), ("二", "2"), ("三", "3"), ("四", "4"), ("五", "5"), ("六", "6")
    ]

    private var sourceText: String {
        switch programSource {
        case "1": return "节目库播出"
        case "2": return "文转语播出"
        case "3": return "输入通道播出"
        default: return ""
        }
    }
    private var programText: String {
        programFiles.filter { programIds.contains($0.id) }.map { $0.raw.strOr("fileName", $0.text) }.joined(separator: "、")
    }
    private var channelText: String {
        channels.first { $0.id == channelId }?.text ?? ""
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 0) {
                    SectionCard(title: "节目信息") {
                        FieldRow(label: "节目名称") {
                            TextField("请输入节目名称", text: $programName).font(.system(size: 14))
                        }
                        PickerRow(label: "播出方式", value: sourceText, placeholder: "请选择播出方式") { showSource = true }
                        if programSource == "1" {
                            PickerRow(label: "选择节目", value: programText, placeholder: "请选择节目(可多选)") { showProgram = true }
                        } else if programSource == "2" {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("播报文本").font(.system(size: 14)).foregroundColor(Theme.text2)
                                TextEditor(text: $text)
                                    .font(.system(size: 14))
                                    .frame(minHeight: 80, maxHeight: 120)
                                    .padding(6)
                                    .background(Color(hex: 0xF7F8FA))
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                        } else {
                            PickerRow(label: "输入通道", value: channelText, placeholder: "请选择通道") { showChannel = true }
                        }
                        PickerRow(label: "播发区域", value: areaName, placeholder: "请选择播发区域") { showArea = true }
                        FieldRow(label: "开始时间") {
                            DatePicker("", selection: $startDate, displayedComponents: .hourAndMinute).labelsHidden()
                            Spacer()
                        }
                        FieldRow(label: "结束时间") {
                            DatePicker("", selection: $endDate, displayedComponents: .hourAndMinute).labelsHidden()
                            Spacer()
                        }
                        HStack(spacing: 10) {
                            Text("音量").font(.system(size: 14)).foregroundColor(Theme.text2).frame(width: 86, alignment: .leading)
                            Slider(value: $volume, in: 0...100, step: 5).tint(Theme.primary)
                            Text("\(Int(volume))").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.primary).frame(width: 34, alignment: .trailing)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)

                        VStack(alignment: .leading, spacing: 8) {
                            Text("播发周期").font(.system(size: 14)).foregroundColor(Theme.text2)
                            HStack(spacing: 6) {
                                ForEach(weekList, id: \.value) { w in
                                    let on = week.contains(w.value)
                                    Button {
                                        if on { week.remove(w.value) } else { week.insert(w.value) }
                                    } label: {
                                        Text(w.label)
                                            .font(.system(size: 14, weight: on ? .semibold : .regular))
                                            .foregroundColor(on ? .white : Theme.text2)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 8)
                                            .background(on ? Theme.primary : Color(hex: 0xF2F3F5))
                                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }

                    Button {
                        Task { await save() }
                    } label: {
                        if saving {
                            HStack(spacing: 8) { ProgressView().tint(.white); Text("保存中...") }
                        } else {
                            Text("保存")
                        }
                    }
                    .buttonStyle(PrimaryButton())
                    .disabled(saving)
                    .padding(.horizontal, 12)
                    .padding(.top, 16)
                }
                .padding(.bottom, 24)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("新增定时节目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.primary, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") { dismiss() }.foregroundColor(.white)
                }
            }
            .sheet(isPresented: $showSource) {
                SinglePickerSheet(
                    title: "选择播出方式",
                    options: [
                        OptionItem(id: "1", text: "节目库播出"),
                        OptionItem(id: "2", text: "文转语播出"),
                        OptionItem(id: "3", text: "输入通道播出")
                    ]
                ) { o in programSource = o.id }
                .presentationDetents([.medium])
            }
            .sheet(isPresented: $showProgram) {
                MultiPickerSheet(title: "选择节目（可多选）", options: programFiles, initial: Set(programIds)) { sel in
                    var ids: [String] = []
                    var paths: [String] = []
                    for f in programFiles where sel.contains(f.id) {
                        ids.append(f.id)
                        paths.append(f.raw.strOr("filePath", f.raw.str("filePathShow")))
                    }
                    programIds = ids
                    programPaths = paths
                }
                .presentationDetents([.large])
            }
            .sheet(isPresented: $showChannel) {
                SinglePickerSheet(title: "选择输入通道", options: channels) { o in channelId = o.id }
                    .presentationDetents([.medium])
            }
            .sheet(isPresented: $showArea) {
                TreePickerSheet(title: "选择播发区域", options: areaTree) { ids, texts in
                    areaCode = ids.joined(separator: ",")
                    if texts.count <= 3 {
                        areaName = texts.joined(separator: "、")
                    } else {
                        areaName = texts.prefix(3).joined(separator: "、") + " 等\(texts.count)项"
                    }
                }
                .presentationDetents([.large])
            }
        }
    }

    private func save() async {
        if programName.trimmingCharacters(in: .whitespaces).isEmpty { toast("请输入节目名称"); return }
        if areaCode.isEmpty { toast("请选择播发区域"); return }
        if week.isEmpty { toast("请选择播发周期"); return }
        if programSource == "1" && programIds.isEmpty { toast("请选择节目"); return }
        if programSource == "2" && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { toast("请输入播报文本"); return }
        if programSource == "3" && channelId.isEmpty { toast("请选择输入通道"); return }
        saving = true
        defer { saving = false }
        var fields: [(String, String)] = [
            ("programName", programName),
            ("programSource", programSource),
            ("broadcastArea", areaCode),
            ("startTime", Fmt.hm(startDate)),
            ("endTime", Fmt.hm(endDate)),
            ("volume", String(Int(volume))),
            ("week", week.sorted().joined(separator: ","))
        ]
        if programSource == "1" {
            fields.append(("program", programIds.joined(separator: ",")))
            fields.append(("programPath", programPaths.joined(separator: ",")))
        } else if programSource == "2" {
            fields.append(("text", text))
        } else if programSource == "3" {
            fields.append(("channelId", channelId))
        }
        do {
            let res = try await ApiClient.shared.saveTimingInfo(fields)
            if res.int("status") == 1 {
                toast("保存成功")
                onSaved()
                dismiss()
            } else {
                toast(res.strOr("message", "保存失败"))
            }
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }
}
