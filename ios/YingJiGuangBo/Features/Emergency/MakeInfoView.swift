import SwiftUI

struct MakeInfoView: View {
    // 基础数据
    @State private var eventTypeNodes: [TreeNode] = []
    @State private var levels: [OptionItem] = []
    @State private var areas: [TreeNode] = []
    @State private var resTypes: [J] = []
    @State private var mediaFiles: [TreeNode] = []
    @State private var baseLoaded = false

    // 表单
    @State private var eventTypeId = ""
    @State private var eventTypeText = ""
    @State private var levelId = ""
    @State private var levelText = ""
    @State private var infoTitle = ""
    @State private var infoContent = ""
    @State private var startDate = Date()
    @State private var duration = "5"
    @State private var areaIds: [String] = []
    @State private var areaCode = ""
    @State private var areaName = ""
    @State private var selectedResTypes: [String] = []
    @State private var selectedMediaIds: [String] = []

    // 弹层
    @State private var showEventType = false
    @State private var showLevel = false
    @State private var showArea = false
    @State private var showMedia = false
    @State private var showDraftConfirm = false
    @State private var showDispatchConfirm = false
    @State private var submitting = false

    private var mediaText: String {
        let names = mediaFiles.filter { selectedMediaIds.contains($0.id) }.map { $0.raw.strOr("fileName", $0.text) }
        return names.joined(separator: "、")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                basicCard
                publishCard
                actionCard
            }
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .task {
            if !baseLoaded {
                baseLoaded = true
                await loadBase()
            }
        }
        .sheet(isPresented: $showEventType) {
            CascaderSheet(title: "选择事件类型", nodes: eventTypeNodes) { id, path in
                eventTypeId = id
                eventTypeText = path
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showLevel) {
            SinglePickerSheet(title: "选择事件级别", options: levels) { o in
                levelId = o.id
                levelText = o.text
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showArea) {
            TreePickerSheet(title: "选择覆盖区域", options: areas, initial: Set(areaIds)) { ids, texts in
                areaIds = ids
                areaCode = ids.joined(separator: ",")
                areaName = fmtNames(texts)
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showMedia) {
            MultiPickerSheet(
                title: "选择媒体资源",
                options: mediaFiles,
                initial: Set(selectedMediaIds),
                onPreview: { _ in }
            ) { sel in
                // 保持已选顺序：已选保留，新增追加
                var next = selectedMediaIds.filter { sel.contains($0) }
                for id in sel where !next.contains(id) { next.append(id) }
                selectedMediaIds = next
            }
            .presentationDetents([.large])
        }
        .alert("调度播发", isPresented: $showDispatchConfirm) {
            Button("取消", role: .cancel) {}
            Button("确定") { Task { await submit(dispatch: true) } }
        } message: {
            Text("确认提交并调度播发这条应急信息？")
        }
        .alert("保存草稿", isPresented: $showDraftConfirm) {
            Button("取消", role: .cancel) {}
            Button("确定") { Task { await submit(dispatch: false) } }
        } message: {
            Text("确认保存为草稿？")
        }
    }

    // MARK: - 卡片

    private var basicCard: some View {
        SectionCard(title: "基本信息") {
            PickerRow(label: "事件类型", value: eventTypeText, placeholder: "请选择事件类型") { showEventType = true }
            PickerRow(label: "事件级别", value: levelText, placeholder: "请选择级别") { showLevel = true }
            FieldRow(label: "信息标题") {
                TextField("请输入信息标题", text: $infoTitle).font(.system(size: 14))
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("信息内容").font(.system(size: 14)).foregroundColor(Theme.text2)
                TextEditor(text: $infoContent)
                    .font(.system(size: 14))
                    .frame(minHeight: 90, maxHeight: 140)
                    .padding(6)
                    .background(Color(hex: 0xF7F8FA))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if infoContent.isEmpty {
                            Text("请输入应急信息内容")
                                .font(.system(size: 14))
                                .foregroundColor(Theme.text3)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 14)
                                .allowsHitTesting(false)
                        }
                    }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .overlay(Divider().padding(.leading, 14), alignment: .bottom)

            FieldRow(label: "开始时间") {
                DatePicker("", selection: $startDate, displayedComponents: [.date, .hourAndMinute])
                    .labelsHidden()
                Spacer()
            }
            FieldRow(label: "播出时长(分)") {
                TextField("如 5", text: $duration)
                    .font(.system(size: 14))
                    .keyboardType(.numberPad)
            }
        }
    }

    private var publishCard: some View {
        SectionCard(title: "发布设置") {
            PickerRow(label: "覆盖区域", value: areaName, placeholder: "请选择发布区域") { showArea = true }

            VStack(alignment: .leading, spacing: 8) {
                Text("发布手段").font(.system(size: 14)).foregroundColor(Theme.text2)
                ForEach(Array(resTypes.enumerated()), id: \.offset) { _, t in
                    let code = t.str("resTypeCode")
                    let on = selectedResTypes.contains(code)
                    Button {
                        if on { selectedResTypes.removeAll { $0 == code } } else { selectedResTypes.append(code) }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: on ? "checkmark.square.fill" : "square")
                                .foregroundColor(on ? Theme.primary : Color(hex: 0xC8C9CC))
                            Text(t.strOr("resTypeName", code)).font(.system(size: 14)).foregroundColor(Theme.text1)
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .overlay(Divider().padding(.leading, 14), alignment: .bottom)

            PickerRow(label: "媒体资源", value: mediaText, placeholder: "选择媒体资源（可多选）") { showMedia = true }
            AudioBar()
        }
    }

    private var actionCard: some View {
        VStack(spacing: 10) {
            Button {
                validateAndConfirm(dispatch: true)
            } label: {
                if submitting {
                    HStack(spacing: 8) { ProgressView().tint(.white); Text("提交中...") }
                } else {
                    Text("调度播发")
                }
            }
            .buttonStyle(PrimaryButton())
            .disabled(submitting)

            Button {
                validateAndConfirm(dispatch: false)
            } label: {
                Text("保存草稿")
            }
            .buttonStyle(PrimaryButton(color: Color(hex: 0x8A94A6)))
            .disabled(submitting)
        }
        .padding(.horizontal, 12)
        .padding(.top, 16)
    }

    // MARK: - 逻辑

    private func fmtNames(_ texts: [String]) -> String {
        if texts.count <= 3 { return texts.joined(separator: "、") }
        return texts.prefix(3).joined(separator: "、") + " 等\(texts.count)项"
    }

    private func loadBase() async {
        do {
            async let ev = ApiClient.shared.eventTypeTree()
            async let lv = ApiClient.shared.sevenitySelectAll()
            async let ar = ApiClient.shared.getSubAreasTree()
            async let tp = ApiClient.shared.findSubResourceType("0300")
            async let md = ApiClient.shared.mediaProgramTree()
            let (evRes, lvRes, arRes, tpRes, mdRes) = try await (ev, lv, ar, tp, md)

            eventTypeNodes = TreeNode.parse(evRes.arr("data"))
            levels = lvRes.arr("data").map {
                OptionItem(id: $0.str("eventSevenityCode"), text: $0.strOr("eventSevenityDesc", $0.str("eventSevenityCode")))
            }
            areas = TreeNode.parse(arRes.arr("data"))
            resTypes = tpRes.arr("data").filter { t in
                let p = t.str("parentResTypeCode")
                return p.isEmpty || p == "0300"
            }
            var files: [TreeNode] = []
            TreeUtil.collectFiles(TreeNode.parse(mdRes.arr("data")), acc: &files)
            mediaFiles = files
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func validateAndConfirm(dispatch: Bool) {
        if eventTypeId.isEmpty { toast("请选择事件类型"); return }
        if levelId.isEmpty { toast("请选择事件级别"); return }
        if areaCode.isEmpty { toast("请选择覆盖区域"); return }
        if dispatch {
            if infoTitle.trimmingCharacters(in: .whitespaces).isEmpty { toast("请输入信息标题"); return }
            if infoContent.trimmingCharacters(in: .whitespaces).isEmpty { toast("请输入信息内容"); return }
            showDispatchConfirm = true
        } else {
            showDraftConfirm = true
        }
    }

    private func buildFields() -> [(String, String)] {
        [
            ("eventType", eventTypeId),
            ("eventLevel", levelId),
            ("adapterCodes", ""),
            ("infoTitle", infoTitle),
            ("infoContent", infoContent),
            ("startTime", Fmt.full(startDate)),
            ("duration", duration.isEmpty ? "5" : duration),
            ("areaCode", areaCode),
            ("areaName", areaName),
            ("resTypes", selectedResTypes.joined(separator: ",")),
            ("mediaIds", selectedMediaIds.joined(separator: ",")),
            ("emergencyKey", "")
        ]
    }

    private func submit(dispatch: Bool) async {
        submitting = true
        defer { submitting = false }
        do {
            let fields = buildFields()
            let res = dispatch
                ? try await ApiClient.shared.saveAndDispatch(fields)
                : try await ApiClient.shared.saveInfo(fields)
            if res.int("status") == 200 {
                toast(dispatch ? "播发指令已提交" : "草稿已保存")
                if dispatch {
                    infoTitle = ""
                    infoContent = ""
                    eventTypeId = ""
                    eventTypeText = ""
                    areaIds = []
                    areaCode = ""
                    areaName = ""
                    selectedMediaIds = []
                }
            } else {
                toast(res.strOr("message", dispatch ? "提交失败" : "保存失败"))
            }
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }
}
