import SwiftUI
import CarPlay
import AVKit
import MediaPlayer
import AVFoundation
import Combine

@MainActor
final class Shelf: ObservableObject {
    static let shared = Shelf()
    @Published var connection = "CarPlay-ის აპის სცენა არ დაკავშირებულა"
    @Published var lastConnection = UserDefaults.standard.string(forKey: "lastCarScene") ?? "ჯერ არასოდეს"
    func reportConnection(_ value: String) {
        connection = value
        lastConnection = "\(Date().formatted(date: .abbreviated, time: .standard)) • \(value)"
        UserDefaults.standard.set(lastConnection, forKey: "lastCarScene")
    }
    static var testClip: Clip? {
        Bundle.main.url(forResource: "ZGTest", withExtension: "mp4").map { Clip(url: $0, name: "ZGPlay • Offline video test") }
    }
    @Published private(set) var clips: [Clip] = [] {
        didSet {
            if let data = try? JSONEncoder().encode(clips) {
                UserDefaults.standard.set(data, forKey: "saved.v2")
            }
        }
    }
    private init() {
        if let data = UserDefaults.standard.data(forKey: "saved.v2"),
           let saved = try? JSONDecoder().decode([Clip].self, from: data) { clips = saved }
    }
    func add(_ clip: Clip) {
        clips = [clip] + clips.filter { $0.id != clip.id }
    }
    func delete(_ offsets: IndexSet) { clips.remove(atOffsets: offsets) }
}

struct ShelfView: View {
    @ObservedObject var shelf = Shelf.shared
    let open: (Clip) -> Void
    @State var address: String
    @State var title: String
    @State private var invalid = false
    @State private var route = "უცნობია"
    private func refreshRoute() {
        route = AVAudioSession.sharedInstance().currentRoute.outputs.map { "\($0.portType.rawValue) • \($0.portName)" }.joined(separator: ", ")
    }
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(shelf.connection).font(.footnote)
                    Text("ბოლო სცენა: " + shelf.lastConnection).font(.caption)
                    Text("აუდიო მარშრუტი: " + route).font(.caption)
                    Text("Apple-ის ვიდეო უფლება და თავსებადი მანქანა საჭიროა. აუდიო მარშრუტი მარტო ვიდეოს მხარდაჭერას არ ნიშნავს.").font(.caption).foregroundStyle(.secondary)
                    Button("მარშრუტის განახლება") { refreshRoute() }
                }
                Section("ოფლაინ ტესტი") {
                    if let clip = Shelf.testClip {
                        Button("ტესტი iPhone-ზე") { dismiss(); open(clip) }
                    } else { Text("ტესტის ფაილი არ არის შეფუთული") }
                    Text("CarPlay-ის მენიუში აირჩიე იგივე ტესტი — ინტერნეტი არ სჭირდება. მხოლოდ დაპარკინგებულ მანქანაში.").font(.caption)
                }
                Section("დამატება") {
                    TextField("სახელი", text: $title)
                    TextField("https://…", text: $address).keyboardType(.URL).autocorrectionDisabled().textInputAutocapitalization(.never)
                    Button("შენახვა") {
                        guard let clip = Clip.make(address, title: title) else { invalid = true; return }
                        shelf.add(clip)
                        invalid = false
                        address = ""
                        title = ""
                    }
                    if invalid { Text("ჩასვი YouTube-ის ან ვიდეოს პირდაპირი HTTPS ბმული.").foregroundStyle(.orange) }
                }
                Section("შენახული") {
                    ForEach(shelf.clips) { clip in
                        Button {
                            dismiss()
                            open(clip)
                        } label: {
                            Label(clip.name, systemImage: clip.isWeb ? "iphone" : "play.rectangle")
                        }
                    }.onDelete(perform: shelf.delete)
                }
            }
            .navigationTitle("ჩემი ვიდეოები • 0.5")
            .onAppear { refreshRoute() }
            .toolbar { Button("დახურვა") { dismiss() } }
        }
    }
}

struct DirectPlayer: View {
    let clip: Clip
    @State private var player = AVPlayer()
    var body: some View {
        VideoPlayer(player: player).onAppear {
            player.replaceCurrentItem(with: AVPlayerItem(url: clip.url))
            player.play()
        }.onDisappear { player.pause(); player.replaceCurrentItem(with: nil) }
    }
}

@MainActor
final class CarScene: UIResponder, CPTemplateApplicationSceneDelegate, CPSessionConfigurationDelegate {
    private var controller: CPInterfaceController?
    private var session: CPSessionConfiguration?
    private var subscription: AnyCancellable?
    private let player = AVPlayer()
    private var active: Clip?
    private var ticker: Any?
    private var itemStatus: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var commandTargets: [(MPRemoteCommand, Any)] = []
    private var rows: [String: CPListItem] = [:]

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController) {
        controller = interfaceController
        let config = CPSessionConfiguration(delegate: self)
        session = config
        guard #available(iOS 26.4, *), config.supportsVideoPlayback else {
            Shelf.shared.reportConnection("CarPlay სცენა გაიხსნა • ვიდეო მხარდაჭერილი არ არის")
            let list = CPListTemplate(title: "ZGPlay", sections: [])
            list.emptyViewTitleVariants = ["Video unavailable on this host"]
            interfaceController.setRootTemplate(list, animated: false, completion: nil)
            return
        }
        Shelf.shared.reportConnection("CarPlay სცენა გაიხსნა • Video supported")
        player.allowsExternalPlayback = true
        let list = CPListTemplate(title: "ZGPlay Video", sections: [])
        list.emptyViewTitleVariants = ["Add a direct video on iPhone"]
        interfaceController.setRootTemplate(list, animated: false, completion: nil)
        installCommands()
        ticker = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 600), queue: .main) { [weak self] _ in
            Task { @MainActor in self?.updatePlayback() }
        }
        subscription = Shelf.shared.$clips.sink { [weak self] clips in
            guard let self else { return }
            var all = Array(clips.filter { !$0.isWeb }.prefix(29))
            if let test = Shelf.testClip { all.insert(test, at: 0) }
            self.rows.removeAll()
            let items = all.map { clip -> CPListItem in
                let row = CPListItem(text: clip.name, detailText: clip.url.isFileURL ? "Offline • 8 seconds" : clip.url.host)
                self.rows[clip.id] = row
                row.playbackConfiguration = CPPlaybackConfiguration(preferredPresentation: .video, playbackAction: .play, elapsedTime: .zero, duration: .indefinite)
                row.handler = { [weak self] _, done in
                    defer { done() }
                    guard let self else { return }
                    if self.active?.id == clip.id && self.player.rate != 0 {
                        self.player.pause()
                        self.updatePlayback()
                    } else {
                        self.play(clip)
                    }
                }
                return row
            }
            list.updateSections(items.isEmpty ? [] : [CPListSection(items: items)])
            self.updatePlayback()
        }
    }

    private func play(_ clip: Clip) {
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playback, mode: .moviePlayback)
            try audio.setActive(true)
            if active?.id != clip.id || player.currentItem == nil {
                clearItemObservers()
                NotificationCenter.default.post(name: .carPlayerStarted, object: nil)
                active = clip
                let item = AVPlayerItem(url: clip.url)
                player.replaceCurrentItem(with: item)
                itemStatus = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                    Task { @MainActor in
                        guard let self, self.player.currentItem === item else { return }
                        if item.status == .failed {
                            Shelf.shared.reportConnection("Video error: " + (item.error?.localizedDescription ?? "Unknown"))
                            self.player.pause()
                        }
                        self.updatePlayback()
                    }
                }
                endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
                    Task { @MainActor in
                        self?.player.pause()
                        self?.player.seek(to: .zero)
                        self?.updatePlayback()
                    }
                }
            }
            player.play()
            updatePlayback()
        } catch { Shelf.shared.reportConnection("Audio session error: " + error.localizedDescription) }
    }

    private func installCommands() {
        let commands = MPRemoteCommandCenter.shared()
        commandTargets = [
            (commands.playCommand, commands.playCommand.addTarget { [weak self] _ in
                Task { @MainActor in if self?.active != nil { self?.player.play(); self?.updatePlayback() } }
                return .success
            }),
            (commands.pauseCommand, commands.pauseCommand.addTarget { [weak self] _ in
                Task { @MainActor in self?.player.pause(); self?.updatePlayback() }
                return .success
            }),
            (commands.togglePlayPauseCommand, commands.togglePlayPauseCommand.addTarget { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.active != nil else { return }
                    if self.player.rate == 0 { self.player.play() } else { self.player.pause() }
                    self.updatePlayback()
                }
                return .success
            })
        ]
    }

    private func updatePlayback() {
        guard #available(iOS 26.4, *) else { return }
        let elapsed = player.currentTime()
        let duration = player.currentItem?.duration ?? .indefinite
        for (id, row) in rows {
            let selected = active?.id == id
            row.playbackConfiguration = CPPlaybackConfiguration(preferredPresentation: .video, playbackAction: selected && player.rate != 0 ? .pause : .play, elapsedTime: selected && elapsed.seconds.isFinite ? elapsed : .zero, duration: selected && duration.seconds.isFinite ? duration : .indefinite)
        }
        guard let active else { return }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: active.name,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.video.rawValue,
            MPNowPlayingInfoPropertyPlaybackRate: player.rate,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: elapsed.seconds.isFinite ? elapsed.seconds : 0
        ]
        if duration.seconds.isFinite { info[MPMediaItemPropertyPlaybackDuration] = duration.seconds }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func clearItemObservers() {
        itemStatus = nil
        if let observer = endObserver { NotificationCenter.default.removeObserver(observer) }
        endObserver = nil
    }

    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        subscription = nil
        if let ticker { player.removeTimeObserver(ticker) }
        ticker = nil
        clearItemObservers()
        for (command, token) in commandTargets { command.removeTarget(token) }
        commandTargets = []
        rows = [:]
        player.pause()
        player.replaceCurrentItem(with: nil)
        active = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        controller = nil
        session = nil
        Shelf.shared.reportConnection("CarPlay სცენა გაითიშა")
    }
}

extension Notification.Name {
    static let carPlayerStarted = Notification.Name("ZGPlay.carPlayerStarted")
}
