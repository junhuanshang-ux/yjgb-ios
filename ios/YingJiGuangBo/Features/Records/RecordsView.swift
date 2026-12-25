import SwiftUI

struct RecordsView: View {
    @State private var tab = 0 // 0 应急播发 / 1 日常播发
    @State private var rangeDays = 6
    @State private var emerSearch = ""

    @State private var emerList: [J] = []
    @State private var emerPage = 1
    @State private var emerLoading = false
    @State private var emerFinished = false
    @State private var emerLoaded = false

    @State private var dailyList: [J] = []
    @State private var dailyPage = 1
    @State private var dailyLoading = false
    @State private var dailyFinished = false
    @State private var dailyLoaded = false

    @State private var detailItem: J?
    @State private var detailRows: [J] = []
    @State private var detailLoading = false

    private let ranges: [(label: String, days: Int)] = [("今天", 0), ("近7天", 6), ("近30天", 29)]
    private let pageSize = 20

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text("应急播发").tag(0)
                Text("日常播发").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .onChange(of: tab) { newValue in
                if newValue == 0 && !emerLoaded {
                    emerLoaded = true
                    reloadEmer()
                } else if newValue == 1 && !dailyLoaded {
                    dailyLoaded = true
                    reloadDaily()
                }
            }

            HStack(spacing: 8) {
                ForEach(ranges, id: \.days) { r in
                    Button {
                        rangeDays = r.days
                        if tab == 0 { reloadEmer() } else { reloadDaily() }
                    } label: {
                        Text(r.label)
                            .font(.system(size: 13, weight: rangeDays == r.days ? .semibold : .regular))
                            .foregroundColor(rangeDays == r.days ? .white : Theme.text2)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(rangeDays == r.days ? Theme.primary : Color.white)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 6)

            if tab == 0 {
                HStack(spacing: 8) {
                    TextField("按消息标题搜索", text: $emerSearch)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { reloadEmer() }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white)
                        .clipShape(Capsule())
                    Button("搜索") { reloadEmer() }.font(.system(size: 13)).foregroundColor(Theme.primary)
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    if tab == 0 {
                        if emerLoading && emerList.isEmpty {
                            ProgressView().padding(.top, 50)
                        } else if emerList.isEmpty && emerFinished {
                            EmptyHint(text: "暂无应急播发记录")
                        } else {
                            ForEach(Array(emerList.enumerated()), id: \.offset) { idx, r in
                                emerRow(r)
                                    .onAppear {
                                        if idx == emerList.count - 1 && !emerFinished && !emerLoading {
                                            Task { await loadEmer() }
                                        }
                                    }
                            }
                            if emerFinished {
                                Text("没有更多了").font(.system(size: 12)).foregroundColor(Theme.text3).padding(.vertical, 12)
                            }
                        }
                    } else {
                        if dailyLoading && dailyList.isEmpty {
                            ProgressView().padding(.top, 50)
                        } else if dailyList.isEmpty && dailyFinished {
                            EmptyHint(text: "暂无日常播发记录")
                        } else {
                            ForEach(Array(dailyList.enumerated()), id: \.offset) { idx, r in
                                dailyRow(r)
                                    .onAppear {
                                        if idx == dailyList.count - 1 && !dailyFinished && !dailyLoading {
                                            Task { await loadDaily() }
                                        }
                                    }
                            }
                            if dailyFinished {
                                Text("没有更多了").font(.system(size: 12)).foregroundColor(Theme.text3).padding(.vertical, 12)
                            }
                        }
                    }
                }
                .padding(.bottom, 20)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .ecNavigationBar("播发记录")
        .task {
            if !emerLoaded {
                emerLoaded = true
                reloadEmer()
            }
        }
        .sheet(item: Binding(
            get: { detailItem.map { AnySheetItem(value: $0) } },
            set: { if $0 == nil { detailItem = nil } }
        )) { item in
            RecordDetailSheet(item: item.value, rows: detailRows, loading: detailLoading)
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - 行

    private func emerRow(_ r: J) -> some View {
        Button {
            detailRows = []
            detailItem = r
            let ebmId = r.str("ebmId")
            guard !ebmId.isEmpty else { return }
            detailLoading = true
            Task {
                let res = try? await ApiClient.shared.findEbrdtNumDetail(ebmId)
                detailRows = res?.arr("rows") ?? res?.arr("data") ?? []
                detailLoading = false
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(emerTitle(r))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.text1)
                        .lineLimit(1)
                    Spacer()
                    TagView(emerStateText(r.str("brdStateCode")), emerStateColor(r.str("brdStateCode")))
                }
                HStack {
                    Text(r.strOr("eventTypeDesc", "—")).font(.system(size: 12)).foregroundColor(Theme.text3)
                    Spacer()
                    Text(r.strOr("sendTime", r.str("startTime"))).font(.system(size: 12)).foregroundColor(Theme.text3)
                }
                HStack {
                    Text(r.strOr("needAreaName", "—")).font(.system(size: 12)).foregroundColor(Theme.text3)
                    Spacer()
                    Text("终端响应 \(r.int("realEbrdtNum"))").font(.system(size: 12)).foregroundColor(Theme.text3)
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

    private func dailyRow(_ r: J) -> some View {
        Button {
            detailItem = r
            detailRows = []
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(dailyTitle(r))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(Theme.text1)
                        .lineLimit(1)
                    Spacer()
                    TagView(dailyStateText(r.str("brdState")), dailyStateColor(r.str("brdState")))
                }
                HStack {
                    Text(r.strOr("needAreaName", "—")).font(.system(size: 12)).foregroundColor(Theme.text3)
                    Spacer()
                    Text(r.strOr("startTime", "")).font(.system(size: 12)).foregroundColor(Theme.text3)
                }
                HStack {
                    Text(r.strOr("adapterName", "—")).font(.system(size: 12)).foregroundColor(Theme.text3)
                    Spacer()
                    Text(r.strOr("programResourceShow", r.strOr("programResource", ""))).font(.system(size: 12)).foregroundColor(Theme.text3)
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

    private func timeRange() -> (start: String, end: String) {
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -rangeDays, to: end) ?? end
        return (Fmt.full(start), Fmt.full(end))
    }

    private func reloadEmer() {
        emerList = []
        emerPage = 1
        emerFinished = false
        emerLoading = true
        Task { await loadEmer() }
    }

    private func loadEmer() async {
        if emerLoading && !emerList.isEmpty { return }
        emerLoading = true
        defer { emerLoading = false }
        let tr = timeRange()
        do {
            let res = try await ApiClient.shared.findEmerBroadcastQuery([
                "page": String(emerPage),
                "rows": String(pageSize),
                "startSendTime": tr.start,
                "endSendTime": tr.end,
                "msgTitle": emerSearch.trimmingCharacters(in: .whitespaces),
                "senderCode": "",
                "brdStateCode": ""
            ])
            let rows = res.arr("rows")
            let total = res.int("total")
            emerList.append(contentsOf: rows)
            emerPage += 1
            emerFinished = emerList.count >= total || rows.count < pageSize
        } catch {
            emerFinished = true
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    private func reloadDaily() {
        dailyList = []
        dailyPage = 1
        dailyFinished = false
        dailyLoading = true
        Task { await loadDaily() }
    }

    private func loadDaily() async {
        if dailyLoading && !dailyList.isEmpty { return }
        dailyLoading = true
        defer { dailyLoading = false }
        let tr = timeRange()
        do {
            let res = try await ApiClient.shared.findDailyBroadcastQuery([
                "page": String(dailyPage),
                "rows": String(pageSize),
                "startTime": tr.start,
                "endTime": tr.end,
                "programResource": "",
                "brdRecordType": ""
            ])
            let rows = res.arr("rows")
            let total = res.int("total")
            dailyList.append(contentsOf: rows)
            dailyPage += 1
            dailyFinished = dailyList.count >= total || rows.count < pageSize
        } catch {
            dailyFinished = true
            if case ApiError.unauthorized = error { return }
            toast(error.localizedDescription)
        }
    }

    // MARK: - 文案

    private func emerTitle(_ r: J) -> String {
        let t = r.str("msgTitle")
        if !t.isEmpty { return t }
        let sender = r.str("senderName")
        return sender.isEmpty ? "未命名消息" : sender + "-本地播发"
    }

    private func emerStateText(_ code: String) -> String {
        switch code {
        case "1": return "等待播发"
        case "2": return "正在播发"
        case "3": return "播发成功"
        case "4": return "播发失败"
        case "5": return "播发取消"
        default: return "—"
        }
    }

    private func emerStateColor(_ code: String) -> Color {
        switch code {
        case "1": return Theme.blue
        case "2": return Theme.warn
        case "3": return Theme.ok
        case "4": return Theme.danger
        default: return Theme.text3
        }
    }

    private func dailyTitle(_ r: J) -> String {
        if !r.str("ebmTitle").isEmpty { return r.str("ebmTitle") }
        let prefix = r.str("ebmId").hasPrefix("4") ? r.strOr("adapterName", "本地") : r.strOr("needAreaName", "本地")
        return prefix + "-本地播发"
    }

    private func dailyStateText(_ s: String) -> String {
        switch s {
        case "0": return "未播发"
        case "1": return "等待播发"
        case "2": return "正在播发"
        case "3": return "播发成功"
        case "4": return "播发失败"
        case "5": return "播发取消"
        default: return "—"
        }
    }

    private func dailyStateColor(_ s: String) -> Color {
        switch s {
        case "3": return Theme.ok
        case "4": return Theme.danger
        case "2": return Theme.warn
        case "1": return Theme.blue
        default: return Theme.text3
        }
    }
}

// MARK: - 播发详情

struct RecordDetailSheet: View {
    let item: J
    let rows: [J]
    let loading: Bool

    private var isEmer: Bool { !item.str("brdStateCode").isEmpty || item.has("realEbrdtNum") || item.has("msgTitle") && !item.has("brdState") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if isEmer {
                    emerDetail
                } else {
                    dailyDetail
                }
            }
            .padding(.bottom, 24)
        }
        .background(Theme.bg)
    }

    private var emerDetail: some View {
        Group {
            HStack(spacing: 8) {
                Text(item.strOr("msgTitle", "未命名消息"))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.text1)
                Spacer()
                TagView(emerStateText(item.str("brdStateCode")), emerStateColor(item.str("brdStateCode")))
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)

            VStack(spacing: 0) {
                InfoRow(label: "事件类型", value: item.str("eventTypeDesc"))
                InfoRow(label: "消息源", value: item.str("senderName"))
                InfoRow(label: "发布时间", value: item.str("sendTime"))
                InfoRow(label: "开始时间", value: item.str("startTime"))
                InfoRow(label: "结束时间", value: item.str("endTime"))
                InfoRow(label: "播出时长", value: item.str("brdTime"))
                InfoRow(label: "播发区域", value: item.str("needAreaName"))
                InfoRow(label: "平台响应", value: String(item.int("realPlatNum")))
                InfoRow(label: "适配器响应", value: String(item.int("realAdapterNum")))
                InfoRow(label: "播出系统响应", value: String(item.int("realBsNum")))
                InfoRow(label: "终端响应", value: String(item.int("realEbrdtNum")))
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)

            Text("终端响应明细")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(Theme.text1)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 6)

            if loading {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20)
            } else if rows.isEmpty {
                EmptyHint(text: "暂无响应明细")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, d in
                        HStack {
                            Text(d.strOr("platformName", "—")).font(.system(size: 13)).foregroundColor(Theme.text2)
                            Spacer()
                            Text("响应 \(d.int("realEbrdtNum"))").font(.system(size: 13)).foregroundColor(Theme.text1)
                            Text(d.strOr("brdStateDesc", "—")).font(.system(size: 13)).foregroundColor(Theme.text3).frame(width: 80, alignment: .trailing)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .overlay(Divider().padding(.leading, 14), alignment: .bottom)
                    }
                }
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .padding(.horizontal, 12)
            }
        }
    }

    private var dailyDetail: some View {
        Group {
            HStack(spacing: 8) {
                Text(item.str("ebmTitle").isEmpty ? (item.str("needAreaName").isEmpty ? "日常播发" : item.str("needAreaName") + "-本地播发") : item.str("ebmTitle"))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Theme.text1)
                Spacer()
                TagView(dailyStateText(item.str("brdState")), dailyStateColor(item.str("brdState")))
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)

            VStack(spacing: 0) {
                InfoRow(label: "音源", value: item.strOr("programResourceShow", item.str("programResource")))
                InfoRow(label: "播发类型", value: item.str("ebmClass"))
                InfoRow(label: "开始时间", value: item.str("startTime"))
                InfoRow(label: "结束时间", value: item.str("endTime"))
                InfoRow(label: "音量", value: item.has("volume") ? item.str("volume") : "—")
                InfoRow(label: "输入通道", value: item.str("channelName"))
                InfoRow(label: "电话号码", value: item.str("telNum"))
                InfoRow(label: "播发区域", value: item.str("needAreaName"))
                InfoRow(label: "播出控制设备", value: item.str("adapterName"))
                InfoRow(label: "操作员", value: item.str("userName"))
            }
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)
        }
    }

    private func emerStateText(_ code: String) -> String {
        switch code {
        case "1": return "等待播发"
        case "2": return "正在播发"
        case "3": return "播发成功"
        case "4": return "播发失败"
        case "5": return "播发取消"
        default: return "—"
        }
    }

    private func emerStateColor(_ code: String) -> Color {
        switch code {
        case "1": return Theme.blue
        case "2": return Theme.warn
        case "3": return Theme.ok
        case "4": return Theme.danger
        default: return Theme.text3
        }
    }

    private func dailyStateText(_ s: String) -> String {
        switch s {
        case "0": return "未播发"
        case "1": return "等待播发"
        case "2": return "正在播发"
        case "3": return "播发成功"
        case "4": return "播发失败"
        case "5": return "播发取消"
        default: return "—"
        }
    }

    private func dailyStateColor(_ s: String) -> Color {
        switch s {
        case "3": return Theme.ok
        case "4": return Theme.danger
        case "2": return Theme.warn
        case "1": return Theme.blue
        default: return Theme.text3
        }
    }
}
