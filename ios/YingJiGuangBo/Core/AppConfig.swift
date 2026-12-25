import Foundation

/// 全局配置：目标平台地址与内置 H5 入口
enum AppConfig {
    /// 应急广播平台后端（所有 /emergency/* 请求由原生层代理转发到这里）
    static let platformBase = URL(string: "http://183.221.73.11:12002")!

    /// WKWebView 自定义 scheme（避免 file:// 跨域限制，同时便于原生代理接口）
    static let scheme = "ecapp"
    static let host = "local"

    /// 应用启动时加载的入口页（对应 App 包内 web/index.html）
    static let startURL = URL(string: "\(scheme)://\(host)/index.html")!

    /// 需要代理到平台后端的路径前缀
    static let proxyPrefixes = ["/emergency/", "/push/"]

    /// 平台登录页路径（会话失效时平台会把请求重定向到这里）
    static let loginPath = "/emergency/login"

    /// 版本号（显示用）
    static let appVersion = "2.1.0"
}
