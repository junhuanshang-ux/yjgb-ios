#!/usr/bin/env bash
# 在 macOS 上本地打出未签名 ipa（然后用 Sideloadly / AltStore 用自己的 Apple ID 侧载安装）
# 用法：bash scripts/build-ipa.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT/ios"

xcodebuild \
  -project YingJiGuangBo.xcodeproj \
  -scheme YingJiGuangBo \
  -configuration Release \
  -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  -archivePath build/YingJiGuangBo.xcarchive \
  archive \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGN_ENTITLEMENTS="" \
  DEVELOPMENT_TEAM="" \
  ONLY_ACTIVE_ARCH=NO

rm -rf build/Payload && mkdir -p build/Payload
cp -R build/YingJiGuangBo.xcarchive/Products/Applications/YingJiGuangBo.app build/Payload/
cd build
rm -f YingJiGuangBo-unsigned.ipa
zip -qry YingJiGuangBo-unsigned.ipa Payload
shasum -a 256 YingJiGuangBo-unsigned.ipa
echo "完成: ios/build/YingJiGuangBo-unsigned.ipa"
