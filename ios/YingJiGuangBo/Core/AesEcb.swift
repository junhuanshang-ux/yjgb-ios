import Foundation
import CommonCrypto

/// 平台登录口令加密：AES-128-ECB + PKCS7 + Base64
/// 与平台 login.js 的 encrypt(word, key) 一致：key 不足 16 位补 '0'，超过 16 位截断到 16 位。
enum AesEcb {
    static func encryptPassword(_ word: String, key: String) -> String {
        var keyBytes = Array(key.utf8)
        if keyBytes.count < 16 {
            keyBytes += [UInt8](repeating: 0x30, count: 16 - keyBytes.count) // '0'
        } else if keyBytes.count > 16 {
            keyBytes = Array(keyBytes.prefix(16))
        }
        let input = Array(word.utf8)
        var out = [UInt8](repeating: 0, count: input.count + kCCBlockSizeAES128)
        var numOut = 0
        let status = CCCrypt(
            CCOperation(kCCEncrypt),
            CCAlgorithm(kCCAlgorithmAES),
            CCOptions(kCCOptionECBMode | kCCOptionPKCS7Padding),
            keyBytes, kCCKeySizeAES128,
            nil,
            input, input.count,
            &out, out.count,
            &numOut
        )
        guard status == kCCSuccess, numOut > 0 else { return "" }
        return Data(out.prefix(numOut)).base64EncodedString()
    }
}
