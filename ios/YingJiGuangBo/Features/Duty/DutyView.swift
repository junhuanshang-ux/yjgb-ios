import SwiftUI

struct DutyView: View {
    @State private var tab = 0
    @State private var messages: [J] = []
    @State private var errors: [J] = []
    @State private var devices: [J] = []
    @State private var rateText = "--"
    @State private var loading = true
    @State private var loaded = false

    @State private var detailItem: J?
    @State private var countData: J?

    private var pendingList: [J] {
        Array(messages.filter { isPending($0) }.reversed())
    }
    private var handledList: [J] {
        Array(messages.filter { !isPending($0) }.reversed())
    }

    private func isPending(_ m: J) -> Bool {
        let c = m.str("brdStateCode")
        return c == "0" || c == "1"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("终端在线率 \(rateText)")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.text3)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 4)

            Picker("", selection: $tab) {
                Text("待处理").tag(0)
                Text("已处理").tag(1)
                Text("异常").tag(2)
                Text("离线故障").tag(3)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.bottom, 8)

            ScrollView {
                LazyVStack(spacing: 0) {
                    if loading {
                        ProgressView().padding(.top, 60)
                    } else {
                        switch tab {
                        case 0: msgList(pendingList, empty: "暂无待处理消息")
                        case 1: msgList(handledList, empty: "暂无已处理消息")
                        case 2: errorList
                        default: deviceList
                        }
                    }
                }
                .padding(.bottom, 20)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .ecNavigationBar("值班界面")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { Task { await loadAll() } } label: { Image(systemName: "arrow.clockwise") }
            }
        }
        .refreshable { await loadAll() }
        .task {
            if !loaded {
                loaded = true
                await loadAll()
            }
        }
        .sheet(item: Binding(
            get: { detailItem.map { AnySheetItem(value: $0) } },
            set: { if $0 == nil { detailItem = nil } }
        )) { item in
            DutyDetailSheet(msg: item.value, count: countData)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - 列表

    @ViewBuilder
    private func msgList(_ list: [J], empty: String) -> some View {
        if list.isEmpty {
            EmptyHint(text: empty)
        } else {
            ForEach(Array(list.enumerated()), id: \.offset) { idx, m in
                Button {
                    showDetail(m)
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
                        Text(m.strOr("msgDesc", m.strOr("auxDesc", "暂无描述")))
                            .font(.system(size: 13))
                            .foregroundColor(Theme.text2)
                            .lineLimit(2)
                        HStack(spacing: 8) {
                            Text(m.str("senderName")).font(.system(size: 12)).foregroundColor(Theme.text3)
                            Text(m.str("sendTime")).font(.system(size: 12)).foregroundColor(Theme.text3)
                            Spacer()
                            let st = msgStatus(m)
                            TagView(st.text, st.color)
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
        }
    }

    private var errorList: some View {
        Group {
            if errors.isEmpty {
                EmptyHint(text: "暂无异常")
            } else {
                ForEach(Array(errors.enumerated()), id: \.offset) { _, e in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            TagView("异常", Theme.danger)
                            Text(e.str("srcResCode")).font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.text1)
                            Spacer()
                        }
                        Text(e.str("errDesc"))
                            .font(.system(size: 13))
                            .foregroundColor(Theme.text2)
                        HStack {
                            Text(e.str("receiveTime")).font(.system(size: 12)).foregroundColor(Theme.text3)
                            Spacer()
                            if !e.str("ebdId").isEmpty {
                                Text("EBD:\(e.str("ebdId"))").font(.system(size: 12)).foregroundColor(Theme.text3)
                            }
                        }
                    }
                    .padding(12)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                }
            }
        }
    }

    private var deviceList: some View {
        Group {
            if devices.isEmpty {
                EmptyHint(text: "暂无离线/故障设备")
            } else {
                ForEach(Array(devices.enumerated()), id: \.offset) { _, d in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text(d.str("resName"))
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(Theme.text1)
                                .lineLimit(1)
                            Spacer()
                            let off = d.int("state") == 1
                            TagView(off ? "离线" : "故障", off ? Theme.danger : Theme.warn)
                        }
                        Text("更新于 \(d.str("stateUpdateTime"))")
                            .font(.system(size: 12))
                            .foregroundColor(Theme.text3)
                    }
                    .padding(12)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
                }
            }
        }
    }

    // MARK: - 数据

    private func loadAll() async {
        loading = true
        defer { loading = false }
        async let msgRes = ApiClient.shared.initEbmList()
        async let errRes = ApiClient.shared.findErrorRecord()
        async let devRes = ApiClient.shared.findOffOrErrorDevice()
        let msgR = try? await msgRes
        let errR = try? await errRes
        let devR = try? await devRes
        messages = (msgR?.arr("data")) ?? []
        errors = (errR?.arr("data")) ?? []
        devices = ((devR?.arr("data")) ?? []).filter { d in
            let n = d.str("resName").trimmingCharacters(in: .whitespaces)
            return !Scrapped.names.contains(n)
        }
        await loadRate()
    }

    private func loadRate() async {
        async let onRes = try? ApiClient.shared.findEbrdt(page: 1, rows: 1, info: ["state": "1"])
        async let offRes = try? ApiClient.shared.findEbrdt(page: 1, rows: 200, info: ["state": "2"])
        let on = (await onRes)?.int("total") ?? 0
        let offRows = (await offRes)?.arr("rows") ?? []
        let off = offRows.filter { !Scrapped.codes.contains($0.str("ebrdtCode")) }.count
        if on + off == 0 {
            rateText = "--"
        } else {
            rateText = "\(Int((Double(on) / Double(on + off) * 100).rounded()))%"
        }
    }

    private func showDetail(_ m: J) {
        detailItem = m
        countData = nil
        let ebmId = m.str("ebmId")
        guard !ebmId.isEmpty else { return }
        Task {
            let res = try? await ApiClient.shared.getEbrdtCount(ebmId)
            countData = res?.obj("data")
        }
    }

    // MARK: - 文案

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

    private func msgStatus(_ m: J) -> (text: String, color: Color) {
        let brd = m.str("brdStateCode")
        if brd == "0" { return ("播发中", Theme.warn) }
        if m.str("dispatchState") == "1" { return ("已处理", Theme.ok) }
        if m.str("auditState") == "0" { return ("待审核", Theme.danger) }
        return ("待处理", Theme.primary)
    }
}

// MARK: - 详情

struct DutyDetailSheet: View {
    let msg: J
    var count: J?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(msg.strOr("msgTitle", "未命名消息"))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(Theme.text1)
                    Spacer()
                    TagView(levelText(msg.str("severityCode")), levelColor(msg.str("severityCode")))
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 8)

                VStack(spacing: 0) {
                    InfoRow(label: "发送单位", value: msg.str("senderName"))
                    InfoRow(label: "发送时间", value: msg.str("sendTime"))
                    InfoRow(label: "接收时间", value: msg.str("receiveTime"))
                    InfoRow(label: "覆盖区域", value: msg.str("needAreaName"))
                    InfoRow(label: "状态", value: statusText)
                }
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 12)

                if !msg.str("msgDesc").isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("消息内容").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text1)
                        Text(msg.str("msgDesc")).font(.system(size: 14)).foregroundColor(Theme.text2)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                }

                if let c = count {
                    HStack(spacing: 0) {
                        countItem(c.str("count1"), "待确认终端")
                        countItem(c.str("count2"), "已确认终端")
                        countItem(c.str("count3"), "总终端")
                    }
                    .padding(.vertical, 14)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.horizontal, 12)
                    .padding(.top, 10)
                }
            }
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
    }

    private var statusText: String {
        let brd = msg.str("brdStateCode")
        if brd == "0" { return "播发中" }
        if msg.str("dispatchState") == "1" { return "已处理" }
        if msg.str("auditState") == "0" { return "待审核" }
        return "待处理"
    }

    private func countItem(_ v: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(v.isEmpty ? "0" : v).font(.system(size: 20, weight: .bold)).foregroundColor(Theme.primary)
            Text(label).font(.system(size: 12)).foregroundColor(Theme.text3)
        }
        .frame(maxWidth: .infinity)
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
}

/// 用于 sheet(item:) 的轻量包装（J 不是 Identifiable）
struct AnySheetItem: Identifiable {
    let id = UUID()
    let value: J
}
