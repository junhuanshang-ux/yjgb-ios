import SwiftUI

struct AuditView: View {
    @State private var auditState = "0"
    @State private var list: [J] = []
    @State private var page = 1
    @State private var loading = false
    @State private var finished = false
    @State private var loaded = false
    @State private var sheetItem: AnySheetItem?

    private let pageSize = 20

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $auditState) {
                Text("待审核").tag("0")
                Text("已审核").tag("1")
                Text("后补").tag("2")
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .onChange(of: auditState) { _ in
                reload()
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    if loading && list.isEmpty {
                        ProgressView().padding(.top, 60)
                    } else if list.isEmpty && finished {
                        EmptyHint(text: "暂无数据")
                    } else {
                        ForEach(Array(list.enumerated()), id: \.offset) { idx, m in
                            auditRow(m)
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
        .task {
            if !loaded {
                loaded = true
                reload()
            }
        }
        .sheet(item: $sheetItem) { item in
            AuditDetailSheet(
                ebmId: item.value.str("ebmId"),
                auditState: item.value.str("auditState"),
                onDone: { reload() }
            )
            .presentationDetents([.large])
        }
    }

    private func auditRow(_ m: J) -> some View {
        Button {
            sheetItem = AnySheetItem(value: ["ebmId": m.str("ebmId"), "auditState": m.str("auditState")])
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(m.strOr("msgTitle", "未命名消息"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.text1)
                        .lineLimit(1)
                    Spacer()
                    TagView(levelText(m.str("severityCode")), levelColor(m.str("severityCode")))
                }
                HStack {
                    Text(m.str("eventTypeDesc")).font(.system(size: 12)).foregroundColor(Theme.text2)
                    Spacer()
                    TagView(brdText(m.str("brdStateCode")), brdColor(m.str("brdStateCode")))
                }
                Text(m.strOr("msgDesc", "暂无描述"))
                    .font(.system(size: 13))
                    .foregroundColor(Theme.text2)
                    .lineLimit(2)
                HStack {
                    Text(m.str("senderName")).font(.system(size: 12)).foregroundColor(Theme.text3)
                    Spacer()
                    Text(m.str("sendTime")).font(.system(size: 12)).foregroundColor(Theme.text3)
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
            let res = try await ApiClient.shared.findAccessInfo(page: page, rows: pageSize, auditState: auditState)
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

    private func levelText(_ code: String) -> String {
        switch code {
        case "1": return "一级"
        case "2": return "二级"
        case "3": return "三级"
        case "4": return "四级"
        default: return "日常"
        }
    }

    private func levelColor(_ code: String) -> Color {
        switch code {
        case "1": return Theme.danger
        case "2": return Theme.warn
        case "3": return Theme.blue
        case "4": return Theme.text3
        default: return Theme.ok
        }
    }

    private func brdText(_ code: String) -> String {
        switch code {
        case "0": return "未处理"
        case "1": return "等待播发"
        case "2": return "正在播发"
        case "3": return "播发成功"
        case "4": return "播发失败"
        default: return "未处理"
        }
    }

    private func brdColor(_ code: String) -> Color {
        switch code {
        case "2": return Theme.warn
        case "3": return Theme.ok
        case "4": return Theme.danger
        case "1": return Theme.primary
        default: return Theme.text3
        }
    }
}

// MARK: - 详情与审核调度

struct AuditDetailSheet: View {
    let ebmId: String
    let auditState: String
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var detail: J?
    @State private var loading = true
    @State private var areaTree: [TreeNode] = []
    @State private var areaNames: [String: String] = [:]
    @State private var selectedAreaIds: [String] = []
    @State private var showArea = false

    @State private var resTypes: [J] = []
    @State private var dispatchSel: [String] = []
    @State private var showDispatch = false
    @State private var dispatching = false
    @State private var showConfirmDispatch = false

    private var ebm: J { detail?.obj("ebm") ?? [:] }
    private var contents: [J] { detail?.arr("ebmContentList") ?? [] }
    private var attachments: [J] { detail?.arr("ebmAuxiliaryDataWithBLOBsList") ?? [] }

    private var detailTitle: String {
        if let c = contents.first, !c.str("msgTitle").isEmpty { return c.str("msgTitle") }
        return ebm.strOr("msgTitle", "未命名消息")
    }

    private var originAreaCodes: [String] {
        var codes = contents.map { $0.str("needAreaCode") }.filter { !$0.isEmpty }
        if codes.isEmpty { codes = [ebm.str("needAreaCode")] }
        return codes.joined(separator: ",").split(separator: ",").map { String($0) }.filter { !$0.isEmpty }
    }

    private var addAreaCodes: [String] {
        selectedAreaIds.filter { !originAreaCodes.contains($0) }
    }

    private var addAreaText: String {
        if addAreaCodes.isEmpty { return "无（按原覆盖范围）" }
        return addAreaCodes.map { areaNames[$0] ?? $0 }.joined(separator: "、")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
                } else if detail == nil {
                    EmptyHint(text: "详情加载失败")
                } else {
                    content
                }
            }
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
        .task { await load() }
        .sheet(isPresented: $showArea) {
            TreePickerSheet(title: "添加覆盖区域", options: areaTree, initial: Set(selectedAreaIds)) { ids, _ in
                selectedAreaIds = ids
            }
            .presentationDetents([.large])
        }
        .alert("确认调度", isPresented: $showConfirmDispatch) {
            Button("取消", role: .cancel) {}
            Button("确定") { Task { await confirmDispatch() } }
        } message: {
            Text("确认审核通过并调度播发？")
        }
    }

    @ViewBuilder
    private var content: some View {
        HStack(spacing: 8) {
            Text(detailTitle)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Theme.text1)
            Spacer()
            TagView(levelText(ebm.str("severity"))) // 弹窗里用 ebm.severity
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)

        Text("\(detail?.str("evenTypeDest") ?? "") · \(detail?.str("eventSevenityDest") ?? "")")
            .font(.system(size: 12))
            .foregroundColor(Theme.text3)
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 10)

        VStack(spacing: 0) {
            InfoRow(label: "发送单位", value: ebm.str("senderName"))
            InfoRow(label: "发送时间", value: ebm.str("sendTime"))
            InfoRow(label: "接收时间", value: ebm.str("receiveTime"))
            InfoRow(label: "覆盖区域", value: ebm.str("needAreaName"))
            InfoRow(label: "播发状态", value: brdText(ebm.str("brdStateCode")))
            Button {
                showArea = true
            } label: {
                HStack {
                    Text("添加覆盖区域").font(.system(size: 14)).foregroundColor(Theme.text2)
                    Spacer()
                    Text(addAreaText)
                        .font(.system(size: 14))
                        .foregroundColor(Theme.primary)
                        .lineLimit(1)
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0xC8C9CC))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 12)

        Text("不勾选则按消息原有覆盖范围播发；勾选后只把新增区域一并调度。")
            .font(.system(size: 12))
            .foregroundColor(Theme.text3)
            .padding(.horizontal, 16)
            .padding(.top, 6)

        if !contents.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(contents.enumerated()), id: \.offset) { _, c in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.strOr("msgTitle", "消息内容")).font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text1)
                        Text(c.str("msgDesc")).font(.system(size: 14)).foregroundColor(Theme.text2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(14)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.top, 10)
        }

        if !attachments.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("附件").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text1)
                ForEach(Array(attachments.enumerated()), id: \.offset) { _, f in
                    HStack(spacing: 8) {
                        Image(systemName: "waveform").foregroundColor(Theme.primary)
                        Text(f.strOr("auxDesc", "附件")).font(.system(size: 14)).foregroundColor(Theme.text1)
                        Spacer()
                        Button {
                            let digest = f.str("auxDigest")
                            guard !digest.isEmpty else { toast("无音频可试听"); return }
                            AudioController.shared.toggle(path: "/emergency" + digest, title: f.strOr("auxDesc", "附件音频"))
                        } label: {
                            Image(systemName: "play.circle").font(.system(size: 24)).foregroundColor(Theme.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                AudioBar()
            }
            .padding(14)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.top, 10)
        }

        if auditState == "0" {
            if showDispatch {
                dispatchPanel
            } else {
                Button("审核调度") {
                    Task { await openDispatch() }
                }
                .buttonStyle(PrimaryButton())
                .padding(.horizontal, 12)
                .padding(.top, 16)
            }
        }
    }

    private var dispatchPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("选择发布手段").font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text1)
            ForEach(Array(resTypes.enumerated()), id: \.offset) { _, t in
                let code = t.str("resTypeCode")
                let on = dispatchSel.contains(code)
                Button {
                    if on { dispatchSel.removeAll { $0 == code } } else { dispatchSel.append(code) }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: on ? "checkmark.square.fill" : "square")
                            .foregroundColor(on ? Theme.primary : Color(hex: 0xC8C9CC))
                        Text(t.strOr("resTypeName", code)).font(.system(size: 14)).foregroundColor(Theme.text1)
                        Spacer()
                    }
                    .contentShape(Rectangle())
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            Button {
                if dispatchSel.isEmpty { toast("请至少选择一个发布手段"); return }
                showConfirmDispatch = true
            } label: {
                if dispatching {
                    HStack(spacing: 8) { ProgressView().tint(.white); Text("提交中...") }
                } else {
                    Text("确认调度播发")
                }
            }
            .buttonStyle(PrimaryButton())
            .disabled(dispatching)
        }
        .padding(14)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.top, 16)
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let res = try await ApiClient.shared.getEbmDetail(ebmId)
            detail = res.obj("data")
            selectedAreaIds = originAreaCodes
            if let areaRes = try? await ApiClient.shared.orgByMe() {
                areaTree = TreeNode.parse(areaRes.arr("data"))
                areaNames = TreeUtil.nameMap(areaTree)
            }
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func openDispatch() async {
        if resTypes.isEmpty {
            if let res = try? await ApiClient.shared.findSubResourceType("0300") {
                resTypes = res.arr("data").filter { $0.str("showFlag") == "2" }
            }
        }
        dispatchSel = []
        showDispatch = true
    }

    private func confirmDispatch() async {
        dispatching = true
        defer { dispatching = false }
        let id = ebm.str("ebmId").isEmpty ? ebmId : ebm.str("ebmId")
        let addNames = addAreaCodes.map { areaNames[$0] ?? "" }.filter { !$0.isEmpty }.joined(separator: ",")
        do {
            let res = try await ApiClient.shared.dispatch(
                ebmId: id,
                addAreaCode: addAreaCodes.joined(separator: ","),
                addAreaName: addNames,
                resTypes: dispatchSel.joined(separator: ",")
            )
            if res.int("status") == 200 {
                toast("审核调度成功")
                Task { _ = try? await ApiClient.shared.saveEbmMedia(id) }
                onDone()
                dismiss()
            } else {
                toast(res.strOr("message", "调度失败"))
            }
        } catch {
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func levelText(_ code: String) -> String {
        switch code {
        case "1": return "一级"
        case "2": return "二级"
        case "3": return "三级"
        case "4": return "四级"
        default: return "日常"
        }
    }

    private func brdText(_ code: String) -> String {
        switch code {
        case "0": return "未处理"
        case "1": return "等待播发"
        case "2": return "正在播发"
        case "3": return "播发成功"
        case "4": return "播发失败"
        default: return "未处理"
        }
    }
}
