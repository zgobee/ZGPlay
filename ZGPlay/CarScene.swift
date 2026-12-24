import SwiftUI
import CarPlay
import AVKit
import Combine

@MainActor
final class Shelf: ObservableObject {
    static let shared = Shelf()
    @Published var connection = "CarPlay Video • კავშირი არ არის"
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
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(shelf.connection).font(.footnote)
                    Text("CarPlay-ზე მხოლოდ MP4, MOV, M4V და HLS ბმულებია ხელმისაწვდომი, თუ აპს Apple-ის ნებართვა აქვს და მანქანას ვიდეოს მხარდაჭერა. YouTube იხსნება iPhone-ზე.").font(.caption).foregroundStyle(.secondary)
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
            .navigationTitle("ჩემი ვიდეოები")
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
    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didConnect interfaceController: CPInterfaceController) {
        controller = interfaceController
        let config = CPSessionConfiguration(delegate: self)
        session = config
        guard #available(iOS 26.4, *), config.supportsVideoPlayback else {
            Shelf.shared.connection = "CarPlay • ვიდეო მიუწვდომელია"
            interfaceController.setRootTemplate(CPListTemplate(title: "ZG Play", sections: []), animated: false, completion: nil)
            return
        }
        Shelf.shared.connection = "CarPlay • ვიდეო მხარდაჭერილია"
        let list = CPListTemplate(title: "ZG Play", sections: [])
        list.emptyViewTitleVariants = ["დაამატე ვიდეო iPhone-ზე"]
        interfaceController.setRootTemplate(list, animated: false, completion: nil)
        subscription = Shelf.shared.$clips.sink { [weak self] clips in
            let rows = clips.filter { !$0.isWeb }.prefix(30).map { clip -> CPListItem in
                let row = CPListItem(text: clip.name, detailText: clip.url.host)
                row.playbackConfiguration = CPPlaybackConfiguration(preferredPresentation: .video, playbackAction: .play, elapsedTime: .zero, duration: .indefinite)
                row.handler = { [weak self] _, done in
                    defer { done() }
                    guard let self else { return }
                    do {
                        let audio = AVAudioSession.sharedInstance()
                        try audio.setCategory(.playback, mode: .moviePlayback)
                        try audio.setActive(true)
                        self.player.replaceCurrentItem(with: AVPlayerItem(url: clip.url))
                        self.player.play()
                        self.controller?.pushTemplate(CPNowPlayingTemplate.shared, animated: true, completion: nil)
                    } catch { Shelf.shared.connection = error.localizedDescription }
                }
                return row
            }
            list.updateSections(rows.isEmpty ? [] : [CPListSection(items: rows)])
        }
    }
    func templateApplicationScene(_ scene: CPTemplateApplicationScene, didDisconnectInterfaceController interfaceController: CPInterfaceController) {
        subscription = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        controller = nil
        session = nil
        Shelf.shared.connection = "CarPlay Video • კავშირი არ არის"
    }
}
