# 应急广播移动端 v2.1（iOS IPA）

阿坝县应急广播调度控制平台的移动端 App，iOS 原生 WKWebView 外壳 + 内置 H5（Vue 3 + Vant）。

## 目录

```
web/                     v2.1 前端源码（Vue 3 + Vant + Vite），构建产物在 web/dist
ios/                     iOS 工程
  YingJiGuangBo/
    App/                 SwiftUI 入口、WKWebView 外壳、Info.plist
    Core/                平台地址配置、WKURLSchemeHandler（静态资源 + /emergency 接口代理）
    Assets.xcassets/     应用图标
    web/                 构建后的 H5（作为 folder reference 打进 App 包）
  YingJiGuangBo.xcodeproj
  scripts/               生成 xcodeproj / 生成图标
scripts/build-ipa.sh     macOS 本地打包脚本
.github/workflows/ios.yml  GitHub Actions 云端打包（macos-15，未签名 IPA）
docs/接口清单.md          REA 抓取整理的平台接口清单
recon/                   REA 抓取原始数据（页面、JS、cookie、截图）
dist/                    打包产物（未签名 ipa）
```

## 架构

- H5 通过 `ecapp://local/index.html` 加载（App 包内 `web/`），页面里所有 `/emergency/*` 的 axios 请求由
  `WebSchemeHandler` 用 `URLSession` 代理到 `http://183.221.73.11:12002`，Cookie（JSESSIONID）由共享
  `HTTPCookieStorage` 维护，前端无需改动 baseURL，也无需处理跨域 / ATS。
- 平台登录必须带图形验证码：`GET /emergency/captcha/captchaImage` → 下发 JSESSIONID，
  `GET /emergency/login/encryptKey` → 本次 AES 密钥，`POST /emergency/login`（username / AES-ECB 加密后的
  password / validateCode / rememberMe）。登录页支持记住账号密码，会话过期自动回到登录页，只需重输验证码。
- v2 的免验证码自动登录接口 `/emergency/login/main` 在当前平台已不存在（404），v2.1 改为完整验证码登录。

## v2.1 变更

1. 登录：新增验证码登录页（`web/src/pages/Login.vue`）、AES-128-ECB 口令加密（`web/src/utils/aes.js`）、
   会话探测与失效回跳（`web/src/api/auth.js`、`web/src/api/request.js`）。
2. 新增「播发记录」页（`web/src/pages/Records.vue`）：应急播发 / 日常播发查询（`/broadcastQuery/*`）+ 终端响应明细。
3. iOS 打包：Swift WKWebView 外壳 + 内置 H5 + 接口代理 + 1024 应用图标，GitHub Actions 产出未签名 IPA。

## 构建

前端：

```bash
cd web
node node_modules/vite/bin/vite.js build
# 复制到 iOS 工程内置目录
rm -rf ../ios/YingJiGuangBo/web && cp -r dist ../ios/YingJiGuangBo/web
python3 ../ios/scripts/generate_xcodeproj.py
```

IPA（云端）：push 到 GitHub 后运行 workflow `build-ipa`，产物为 `YingJiGuangBo-unsigned.ipa`。
IPA（本地 macOS）：`bash scripts/build-ipa.sh`。

安装：未签名 IPA 用 Sideloadly / AltStore 以免费 Apple ID 侧载（7 天需重签）。
