import SwiftUI

struct RealtimeView: View {
    private let types: [(label: String, value: String)] = [
        ("话筒播出", "mic"), ("调频转播", "radio"), ("U盘播出", "usb"),
        ("通道播出", "channel"), ("节目库", "program"), ("文转语", "text")
    ]

    @State private var type = "mic"
    @State private var duration = "5"
    @State private var volume: Double = 50
    @State private var text = ""
    @State private var areaCode = ""
    @State private var areaName = ""

    @State private var channels: [OptionItem] = []
    @State private var channelId = ""
    @State private var programFiles: [TreeNode] = []
    @State private var programIds: [String] = []
    @State private var programPaths: [String] = []
    @State private var areaTree: [TreeNode] = []
    @State private var baseLoaded = false

    @State private var showArea = false
    @State private var showProgram = false
    @State private var showChannel = false
    @State private var showStartConfirm = false
    @State private var opening = false

    @State private var timeRange = "1"
    @State private var list: [J] = []
    @State private var page = 1
    @State private var loading = false
    @State private var finished = false
    @State private var stopItem: J?
    @State private var delItem: J?

    private var channelText: String {
        channels.first { $0.id == channelId }?.text ?? ""
    }
    private var programText: String {
        programFiles.filter { programIds.contains($0.id) }.map { $0.raw.strOr("fileName", $0.text) }.joined(separator: "、")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                controlCard
                historyCard
            }
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .task {
            if !baseLoaded {
                baseLoaded = true
                await loadBase()
                reload()
            }
        }
        .onChange(of: timeRange) { _ in reload() }
        .sheet(isPresented: $showArea) {
            TreePickerSheet(title: "选择播发区域", options: areaTree) { ids, texts in
                areaCode = ids.joined(separator: ",")
                areaName = fmtNames(texts)
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showProgram) {
            MultiPickerSheet(
                title: "选择节目（可多选）",
                options: programFiles,
                initial: Set(programIds),
                onPreview: { _ in }
            ) { sel in
                var nextIds = programIds.filter { sel.contains($0) }
                var nextPaths = programPaths
                let keptPairs = programFiles.filter { sel.contains($0.id) }
                nextPaths = keptPairs.map { $0.raw.strOr("filePath", $0.raw.str("filePathShow")) }
                // 新选中的追加到后面
                for f in programFiles where sel.contains(f.id) && !nextIds.contains(f.id) {
                    nextIds.append(f.id)
                    nextPaths.append(f.raw.strOr("filePath", f.raw.str("filePathShow")))
                }
                programIds = nextIds
                programPaths = nextPaths
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showChannel) {
            SinglePickerSheet(title: "选择播出通道", options: channels) { o in
                channelId = o.id
            }
            .presentationDetents([.medium])
        }
        .alert("开始播出", isPresented: $showStartConfirm) {
            Button("取消", role: .cancel) {}
            Button("确定") { Task { await doOpen() } }
        } message: {
            Text("确认以「\(types.first { $0.value == type }?.label ?? "")」方式开始播出？")
        }
        .alert("停止播出", isPresented: Binding(
            get: { stopItem != nil },
            set: { if !$0 { stopItem = nil } }
        )) {
            Button("取消", role: .cancel) { stopItem = nil }
            Button("确定") { if let r = stopItem { stopItem = nil; Task { await doStop(r) } } }
        } message: {
            Text("确认停止该播出任务？")
        }
        .alert("删除记录", isPresented: Binding(
            get: { delItem != nil },
            set: { if !$0 { delItem = nil } }
        )) {
            Button("取消", role: .cancel) { delItem = nil }
            Button("确定") { if let r = delItem { delItem = nil; Task { await doDelete(r) } } }
        } message: {
            Text("确认删除该播出记录？")
        }
    }

    // MARK: - 控制卡片

    private var controlCard: some View {
        SectionCard(title: "播出控制") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(types, id: \.value) { t in
                    Button {
                        type = t.value
                    } label: {
                        Text(t.label)
                            .font(.system(size: 13, weight: type == t.value ? .semibold : .regular))
                            .foregroundColor(type == t.value ? Theme.primary : Theme.text2)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(type == t.value ? Theme.primary.opacity(0.1) : Color(hex: 0xF7F8FA))
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(type == t.value ? Theme.primary : Color.clear, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 8)

            if type == "channel" {
                PickerRow(label: "播出通道", value: channelText, placeholder: "请选择通道") { showChannel = true }
            }
            if type == "program" {
                PickerRow(label: "节目库", value: programText, placeholder: "请选择节目") { showProgram = true }
            }
            if type == "text" {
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
                .overlay(Divider().padding(.leading, 14), alignment: .bottom)
            }

            PickerRow(label: "覆盖区域", value: areaName, placeholder: "请选择播发区域") { showArea = true }
            FieldRow(label: "播出时长(分)") {
                TextField("如 5", text: $duration).font(.system(size: 14)).keyboardType(.numberPad)
            }
            HStack(spacing: 10) {
                Text("音量").font(.system(size: 14)).foregroundColor(Theme.text2).frame(width: 86, alignment: .leading)
                Slider(value: $volume, in: 0...100, step: 5).tint(Theme.primary)
                Text("\(Int(volume))").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.primary).frame(width: 34, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)

            Button {
                validateAndStart()
            } label: {
                if opening {
                    HStack(spacing: 8) { ProgressView().tint(.white); Text("播出中...") }
                } else {
                    Text("开始播出")
                }
            }
            .buttonStyle(PrimaryButton())
            .disabled(opening)
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 14)
        }
    }

    // MARK: - 播出记录

    private var historyCard: some View {
        SectionCard(title: "播出记录") {
            Picker("", selection: $timeRange) {
                Text("当天").tag("1")
                Text("近7天").tag("2")
                Text("近30天").tag("3")
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.bottom, 6)

            if loading && list.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
            } else if list.isEmpty {
                EmptyHint(text: "暂无播出记录")
            } else {
                ForEach(Array(list.enumerated()), id: \.offset) { idx, r in
                    historyRow(r)
                        .onAppear {
                            if idx == list.count - 1 && !finished && !loading {
                                Task { await loadMore() }
                            }
                        }
                }
                if finished {
                    Text("没有更多了").font(.system(size: 12)).foregroundColor(Theme.text3).padding(.vertical, 12)
                }
            }
        }
    }

    private func historyRow(_ r: J) -> some View {
        let brd = r.int("brdState")
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(r.strOr("programResourceShow", "日常播出"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.text1)
                Spacer()
                TagView(r.strOr("stateDesc", stateText(brd)), stateColor(brd))
            }
            HStack {
                Text("音源 \(r.str("channelName"))").font(.system(size: 12)).foregroundColor(Theme.text3)
                Spacer()
                Text("音量 \(r.str("volume"))").font(.system(size: 12)).foregroundColor(Theme.text3)
            }
            HStack {
                Text(r.str("startTime")).font(.system(size: 12)).foregroundColor(Theme.text3)
                Spacer()
                Text("至").font(.system(size: 12)).foregroundColor(Theme.text3)
                Spacer()
                Text(r.str("endTime")).font(.system(size: 12)).foregroundColor(Theme.text3)
            }
            if !r.str("adapterName").isEmpty {
                HStack {
                    Text(r.str("adapterName")).font(.system(size: 12)).foregroundColor(Theme.text3)
                    Spacer()
                    Text(r.str("userName")).font(.system(size: 12)).foregroundColor(Theme.text3)
                }
            }
            if !r.str("fileDir").isEmpty || brd == 2 || !r.str("taskId").isEmpty {
                HStack(spacing: 10) {
                    Spacer()
                    if !r.str("fileDir").isEmpty {
                        Button("试听") { Task { await preview(r) } }.buttonStyle(SecondaryButton())
                    }
                    if brd == 2 {
                        Button("停止播出") { stopItem = r }.buttonStyle(SecondaryButton(color: Theme.danger))
                    }
                    if !r.str("taskId").isEmpty {
                        Button("删除") { delItem = r }.buttonStyle(SecondaryButton(color: Theme.text2))
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(Divider(), alignment: .bottom)
    }

    // MARK: - 数据

    private func fmtNames(_ texts: [String]) -> String {
        if texts.count <= 3 { return texts.joined(separator: "、") }
        return texts.prefix(3).joined(separator: "、") + " 等\(texts.count)项"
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
            let res = try await ApiClient.shared.findTumpetBrd(timeRange: timeRange, page: page, rows: 20)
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

    private func validateAndStart() {
        if type == "channel" && channelId.isEmpty { toast("请选择播出通道"); return }
        if type == "program" && programIds.isEmpty { toast("请选择节目"); return }
        if type == "text" && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { toast("请输入播报文本"); return }
        if areaCode.isEmpty { toast("请选择覆盖区域"); return }
        showStartConfirm = true
    }

    private func doOpen() async {
        opening = true
        defer { opening = false }
        var fields: [(String, String)] = [
            ("areaCodes", areaCode),
            ("duration", duration.isEmpty ? "5" : duration),
            ("volume", String(Int(volume)))
        ]
        switch type {
        case "mic": fields.append(("channelId", "3"))
        case "radio": fields.append(("channelId", "5"))
        case "usb": fields.append(("channelId", "4"))
        case "channel": fields.append(("channelId", channelId))
        case "program":
            fields.append(("audio", programIds.joined(separator: ",")))
            fields.append(("audioPath", programPaths.joined(separator: ",")))
        case "text": fields.append(("text", text))
        default: break
        }
        do {
            let res = try await ApiClient.shared.dailyRealTimeOpen(fields)
            let g = res.obj("data").obj("generalResponse")
            if g.str("resultCode") == "0" {
                toast("播发成功")
                reload()
            } else {
                toast(g.strOr("resultDesc", "播发失败"))
            }
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func doStop(_ r: J) async {
        do {
            let res = try await ApiClient.shared.dailyClose(r.str("ebmId"))
            let g = res.obj("data").obj("generalResponse")
            if g.str("resultCode") == "0" {
                toast("已停止")
                reload()
            } else {
                toast(g.strOr("resultDesc", "停止失败"))
            }
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func doDelete(_ r: J) async {
        do {
            let res = try await ApiClient.shared.deleteDailyBroadcastInfo(r.str("taskId"))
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

    private func preview(_ r: J) async {
        var candidates: [String] = []
        if let res = try? await ApiClient.shared.findElementPrograms(r.str("fileDir")) {
            let rows = res.arr("rows")
            if let d = rows.first?.str("auxDigest"), !d.isEmpty {
                candidates.append("/emergency" + d)
            }
        }
        if let fb = auxPathFromRaw(r.strOr("resourceFilePath", r.str("fileDir"))), !candidates.contains(fb) {
            candidates.append(fb)
        }
        guard !candidates.isEmpty else {
            toast("未找到音频")
            return
        }
        AudioController.shared.toggleCandidates(candidates, title: r.strOr("programResourceShow", "播出音频"))
    }

    private func stateText(_ s: Int) -> String {
        switch s {
        case 0: return "未处理"
        case 1: return "等待播发"
        case 2: return "播发中"
        case 3: return "播发成功"
        case 4: return "播发失败"
        case 5: return "播发取消"
        default: return "未知"
        }
    }

    private func stateColor(_ s: Int) -> Color {
        switch s {
        case 1: return Theme.blue
        case 2: return Theme.warn
        case 3: return Theme.ok
        case 4: return Theme.danger
        default: return Theme.text3
        }
    }
}
