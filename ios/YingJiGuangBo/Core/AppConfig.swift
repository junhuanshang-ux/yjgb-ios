import Foundation

/// 全局配置：应急广播平台后端地址
enum AppConfig {
    /// 平台基地址（http，Info.plist 已开 NSAllowsArbitraryLoads）
    static let platformBase = "http://183.221.73.11:12002"
    /// 接口根路径
    static let apiRoot = "http://183.221.73.11:12002/emergency"
    /// 版本
    static let appVersion = "2.1.0"
    static let buildNumber = "21"
    /// 需要较长超时的接口（播发/保存调度 60s）
    static let longTimeout: TimeInterval = 60
}

extension Notification.Name {
    /// 会话失效（平台返回登录页 HTML 或未登录 JSON）时广播
    static let apiAuthLost = Notification.Name("ec.apiAuthLost")
}
