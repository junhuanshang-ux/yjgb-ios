import SwiftUI

struct LoginView: View {
    @EnvironmentObject var app: AppState

    @AppStorage("ec_login_user") private var savedUser = "admin"
    @AppStorage("ec_login_pass") private var savedPass = ""
    @AppStorage("ec_login_remember") private var remember = true

    @State private var username = ""
    @State private var password = ""
    @State private var code = ""
    @State private var captcha: UIImage?
    @State private var captchaSeed = 0
    @State private var loading = false
    @State private var captchaLoading = false

    @FocusState private var focused: Field?
    private enum Field { case user, pass, code }

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            VStack(spacing: 0) {
                brandHeader
                formCard
                    .padding(.top, -28)
                Text("登录状态过期后会自动回到此页，重新输入验证码即可")
                    .font(.system(size: 12))
                    .foregroundColor(Theme.text3)
                    .padding(.top, 18)
                    .padding(.horizontal, 32)
                    .multilineTextAlignment(.center)
                Spacer()
            }
        }
        .onAppear {
            if username.isEmpty { username = savedUser.isEmpty ? "admin" : savedUser }
            if password.isEmpty { password = savedPass }
        }
        .task(id: captchaSeed) {
            captchaLoading = true
            let data = await ApiClient.shared.fetchCaptcha()
            captchaLoading = false
            if let data = data, let img = UIImage(data: data) {
                captcha = img
            }
        }
    }

    private var brandHeader: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 64, height: 64)
                Image(systemName: "megaphone.fill")
                    .font(.system(size: 28))
                    .foregroundColor(.white)
            }
            Text("应急广播移动端")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
            Text("阿坝县应急广播调度控制平台")
                .font(.system(size: 12))
                .foregroundColor(.white.opacity(0.85))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 64)
        .padding(.bottom, 56)
        .background(
            LinearGradient(colors: [Color(hex: 0x1E5EFF), Color(hex: 0x3F7BFF)], startPoint: .top, endPoint: .bottom)
        )
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("账号登录")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(Theme.text1)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Text("用户名").font(.system(size: 14)).foregroundColor(Theme.text2).frame(width: 58, alignment: .leading)
                    TextField("请输入用户名", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.username)
                        .focused($focused, equals: .user)
                }
                .padding(.horizontal, 16).padding(.vertical, 12)

                Divider().padding(.horizontal, 16)

                HStack(spacing: 10) {
                    Text("密码").font(.system(size: 14)).foregroundColor(Theme.text2).frame(width: 58, alignment: .leading)
                    SecureField("请输入密码", text: $password)
                        .textContentType(.password)
                        .focused($focused, equals: .pass)
                        .submitLabel(.next)
                        .onSubmit { focused = .code }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)

                Divider().padding(.horizontal, 16)

                HStack(spacing: 10) {
                    Text("验证码").font(.system(size: 14)).foregroundColor(Theme.text2).frame(width: 58, alignment: .leading)
                    TextField("请输入右侧验证码", text: $code)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.asciiCapable)
                        .focused($focused, equals: .code)
                        .submitLabel(.done)
                        .onSubmit { submit() }
                    Button {
                        captchaSeed += 1
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(hex: 0xF2F3F5))
                            if let img = captcha {
                                Image(uiImage: img)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                ProgressView().scaleEffect(0.7)
                            }
                        }
                        .frame(width: 96, height: 36)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }

            HStack {
                Button {
                    remember.toggle()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: remember ? "checkmark.square.fill" : "square")
                            .foregroundColor(remember ? Theme.primary : Theme.text3)
                        Text("记住账号密码").font(.system(size: 13)).foregroundColor(Theme.text2)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Button("看不清？换一张") { captchaSeed += 1 }
                    .font(.system(size: 13))
                    .foregroundColor(Theme.primary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            Button {
                submit()
            } label: {
                if loading {
                    HStack(spacing: 8) {
                        ProgressView().tint(.white)
                        Text("登录中...")
                    }
                } else {
                    Text("登 录")
                }
            }
            .buttonStyle(PrimaryButton())
            .disabled(loading)
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 18)
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: Theme.primary.opacity(0.12), radius: 16, x: 0, y: 6)
        .padding(.horizontal, 16)
    }

    private func submit() {
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if u.isEmpty { toast("请输入用户名"); return }
        if password.isEmpty { toast("请输入密码"); return }
        if c.isEmpty { toast("请输入验证码"); return }
        if loading { return }
        focused = nil
        loading = true
        Task {
            do {
                try await ApiClient.shared.login(username: u, password: password, validateCode: c)
                await MainActor.run {
                    loading = false
                    if remember {
                        savedUser = u
                        savedPass = password
                    } else {
                        savedUser = ""
                        savedPass = ""
                    }
                    toast("登录成功")
                    app.didLogin()
                }
            } catch {
                await MainActor.run {
                    loading = false
                    toast(error.localizedDescription)
                    code = ""
                    captchaSeed += 1
                }
            }
        }
    }
}
