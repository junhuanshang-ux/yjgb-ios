# 应急广播移动端 v2.1（iOS 原生）

阿坝县应急广播调度控制平台的 **原生 iOS App**（SwiftUI + URLSession + AVFoundation，无 WebView / 无内置 H5）。

## 目录

```
ios/                        iOS 原生工程
  YingJiGuangBo/
    App/                    SwiftUI 入口、RootView、AppState、MainTabView、Info.plist
    Core/                   AppConfig、ApiClient（平台接口）、AesEcb（登录口令加密）、
                            Json（字典/树工具）、Scrapped（已报废终端过滤）、UiKit（主题组件）、AudioPlayer（试听）
    Features/
      Login/LoginView.swift         验证码登录（图形验证码 + AES 口令 + 记住密码）
      Home/HomeView.swift           首页监控（设备统计 / 在线率环 / 平台状态 / 乡镇明细）
      Duty/DutyView.swift           值班（待处理 / 已处理 / 异常 / 离线故障 + 消息详情）
      Terminal/TerminalView.swift   终端管理（搜索/筛选/分页/详情/信息与状态上报）
      Emergency/MakeInfoView.swift  信息制作（事件类型/级别/区域/发布手段/媒资/调度播发/草稿）
      Emergency/AuditView.swift     审核播发（待审核/已审核/后补、详情、附件试听、审核调度）
      Broadcast/RealtimeView.swift  实时播出（话筒/调频/U盘/通道/节目库/文转语 + 播出记录）
      Broadcast/TimingView.swift    定时节目（新增/启停/删除/试听）
      Records/RecordsView.swift     播发记录（应急播发/日常播发 + 终端响应明细）
      Common/TreePicker.swift       多选树、级联选择、单选/多选列表
    Assets.xcassets/               应用图标（1024，蓝色喇叭 + 应急广播）
  YingJiGuangBo.xcodeproj/         由 scripts/generate_xcodeproj.py 生成
  scripts/                         generate_xcodeproj.py / generate_app_icon.py
scripts/build-ipa.sh              macOS 本地打包脚本
.github/workflows/ios.yml         GitHub Actions 云端打包（macos-15，未签名 IPA）
docs/接口清单.md                   REA 抓取整理的平台接口清单（212 个接口 / 26 类）
recon/                            REA 抓取原始数据（页面、JS、cookie、截图）
web/                              v2.1 H5 源码（仅作接口/字段参考，iOS 工程不再使用）
dist/                             打包产物（未签名 ipa）
```

## 架构（原生）

- 网络：`ApiClient` 用 `URLSession` + 共享 `HTTPCookieStorage` 直连平台 `http://183.221.73.11:12002/emergency`（`Info.plist` 已开 `NSAllowsArbitraryLoads`）。
  表单以 `application/x-www-form-urlencoded` 提交；信息制作/草稿接口按平台要求走 `multipart/form-data`。
  会话失效（平台返回登录页 HTML 或 `{"code":"1","msg":"未登录…"}`）时 `ApiClient` 发出 `.apiAuthLost`，根视图切回登录页。
- 登录：`GET /captcha/captchaImage?type=math` 下发 JSESSIONID → `GET /login/encryptKey` 取随机密钥 →
  口令 `AES-128-ECB/PKCS7`（key 不足 16 位补 '0'、超出截断）后 `POST /login`（username/password/validateCode/rememberMe）。
  「记住账号密码」存 `UserDefaults`，会话过期后只需重输验证码。
  （v2 使用的免验证码接口 `/login/main` 在当前平台已 404，故 v2.1 改为完整验证码登录。）
- 数据过滤：已报废终端（27 台）在终端列表、首页统计、值班「离线故障设备」中按 `Scrapped` 配置剔除。
- 试听：`ApiClient.download` 带 Cookie 下载音频 Data，`AudioController`（AVAudioPlayer）播放，支持候选路径回退。
- 主界面 5 个 Tab：首页 / 值班 / 应急（信息制作、审核播发）/ 播出（实时播出、定时播出、播发记录）/ 终端。

## 构建

前端无关；iOS 工程提交到 GitHub 后由 Actions 在 macos-15 上归档未签名 `.app` 并打包 IPA。
本地 macOS 可用 `bash scripts/build-ipa.sh`。

修改 Swift 文件后重生成工程：

```bash
python3 ios/scripts/generate_xcodeproj.py
```

安装：未签名 IPA 用 Sideloadly / AltStore 以免费 Apple ID 侧载（7 天需重签）。
平台地址在 `ios/YingJiGuangBo/Core/AppConfig.swift` 修改。
