import Foundation
import WebKit
import UniformTypeIdentifiers

/// WKURLSchemeHandler：
/// 1) ecapp://local/assets/*、ecapp://local/index.html 等 → 读取 App 包内 web/ 下的静态文件（内置 H5）
/// 2) ecapp://local/emergency/*（以及 /push/*）→ 用 URLSession 代理到应急广播平台，并复用共享 Cookie 存储
///
/// 这样 H5 的 axios baseURL='/emergency' 在 App 内保持同源，无需改前端代码，
/// 也绕开了 WKWebView 直接访问 http 平台的 ATS / 跨域限制。
final class WebSchemeHandler: NSObject, WKURLSchemeHandler {

    private let session: URLSession
    private let webRoot: URL
    private let lock = NSLock()
    private var stoppedTasks = Set<ObjectIdentifier>()

    override init() {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpShouldSetCookies = true
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        config.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 YingJiGuangBo/2.1"
        ]
        self.session = URLSession(configuration: config)

        let bundleWeb = Bundle.main.resourceURL?.appendingPathComponent("web", isDirectory: true)
        self.webRoot = bundleWeb ?? URL(fileURLWithPath: "/nonexistent")
        super.init()
    }

    // MARK: - WKURLSchemeHandler

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url else {
            fail(urlSchemeTask, status: 400, message: "Bad request URL")
            return
        }
        let path = url.path.isEmpty ? "/" : url.path
        if AppConfig.proxyPrefixes.contains(where: { path.hasPrefix($0) }) {
            if urlSchemeTask.request.httpMethod == "OPTIONS" {
                respondOptions(urlSchemeTask)
            } else {
                proxy(urlSchemeTask, url: url, path: path)
            }
        } else {
            serveLocal(urlSchemeTask, url: url, path: path)
        }
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        let id = ObjectIdentifier(urlSchemeTask as AnyObject)
        lock.lock()
        stoppedTasks.insert(id)
        lock.unlock()
    }

    // MARK: - 静态文件

    private func serveLocal(_ task: WKURLSchemeTask, url: URL, path: String) {
        var rel = path
        while rel.hasPrefix("/") { rel.removeFirst() }
        if rel.isEmpty { rel = "index.html" }

        var fileURL = webRoot.appendingPathComponent(rel)
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            // 单页应用回退到 index.html
            fileURL = webRoot.appendingPathComponent("index.html")
        }
        // 防目录穿越
        let rootPath = webRoot.standardizedFileURL.path
        let targetPath = fileURL.standardizedFileURL.path
        guard targetPath.hasPrefix(rootPath), let data = try? Data(contentsOf: fileURL) else {
            fail(task, status: 404, message: "Not found: \(rel)")
            return
        }

        let mime = Self.mimeType(for: fileURL.pathExtension)
        let headers: [String: String] = [
            "Content-Type": mime,
            "Content-Length": "\(data.count)",
            "Cache-Control": "no-cache",
            "Access-Control-Allow-Origin": "*"
        ]
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!
        deliver(task, response: response, data: data)
    }

    // MARK: - 接口代理

    private func proxy(_ task: WKURLSchemeTask, url: URL, path: String) {
        var components = URLComponents(url: AppConfig.platformBase, resolvingAgainstBaseURL: false)!
        components.path = path
        components.percentEncodedQuery = url.query
        guard let upstreamURL = components.url else {
            fail(task, status: 500, message: "Bad upstream URL")
            return
        }

        var req = URLRequest(url: upstreamURL)
        req.httpMethod = task.request.httpMethod ?? "GET"
        req.timeoutInterval = 30
        req.cachePolicy = .reloadIgnoringLocalCacheData

        // 透传关键请求头
        if let headers = task.request.allHTTPHeaderFields {
            for (key, value) in headers {
                let lower = key.lowercased()
                if lower == "content-type" || lower == "accept" || lower == "accept-language"
                    || lower == "x-requested-with" || lower == "content-length" {
                    req.setValue(value, forHTTPHeaderField: key)
                }
            }
        }
        if req.value(forHTTPHeaderField: "Content-Type") == nil && req.httpMethod != "GET" && req.httpMethod != "HEAD" {
            req.setValue("application/x-www-form-urlencoded; charset=UTF-8", forHTTPHeaderField: "Content-Type")
        }
        if let body = Self.readBody(from: task.request) {
            req.httpBody = body
        }

        let id = ObjectIdentifier(task as AnyObject)
        session.dataTask(with: req) { [weak self] data, response, error in
            guard let self = self else { return }
            if self.isStopped(id) { return }
            if let error = error {
                self.fail(task, status: 502, message: "上游请求失败: \(error.localizedDescription)")
                return
            }
            guard let http = response as? HTTPURLResponse else {
                self.fail(task, status: 502, message: "上游响应无效")
                return
            }
            let body = data ?? Data()
            var headers: [String: String] = [
                "Access-Control-Allow-Origin": "*",
                "Cache-Control": "no-store"
            ]
            if let ct = http.value(forHTTPHeaderField: "Content-Type") {
                headers["Content-Type"] = ct
            } else {
                headers["Content-Type"] = "application/json;charset=UTF-8"
            }
            headers["Content-Length"] = "\(body.count)"
            guard let out = HTTPURLResponse(url: url, statusCode: http.statusCode, httpVersion: "HTTP/1.1", headerFields: headers) else {
                self.fail(task, status: 502, message: "响应构造失败")
                return
            }
            self.deliver(task, response: out, data: body)
        }.resume()
    }

    private func respondOptions(_ task: WKURLSchemeTask) {
        let headers: [String: String] = [
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
            "Access-Control-Allow-Headers": "Content-Type, Accept, X-Requested-With, Authorization",
            "Content-Length": "0"
        ]
        guard let url = task.request.url,
              let response = HTTPURLResponse(url: url, statusCode: 204, httpVersion: "HTTP/1.1", headerFields: headers) else {
            return
        }
        deliver(task, response: response, data: Data())
    }

    // MARK: - 工具

    private static func readBody(from request: URLRequest) -> Data? {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return data
    }

    private static func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "html", "htm": return "text/html; charset=utf-8"
        case "js", "mjs": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json": return "application/json; charset=utf-8"
        case "svg": return "image/svg+xml"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "webp": return "image/webp"
        case "ico": return "image/x-icon"
        case "woff": return "font/woff"
        case "woff2": return "font/woff2"
        case "ttf": return "font/ttf"
        case "mp3": return "audio/mpeg"
        case "mp4": return "video/mp4"
        case "txt": return "text/plain; charset=utf-8"
        default:
            if let type = UTType(filenameExtension: ext), let mime = type.preferredMIMEType {
                return mime
            }
            return "application/octet-stream"
        }
    }

    private func isStopped(_ id: ObjectIdentifier) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return stoppedTasks.contains(id)
    }

    private func deliver(_ task: WKURLSchemeTask, response: URLResponse, data: Data) {
        let id = ObjectIdentifier(task as AnyObject)
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.isStopped(id) else { return }
            task.didReceive(response)
            if !data.isEmpty {
                task.didReceive(data)
            }
            task.didFinish()
        }
    }

    private func fail(_ task: WKURLSchemeTask, status: Int, message: String) {
        guard let url = task.request.url else { return }
        let payload = "{\"status\":\(status),\"message\":\"\(message)\"}".data(using: .utf8) ?? Data()
        let headers: [String: String] = [
            "Content-Type": "application/json; charset=utf-8",
            "Content-Length": "\(payload.count)",
            "Access-Control-Allow-Origin": "*"
        ]
        guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else {
            return
        }
        deliver(task, response: response, data: payload)
    }
}
