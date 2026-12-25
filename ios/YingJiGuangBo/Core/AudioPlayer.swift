import Foundation\nimport AVFoundation\nimport SwiftUI

/// 试听音频播放（先走 ApiClient 带 Cookie 下载 Data，再用 AVAudioPlayer 播放）
final class AudioController: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = AudioController()

    @Published var title: String = ""
    @Published var playing: Bool = false
    @Published var loading: Bool = false

    private var player: AVAudioPlayer?

    private override init() {
        super.init()
    }

    func toggle(path: String, title: String) {
        toggleCandidates([path], title: title)
    }

    /// 依次尝试候选地址，下载到第一个有效音频后播放
    func toggleCandidates(_ paths: [String], title: String) {
        if playing && self.title == title {
            stop()
            return
        }
        stop()
        self.title = title
        loading = true
        Task { [weak self] in
            var data: Data?
            for p in paths {
                if let d = await ApiClient.shared.download(p), !d.isEmpty {
                    data = d
                    break
                }
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.loading = false
                guard let d = data else {
                    toast("音频加载失败")
                    return
                }
                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playback, mode: .default)
                    try session.setActive(true)
                    let p = try AVAudioPlayer(data: d)
                    p.delegate = self
                    self.player = p
                    if p.play() {
                        self.playing = true
                    } else {
                        toast("音频播放失败")
                    }
                } catch {
                    toast("音频播放失败")
                }
            }
        }
    }

    func stop() {
        player?.stop()
        player = nil
        playing = false
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            self.playing = false
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        DispatchQueue.main.async {
            self.playing = false
            toast("音频播放失败")
        }
    }
}

/// 行内试听条
struct AudioBar: View {
    @ObservedObject private var audio = AudioController.shared

    var body: some View {
        if audio.loading || audio.playing || !audio.title.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: audio.loading ? "hourglass" : (audio.playing ? "speaker.wave.2.fill" : "speaker.fill"))
                    .foregroundColor(Theme.primary)
                Text(audio.loading ? "加载音频..." : (audio.title.isEmpty ? "—" : audio.title))
                    .font(.system(size: 13))
                    .foregroundColor(Theme.text2)
                    .lineLimit(1)
                Spacer()
                if audio.playing {
                    Button("停止") { audio.stop() }
                        .buttonStyle(SecondaryButton(color: Theme.danger))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Theme.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }
}
