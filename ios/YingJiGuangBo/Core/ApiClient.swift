import Foundation

enum ApiError: LocalizedError {
    case unauthorized
    case server(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .unauthorized: return "登录已失效，请重新登录"
        case .server(let m): return m
        case .network(let m): return m
        }
    }
}

/// 平台接口客户端（原生 URLSession）：Cookie 由共享 HTTPCookieStorage 维护，
/// 会话失效时投递 `.apiAuthLost` 通知，由根视图切回登录页。
final class ApiClient {
    static let shared = ApiClient()

    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.httpCookieStorage = HTTPCookieStorage.shared
        cfg.httpShouldSetCookies = true
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 120
        cfg.httpAdditionalHeaders = ["User-Agent": "YingJiGuangBo/2.1 (iOS)"]
        session = URLSession(configuration: cfg)
    }

    // MARK: - 基础网络

    private func url(_ path: String, query: [String: String] = [:]) -> URL {
        var s = AppConfig.apiRoot + path
        if !query.isEmpty {
            let q = Self.formEncode(query)
            if !q.isEmpty { s += "?" + q }
        }
        return URL(string: s) ?? URL(string: AppConfig.apiRoot)!
    }

    static func formEncode(_ params: [String: String]) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return params.keys.sorted().map { k in
            let ek = k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k
            let ev = (params[k] ?? "").addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
            return "\(ek)=\(ev)"
        }.joined(separator: "&")
    }

    private func rawSend(_ req: URLRequest, timeout: TimeInterval) async throws -> (Data, HTTPURLResponse) {
        var r = req
        r.timeoutInterval = timeout
        do {
            let (data, resp) = try await session.data(for: r)
            guard let http = resp as? HTTPURLResponse else { throw ApiError.network("网络响应异常") }
            return (data, http)
        } catch let e as ApiError {
            throw e
        } catch {
            throw ApiError.network("网络请求失败：\(error.localizedDescription)")
        }
    }

    private func notifyAuthLost() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .apiAuthLost, object: nil)
        }
    }

    /// 解析业务响应；平台未登录时会 302 到登录页（HTML）或返回 {code:"1",msg:"未登录..."}
    private func interpret(_ data: Data, _ http: HTTPURLResponse) throws -> J {
        if http.statusCode == 401 || http.statusCode == 403 { throw ApiError.unauthorized }
        if let s = String(data: data, encoding: .utf8) {
            let head = String(s.prefix(600)).lowercased()
            if head.contains("<!doctype html") || head.contains("<html") || s.contains("verifyCode") {
                throw ApiError.unauthorized
            }
        }
        guard let obj = try? JSONSerialization.jsonObject(with: data) else {
            throw ApiError.server("响应解析失败")
        }
        guard let dict = obj as? J else { return ["data": obj] }
        let code = dict.str("code")
        let msg = dict.str("msg") + " " + dict.str("message")
        if code == "1" || code == "401" {
            if msg.contains("未登录") || msg.contains("登录超时") || msg.contains("重新登录") {
                throw ApiError.unauthorized
            }
        }
        return dict
    }

    func sendJSON(
        _ path: String,
        method: String = "POST",
        params: [String: String] = [:],
        query: [String: String] = [:],
        timeout: TimeInterval = 30
    ) async throws -> J {
        var req = URLRequest(url: url(path, query: query))
        req.httpMethod = method
        if method != "GET" {
            req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = Data(Self.formEncode(params).utf8)
        }
        let (data, http) = try await rawSend(req, timeout: timeout)
        do {
            return try interpret(data, http)
        } catch ApiError.unauthorized {
            notifyAuthLost()
            throw ApiError.unauthorized
        }
    }

    func sendMultipart(_ path: String, fields: [(String, String)], timeout: TimeInterval = 60) async throws -> J {
        let boundary = "----ECBoundary\(Int(Date().timeIntervalSince1970 * 1000))\(Int.random(in: 1000..<9999))"
        var body = Data()
        for (k, v) in fields {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(k)\"\r\n\r\n".utf8))
            body.append(Data(v.utf8))
            body.append(Data("\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))
        var req = URLRequest(url: url(path))
        req.httpMethod = "POST"
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let (data, http) = try await rawSend(req, timeout: timeout)
        do {
            return try interpret(data, http)
        } catch ApiError.unauthorized {
            notifyAuthLost()
            throw ApiError.unauthorized
        }
    }

    // MARK: - 登录（验证码）

    /// 图形验证码图片；响应会下发 JSESSIONID（存进共享 Cookie 存储）
    func fetchCaptcha() async -> Data? {
        let s = String(format: "%.6f", Double.random(in: 0..<1))
        guard let u = URL(string: AppConfig.apiRoot + "/captcha/captchaImage?type=math&s=" + s) else { return nil }
        var req = URLRequest(url: u)
        req.httpMethod = "GET"
        guard let (data, http) = try? await rawSend(req, timeout: 15), http.statusCode == 200, !data.isEmpty else {
            return nil
        }
        return data
    }

    func encryptKey() async throws -> String {
        var req = URLRequest(url: url("/login/encryptKey"))
        req.httpMethod = "GET"
        let (data, http) = try await rawSend(req, timeout: 10)
        guard http.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: data) as? J,
              obj.int("code") == 0,
              !obj.str("key").isEmpty else {
            throw ApiError.server("获取加密密钥失败，请刷新验证码重试")
        }
        return obj.str("key")
    }

    func login(username: String, password: String, validateCode: String) async throws {
        let key = try await encryptKey()
        let enc = AesEcb.encryptPassword(password, key: key)
        guard !enc.isEmpty else { throw ApiError.server("口令加密失败") }
        let params = [
            "username": username,
            "password": enc,
            "validateCode": validateCode.lowercased(),
            "rememberMe": "false"
        ]
        var req = URLRequest(url: url("/login"))
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data(Self.formEncode(params).utf8)
        let (data, _) = try await rawSend(req, timeout: 15)
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? J else {
            throw ApiError.server("登录响应异常")
        }
        if obj.int("code") == 0 { return }
        throw ApiError.server(obj.strOr("msg", "登录失败"))
    }

    func checkSession() async -> Bool {
        var req = URLRequest(url: url("/dict/area/getCurrentArea"))
        req.httpMethod = "GET"
        guard let (data, http) = try? await rawSend(req, timeout: 8), http.statusCode == 200 else { return false }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? J else { return false }
        return obj.int("status") == 200 && !obj.obj("data").isEmpty
    }

    func logout() async {
        var req = URLRequest(url: url("/logout"))
        req.httpMethod = "GET"
        _ = try? await rawSend(req, timeout: 8)
    }

    // MARK: - 文件下载（试听音频 / 附件）

    /// 支持三种入参：绝对 URL、/emergency/... 相对平台根、/AuxFile/... 平台根下路径
    func download(_ path: String) async -> Data? {
        let urlStr: String
        if path.hasPrefix("http") {
            urlStr = path
        } else if path.hasPrefix("/emergency") {
            urlStr = AppConfig.platformBase + path
        } else {
            urlStr = AppConfig.platformBase + path
        }
        let encoded = urlStr.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? urlStr
        guard let u = URL(string: urlStr) ?? URL(string: encoded) else { return nil }
        var req = URLRequest(url: u)
        req.httpMethod = "GET"
        guard let (data, http) = try? await rawSend(req, timeout: 30), http.statusCode == 200, !data.isEmpty else {
            return nil
        }
        if let s = String(data: data.prefix(300), encoding: .utf8), s.contains("<html") || s.contains("<!DOCTYPE") {
            return nil
        }
        return data
    }

    // MARK: - 首页监控

    func zhenAndcunStateTotal() async throws -> J {
        try await sendJSON("/resource/map/zhenAndcunStateTotal")
    }

    func findPlatformMessageLine() async throws -> J {
        try await sendJSON("/resource/platform/findPlatformMessageLine")
    }

    func getCurrentArea() async throws -> J {
        try await sendJSON("/dict/area/getCurrentArea", method: "GET")
    }

    // MARK: - 值班

    func initEbmList() async throws -> J {
        try await sendJSON("/duty/initEbmList", method: "GET")
    }

    func findErrorRecord() async throws -> J {
        try await sendJSON("/duty/findErrorRecord", method: "GET")
    }

    func findOffOrErrorDevice() async throws -> J {
        try await sendJSON("/duty/findOffOrErrorDevice", method: "GET")
    }

    func getEbrdtCount(_ ebmId: String) async throws -> J {
        try await sendJSON("/duty/getEbrdtCount", method: "GET", query: ["ebmId": ebmId])
    }

    // MARK: - 终端管理

    func findEbrdt(page: Int, rows: Int, info: [String: String]) async throws -> J {
        let data = (try? JSONSerialization.data(withJSONObject: info)) ?? Data("{}".utf8)
        let json = String(data: data, encoding: .utf8) ?? "{}"
        return try await sendJSON(
            "/resource/ebrdt/findEbrdt",
            params: ["page": String(page), "rows": String(rows), "info": json]
        )
    }

    func getSubAreasTree() async throws -> J {
        try await sendJSON("/dict/area/GetSubAreasTree", method: "GET")
    }

    func findSubResourceType(_ code: String = "0300") async throws -> J {
        try await sendJSON("/dict/resourceType/findSubResourceType", method: "GET", query: ["resTypeCodes": code])
    }

    func sendInfo(codes: String) async throws -> J {
        try await sendJSON("/resource/platform/sendInfo", params: ["omdType": "EBRDTInfo", "codes": codes])
    }

    func sendState(codes: String) async throws -> J {
        try await sendJSON("/resource/platform/sendState", params: ["omdType": "EBRDTState", "codes": codes])
    }

    // MARK: - 信息制作

    func eventTypeTree() async throws -> J {
        try await sendJSON("/dict/eventType/tree", params: [:], query: ["treeId": "0"])
    }

    func sevenitySelectAll() async throws -> J {
        try await sendJSON("/dict/sevenity/selectAll", method: "GET")
    }

    func mediaProgramTree() async throws -> J {
        try await sendJSON("/makeinfo/mediaResource/programTree", method: "GET")
    }

    func saveAndDispatch(_ fields: [(String, String)]) async throws -> J {
        try await sendMultipart("/makeinfo/saveAndDispatch", fields: fields, timeout: AppConfig.longTimeout)
    }

    func saveInfo(_ fields: [(String, String)]) async throws -> J {
        try await sendMultipart("/makeinfo/save", fields: fields, timeout: AppConfig.longTimeout)
    }

    // MARK: - 审核播发

    func findAccessInfo(page: Int, rows: Int, auditState: String) async throws -> J {
        var params = ["page": String(page), "rows": String(rows), "auditState": auditState]
        if auditState == "0" { params["dispatchState"] = "1" }
        return try await sendJSON("/access/info/findAccessInfo", params: params)
    }

    func getEbmDetail(_ ebmId: String) async throws -> J {
        try await sendJSON("/access/audit/getEbmDetail", method: "GET", query: ["ebmId": ebmId])
    }

    func orgByMe() async throws -> J {
        try await sendJSON("/dict/area/orgByMe", method: "GET")
    }

    func dispatch(ebmId: String, addAreaCode: String, addAreaName: String, resTypes: String) async throws -> J {
        try await sendJSON(
            "/access/audit/dispatch",
            params: ["ebmId": ebmId, "addAreaCode": addAreaCode, "addAreaName": addAreaName, "resTypes": resTypes],
            timeout: AppConfig.longTimeout
        )
    }

    func saveEbmMedia(_ ebmId: String) async throws -> J {
        try await sendJSON("/makeinfo/mediaResource/saveEbmMedia", params: ["ebmId": ebmId], timeout: AppConfig.longTimeout)
    }

    // MARK: - 日常播出：实时播出

    func findTumpetBrd(timeRange: String, page: Int, rows: Int) async throws -> J {
        try await sendJSON(
            "/daily/realtime/findTumpetBrd",
            params: ["type": timeRange, "ebmClass": "5", "page": String(page), "rows": String(rows)]
        )
    }

    func dailyRealTimeOpen(_ fields: [(String, String)]) async throws -> J {
        var params: [String: String] = [:]
        for (k, v) in fields { params[k] = v }
        return try await sendJSON("/daily/realtime/dailyRealTimeOpen", params: params, timeout: AppConfig.longTimeout)
    }

    func dailyClose(_ ebmId: String) async throws -> J {
        try await sendJSON("/daily/realtime/dailyClose", params: ["ebmId": ebmId])
    }

    func deleteDailyBroadcastInfo(_ taskId: String) async throws -> J {
        try await sendJSON("/daily/realtime/deleteDailyBroadcastInfo", params: ["taskId": taskId])
    }

    func findElementPrograms(_ filePaths: String) async throws -> J {
        try await sendJSON("/daily/realtime/findElementPrograms", method: "GET", query: ["filePaths": filePaths])
    }

    // MARK: - 日常播出：定时任务

    func findDailyBrdTask(page: Int, rows: Int) async throws -> J {
        try await sendJSON("/daily/task/findDailyBrdTask", params: ["page": String(page), "rows": String(rows)])
    }

    func saveTimingInfo(_ fields: [(String, String)]) async throws -> J {
        var params: [String: String] = [:]
        for (k, v) in fields { params[k] = v }
        return try await sendJSON("/daily/task/saveTimingInfo", params: params, timeout: AppConfig.longTimeout)
    }

    func delTimingInfo(_ taskId: String) async throws -> J {
        try await sendJSON("/daily/task/delTimingInfo", params: ["taskId": taskId])
    }

    func updateState(taskId: String, useFlag: Int) async throws -> J {
        try await sendJSON("/daily/task/updateState", params: ["taskId": taskId, "useFlag": String(useFlag)])
    }

    func findAllInChannel() async throws -> J {
        try await sendJSON("/daily/task/findAllInChannel", method: "GET")
    }

    func orgByMeContainEbrdtCode() async throws -> J {
        try await sendJSON("/dict/area/orgByMeContainEbrdtCode", method: "GET")
    }

    // MARK: - 播发记录查询

    func findEmerBroadcastQuery(_ params: [String: String]) async throws -> J {
        try await sendJSON("/broadcastQuery/findEmerBroadcastQuery", params: params)
    }

    func findDailyBroadcastQuery(_ params: [String: String]) async throws -> J {
        try await sendJSON("/broadcastQuery/findDailyBroadcastQuery", params: params)
    }

    func findEbrdtNumDetail(_ ebmId: String) async throws -> J {
        try await sendJSON("/broadcastQuery/findEbrdtNumDetail", params: ["ebmId": ebmId])
    }
}
