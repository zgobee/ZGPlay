import SwiftUI
import CarPlay
import AVKit
import WebKit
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
                    if Bundle.main.object(forInfoDictionaryKey: "ZGCarBrowser") as? Bool == true {
                        Text("საცდელი რეჟიმი • YouTube-ის სანიშნეები გამოჩნდება მხოლოდ იმ შემთხვევაში, თუ iOS მანქანის ვებფანჯარას გახსნის.").font(.caption)
                    } else {
                    Text("CarPlay-ზე მხოლოდ MP4, MOV, M4V და HLS ბმულებია ხელმისაწვდომი, თუ აპს Apple-ის ნებართვა აქვს და მანქანას ვიდეოს მხარდაჭერა. YouTube იხსნება iPhone-ზე.").font(.caption).foregroundStyle(.secondary)
                    }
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

// Experimental, selected only by Parked.plist. The OS must provide the car scene.
@MainActor
final class ParkedScene: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var session: ParkedSession?
    func scene(_ scene: UIScene, willConnectTo connection: UISceneSession, options: UIScene.ConnectionOptions) {
        guard connection.role.rawValue == "UIWindowSceneSessionRoleCarPlay",
              let screen = scene as? UIWindowScene else { return }
        let model = ParkedSession()
        session = model
        let car = UIWindow(windowScene: screen)
        car.rootViewController = UIHostingController(rootView: ParkedPanel(model: model).preferredColorScheme(.dark))
        window = car
        car.isHidden = false
        Shelf.shared.connection = "ZG Play • მანქანის ეკრანი დაკავშირებულია"
    }
    func sceneWillResignActive(_ scene: UIScene) { session?.lock() }
    func sceneDidEnterBackground(_ scene: UIScene) { session?.lock() }
    func sceneDidDisconnect(_ scene: UIScene) {
        session?.lock()
        window?.isHidden = true
        window = nil
        session = nil
        Shelf.shared.connection = "CarPlay Video • კავშირი არ არის"
    }
}

@MainActor
final class ParkedSession: ObservableObject {
    @Published private(set) var browser: Browser?
    func unlock() {
        guard browser == nil else { return }
        NotificationCenter.default.post(name: .parkedPlayerStarted, object: nil)
        browser = Browser()
    }
    func lock() {
        browser?.web.pauseAllMediaPlayback(completionHandler: nil)
        browser?.web.stopLoading()
        browser = nil
    }
}

extension Notification.Name {
    static let parkedPlayerStarted = Notification.Name("ZGPlay.parkedPlayerStarted")
}

struct ParkedPanel: View {
    @ObservedObject var model: ParkedSession
    var body: some View {
        if let browser = model.browser {
            CarYouTube(browser: browser, lock: model.lock)
        } else {
            VStack(spacing: 12) {
                Text("ZG PLAY").font(.headline).foregroundStyle(.mint)
                Text("ვიდეო მხოლოდ გაჩერებულ მანქანაში").font(.title3)
                Text("მოძრაობამდე დახურე ვიდეო. აპი სიჩქარეს ვერ ადგენს.").font(.footnote)
                Button("გაჩერებული ვარ • YouTube") { model.unlock() }
                    .buttonStyle(.borderedProminent).tint(.teal).controlSize(.large)
            }.multilineTextAlignment(.center).padding()
        }
    }
}

struct CarYouTube: View {
    @ObservedObject var browser: Browser
    @ObservedObject private var shelf = Shelf.shared
    let lock: () -> Void
    @State private var saved = false
    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 2) {
                Button { lock() } label: { Image(systemName: "stop.fill").foregroundStyle(.red).frame(width: 52,height: 48) }.accessibilityLabel("გაჩერება")
                Button { saved = false; browser.start() } label: { Image(systemName: "house.fill").frame(width: 52,height: 48) }.accessibilityLabel("YouTube")
                Button { saved.toggle() } label: { Image(systemName: saved ? "play.rectangle" : "bookmark.fill").frame(width: 52,height: 48) }.accessibilityLabel("შენახული")
                Button { saved = false; browser.web.goBack() } label: { Image(systemName: "chevron.left").frame(width: 52,height: 48) }.accessibilityLabel("უკან")
            }.tint(.mint)
            ZStack {
                WebPanel(web: browser.web).opacity(saved ? 0 : 1).allowsHitTesting(!saved)
                if saved {
                    let pages = shelf.clips.filter { $0.isWeb }
                    if pages.isEmpty {
                        Text("შეინახე YouTube-ის ბმული ZGPlay-ში iPhone-ზე").multilineTextAlignment(.center)
                    } else {
                        List(pages) { clip in
                            Button(clip.name) { browser.search(clip.id); saved = false }.frame(minHeight: 44)
                        }
                    }
                }
            }
        }.onChange(of: saved) { _, visible in
            if visible { browser.web.pauseAllMediaPlayback(completionHandler: nil) }
        }.overlay(alignment: .bottom) {
            if !browser.message.isEmpty {
                Button(browser.message + " ×") { browser.message = "" }.padding(6).background(.black)
            }
        }
    }
}
