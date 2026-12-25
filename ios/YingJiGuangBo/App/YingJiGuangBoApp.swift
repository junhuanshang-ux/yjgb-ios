import SwiftUI

@main
struct YingJiGuangBoApp: App {
    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .top) {
                // 顶部状态栏区域沿用页面头部的品牌蓝，页面头在安全区内从下方开始
                Color(red: 0.043, green: 0.231, blue: 0.710)
                    .ignoresSafeArea()
                WebShellView()
                    .ignoresSafeArea(edges: .bottom)
            }
            .preferredColorScheme(.light)
        }
    }
}
