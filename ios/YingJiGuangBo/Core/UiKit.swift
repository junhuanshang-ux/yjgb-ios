import SwiftUI

enum Theme {
    static let primary = Color(hex: 0x1E5EFF)
    static let primaryDark = Color(hex: 0x0B3BB5)
    static let bg = Color(hex: 0xF5F6FA)
    static let text1 = Color(hex: 0x1A1A1A)
    static let text2 = Color(hex: 0x646566)
    static let text3 = Color(hex: 0x969799)
    static let ok = Color(hex: 0x07C160)
    static let danger = Color(hex: 0xEE0A24)
    static let warn = Color(hex: 0xFF976A)
    static let blue = Color(hex: 0x1989FA)
    static let line = Color(hex: 0xF0F1F3)
}

extension Color {
    init(hex: UInt, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: alpha
        )
    }
}

/// 白色圆角卡片（可选标题）
struct SectionCard<Content: View>: View {
    var title: String? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title = title {
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Theme.text1)
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .padding(.bottom, 6)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Color.black.opacity(0.04), radius: 4, x: 0, y: 1)
        .padding(.horizontal, 12)
        .padding(.top, 10)
    }
}

/// 小标签
struct TagView: View {
    let text: String
    let color: Color

    init(_ text: String, _ color: Color = Theme.blue) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
            .lineLimit(1)
    }
}

/// 详情行（左标签右值）
struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top) {
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(Theme.text2)
            Spacer(minLength: 12)
            Text(value.isEmpty ? "—" : value)
                .font(.system(size: 14))
                .foregroundColor(Theme.text1)
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(Divider().padding(.leading, 14), alignment: .bottom)
    }
}

/// 表单行（左标签右控件）
struct FieldRow<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.system(size: 14))
                .foregroundColor(Theme.text2)
                .frame(width: 86, alignment: .leading)
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .overlay(Divider().padding(.leading, 14), alignment: .bottom)
    }
}

/// 可点击的选择行
struct PickerRow: View {
    let label: String
    let value: String
    let placeholder: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text(label)
                    .font(.system(size: 14))
                    .foregroundColor(Theme.text2)
                    .frame(width: 86, alignment: .leading)
                Text(value.isEmpty ? placeholder : value)
                    .font(.system(size: 14))
                    .foregroundColor(value.isEmpty ? Theme.text3 : Theme.text1)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Color(hex: 0xC8C9CC))
            }
            .contentShape(Rectangle())
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
        .overlay(Divider().padding(.leading, 14), alignment: .bottom)
    }
}

struct EmptyHint: View {
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.system(size: 30))
                .foregroundColor(Color(hex: 0xD0D4DB))
            Text(text)
                .font(.system(size: 13))
                .foregroundColor(Theme.text3)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }
}

struct PrimaryButton: ButtonStyle {
    var color: Color = Theme.primary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(color.opacity(configuration.isPressed ? 0.8 : 1))
            .clipShape(Capsule())
    }
}

struct SecondaryButton: ButtonStyle {
    var color: Color = Theme.primary

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .medium))
            .foregroundColor(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(color.opacity(configuration.isPressed ? 0.2 : 0.1))
            .clipShape(Capsule())
    }
}

/// 全局轻提示
final class ToastCenter: ObservableObject {
    static let shared = ToastCenter()
    @Published var message: String?
    private var work: DispatchWorkItem?

    func show(_ text: String) {
        DispatchQueue.main.async {
            self.message = text
            self.work?.cancel()
            let w = DispatchWorkItem { [weak self] in self?.message = nil }
            self.work = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.9, execute: w)
        }
    }
}

func toast(_ text: String) {
    ToastCenter.shared.show(text)
}

private struct ToastOverlay: ViewModifier {
    @ObservedObject private var center = ToastCenter.shared

    func body(content: Content) -> some View {
        content.overlay {
            if let m = center.message {
                Text(m)
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Color.black.opacity(0.78))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.horizontal, 32)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: center.message)
    }
}

extension View {
    func toastOverlay() -> some View { modifier(ToastOverlay()) }

    /// 统一的页面导航栏外观（品牌蓝底白字）
    func ecNavigationBar(_ title: String) -> some View {
        self
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.primary, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
    }
}

/// 简单日期格式化工具
enum Fmt {
    static func full(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.string(from: d)
    }

    static func hm(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm:00"
        return f.string(from: d)
    }

    static func dateOnly(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    static func size(_ n: Int) -> String {
        if n <= 0 { return "" }
        if n > 1048576 { return String(format: "%.1fMB", Double(n) / 1048576.0) }
        return "\(Int((Double(n) / 1024.0).rounded()))KB"
    }
}
