import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var booting = true
    @Published var isLoggedIn = false

    func boot() async {
        let ok = await ApiClient.shared.checkSession()
        booting = false
        isLoggedIn = ok
    }

    func didLogin() {
        isLoggedIn = true
    }

    func logout() {
        isLoggedIn = false
        Task { await ApiClient.shared.logout() }
    }
}

@main
struct YingJiGuangBoApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @StateObject private var app = AppState()

    var body: some View {
        ZStack {
            if app.booting {
                LaunchView()
            } else if app.isLoggedIn {
                MainTabView().environmentObject(app)
            } else {
                LoginView().environmentObject(app)
            }
        }
        .toastOverlay()
        .task { await app.boot() }
        .onReceive(NotificationCenter.default.publisher(for: .apiAuthLost)) { _ in
            if app.isLoggedIn { app.isLoggedIn = false }
        }
        .preferredColorScheme(.light)
    }
}

struct LaunchView: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x2B6BFF), Color(hex: 0x0B3BB5)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "megaphone.fill")
                    .font(.system(size: 44))
                    .foregroundColor(.white)
                Text("应急广播")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(.white)
                ProgressView()
                    .tint(.white)
                    .padding(.top, 8)
            }
        }
    }
}

struct MainTabView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        TabView {
            NavigationStack { HomeView() }
                .tabItem { Label("首页", systemImage: "house.fill") }

            NavigationStack { DutyView() }
                .tabItem { Label("值班", systemImage: "list.bullet.rectangle.portrait.fill") }

            NavigationStack { EmergencyView() }
                .tabItem { Label("应急", systemImage: "exclamationmark.triangle.fill") }

            NavigationStack { BroadcastView() }
                .tabItem { Label("播出", systemImage: "play.circle.fill") }

            NavigationStack { TerminalView(initialAreaCode: "") }
                .tabItem { Label("终端", systemImage: "gearshape.fill") }
        }
        .tint(Theme.primary)
    }
}

/// 应急 Tab：信息制作 + 审核播发
struct EmergencyView: View {
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text("信息制作").tag(0)
                Text("审核播发").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.bg)

            if tab == 0 {
                MakeInfoView()
            } else {
                AuditView()
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .ecNavigationBar("应急广播")
    }
}

/// 播出 Tab：实时播出 + 定时播出 + 播发记录
struct BroadcastView: View {
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text("实时播出").tag(0)
                Text("定时播出").tag(1)
                Text("播发记录").tag(2)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Theme.bg)

            if tab == 0 {
                RealtimeView()
            } else if tab == 1 {
                TimingView()
            } else {
                RecordsView()
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .ecNavigationBar("日常播出")
    }
}
