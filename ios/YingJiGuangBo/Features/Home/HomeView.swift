import SwiftUI

struct TownRow: Identifiable {
    let id: String
    let areaCode: String
    let areaName: String
    let online: Int
    let offline: Int
    let other: Int
    let sum: Int
}

struct PlatformRow: Identifiable {
    let id: String
    let name: String
    let state: Int
    let resType: String
}

struct HomeView: View {
    @State private var towns: [TownRow] = []
    @State private var platforms: [PlatformRow] = []
    @State private var curArea = ""
    @State private var loading = true
    @State private var loaded = false

    private var total: Int { towns.reduce(0) { $0 + $1.sum } }
    private var online: Int { towns.reduce(0) { $0 + $1.online } }
    private var offline: Int { towns.reduce(0) { $0 + $1.offline } }
    private var other: Int { max(0, total - online - offline) }
    private var onlineRate: Int {
        total > 0 ? Int((Double(online) / Double(total) * 100).rounded()) : 0
    }

    private var today: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy/MM/dd EEE"
        return f.string(from: Date())
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                heroCard
                healthCard
                if loading || !platforms.isEmpty { platformCard }
                townCard
            }
            .padding(.bottom, 24)
        }
        .background(Theme.bg.ignoresSafeArea())
        .ecNavigationBar("首页")
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                NavigationLink {
                    RecordsView()
                } label: {
                    Image(systemName: "doc.text.magnifyingglass")
                }
                Button {
                    Task { await loadAll() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
        }
        .refreshable { await loadAll() }
        .task {
            if !loaded {
                loaded = true
                await loadAll()
            }
        }
    }

    // MARK: - 卡片

    private var heroCard: some View {
        HStack(spacing: 0) {
            heroItem(loading ? "--" : "\(total)", "设备总数")
            heroItem(loading ? "--" : "\(online)", "在线")
            heroItem(loading ? "--" : "\(offline)", "离线")
        }
        .padding(.vertical, 16)
        .background(
            LinearGradient(colors: [Color(hex: 0x2B6BFF), Color(hex: 0x0B3BB5)], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.top, 10)
    }

    private func heroItem(_ num: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(num).font(.system(size: 26, weight: .bold)).foregroundColor(.white)
            Text(label).font(.system(size: 12)).foregroundColor(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
    }

    private var healthCard: some View {
        SectionCard(title: "设备健康度 · \(curArea.isEmpty ? "设备监控" : curArea) · \(today)") {
            if loading {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
            } else {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .stroke(Color(hex: 0xEEF1F6), lineWidth: 12)
                        Circle()
                            .trim(from: 0, to: CGFloat(onlineRate) / 100.0)
                            .stroke(ringColor, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 0) {
                            Text("\(onlineRate)%")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundColor(Theme.text1)
                            Text("在线率")
                                .font(.system(size: 11))
                                .foregroundColor(Theme.text3)
                        }
                    }
                    .frame(width: 120, height: 120)
                    .padding(.leading, 6)

                    VStack(alignment: .leading, spacing: 10) {
                        legendRow(color: Theme.ok, name: "在线", val: online)
                        legendRow(color: Theme.danger, name: "离线", val: offline)
                        legendRow(color: Color(hex: 0xC8CDD6), name: "其他", val: other)
                    }
                    .padding(.trailing, 8)
                }
                .padding(.vertical, 12)
            }
        }
    }

    private var ringColor: Color {
        onlineRate >= 90 ? Theme.ok : (onlineRate >= 70 ? Theme.warn : Theme.danger)
    }

    private func legendRow(color: Color, name: String, val: Int) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(name).font(.system(size: 13)).foregroundColor(Theme.text2)
            Spacer()
            Text("\(val)").font(.system(size: 14, weight: .semibold)).foregroundColor(Theme.text1)
        }
    }

    private var platformCard: some View {
        SectionCard(title: "平台连接状态") {
            if loading {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 24)
            } else {
                ForEach(platforms) { p in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(p.state == 1 ? Theme.ok : Theme.danger)
                            .frame(width: 8, height: 8)
                        Text(p.name).font(.system(size: 14)).foregroundColor(Theme.text1)
                        Spacer()
                        TagView(p.state == 1 ? "在线" : "离线", p.state == 1 ? Theme.ok : Theme.danger)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .overlay(Divider().padding(.leading, 14), alignment: .bottom)
                }
            }
        }
    }

    private var townCard: some View {
        SectionCard(title: "乡镇终端明细") {
            if loading {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
            } else if towns.isEmpty {
                EmptyHint(text: "暂无乡镇数据")
            } else {
                ForEach(towns) { t in
                    NavigationLink {
                        TerminalView(initialAreaCode: t.areaCode)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(t.areaName).font(.system(size: 14)).foregroundColor(Theme.text1)
                                Spacer()
                                Text("在线 \(t.online) · 离线 \(t.offline) · 共 \(t.sum)")
                                    .font(.system(size: 12))
                                    .foregroundColor(Theme.text3)
                            }
                            GeometryReader { geo in
                                let w = geo.size.width
                                let onW = t.sum > 0 ? w * CGFloat(t.online) / CGFloat(t.sum) : 0
                                let offW = t.sum > 0 ? w * CGFloat(t.offline) / CGFloat(t.sum) : 0
                                HStack(spacing: 0) {
                                    Rectangle().fill(Theme.ok).frame(width: max(0, onW))
                                    Rectangle().fill(Theme.danger).frame(width: max(0, offW))
                                    Rectangle().fill(Color(hex: 0xEEF1F6))
                                }
                                .clipShape(Capsule())
                            }
                            .frame(height: 6)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .overlay(Divider().padding(.leading, 14), alignment: .bottom)
                }
            }
        }
    }

    // MARK: - 数据

    private func loadAll() async {
        loading = true
        defer { loading = false }
        do {
            async let stateRes = ApiClient.shared.zhenAndcunStateTotal()
            async let platRes = ApiClient.shared.findPlatformMessageLine()
            async let areaRes = ApiClient.shared.getCurrentArea()
            let (s, p, a) = try await (stateRes, platRes, areaRes)

            let zhenMap = s.obj("data").obj("stateTotalMap").arr("zhenMap")
            towns = zhenMap.map { t in
                let code = t.str("areaCode")
                let on = t.int("state1") + t.int("state5")
                let off = max(0, t.int("state2") - (Scrapped.offlineByTown[code] ?? 0))
                let otherCnt = t.int("state3")
                return TownRow(
                    id: code.isEmpty ? t.str("areaName") : code,
                    areaCode: code,
                    areaName: t.strOr("areaName", code),
                    online: on,
                    offline: off,
                    other: otherCnt,
                    sum: on + off + otherCnt
                )
            }
            platforms = p.arr("data").enumerated().map { idx, x in
                PlatformRow(
                    id: "\(idx)-\(x.str("resType"))",
                    name: x.strOr("platformName", x.str("resType")),
                    state: x.int("state"),
                    resType: x.str("resType")
                )
            }
            curArea = a.obj("data").str("areaName")
        } catch {
            if case ApiError.unauthorized = error {
                // 根视图会切回登录页
            } else {
                toast(error.localizedDescription)
            }
        }
    }
}
