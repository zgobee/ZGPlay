import SwiftUI
import WebKit
import AVKit
import AVFoundation

@main
struct ZGPlayApp: App {
    var body: some Scene {
        WindowGroup { PlayerScreen().preferredColorScheme(.dark) }
    }
}

@MainActor
final class Browser: NSObject, ObservableObject, WKNavigationDelegate {
    let web: WKWebView
    @Published var message = ""
    @Published var canBack = false
    @Published var filtering = false
    private var rules: WKContentRuleList?
    private let home = URL(string: "https://m.youtube.com/")!

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.allowsAirPlayForMediaPlayback = true
        web = WKWebView(frame: .zero, configuration: config)
        super.init()
        web.navigationDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.isOpaque = false
        web.backgroundColor = .black
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        } catch { message = error.localizedDescription }
        let json = #"""
        [{"trigger": {"url-filter": "^https?://([a-z0-9-]+\\.)*doubleclick\\.net/"}, "action": {"type": "block"}}, {"trigger": {"url-filter": "^https?://([a-z0-9-]+\\.)*googlesyndication\\.com/"}, "action": {"type": "block"}}, {"trigger": {"url-filter": "^https?://([a-z0-9-]+\\.)*googleadservices\\.com/"}, "action": {"type": "block"}}]
        """#
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "ZGFilter1", encodedContentRuleList: json) { [weak self] list, error in
            guard let self else { return }
            self.rules = list
            if let list, UserDefaults.standard.object(forKey: "filterEnabled") as? Bool != false {
                self.web.configuration.userContentController.add(list)
                self.configurePlayer(true)
                self.filtering = true
            } else if list == nil { self.message = error?.localizedDescription ?? "ფილტრი ვერ ჩაირთო" }
            if self.web.url == nil && !self.web.isLoading { self.start() }
        }
    }
    private func configurePlayer(_ enabled: Bool) {
        let controller = web.configuration.userContentController
        controller.removeAllUserScripts()
        guard enabled else { return }
        guard let url = Bundle.main.url(forResource: "player", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8) else {
            message = "ვიდეოს პანელი ვერ ჩაიტვირთა"
            return
        }
        controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
    }
    func toggle() {
        guard let rules else { message = "ფილტრი მიუწვდომელია"; return }
        let controller = web.configuration.userContentController
        if filtering { controller.remove(rules) } else { controller.add(rules) }
        filtering.toggle()
        configurePlayer(filtering)
        UserDefaults.standard.set(filtering, forKey: "filterEnabled")
        web.reload()
    }
    func start() { web.load(URLRequest(url: home)) }
    func search(_ input: String) {
        let query = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { start(); return }
        if let url = URL(string: query), url.scheme == "https",
           let host = url.host?.lowercased(), Clip.youtubeHosts.contains(host) {
            web.load(URLRequest(url: url))
            return
        }
        var parts = URLComponents(string: "https://m.youtube.com/results")!
        parts.queryItems = [URLQueryItem(name: "search_query", value: query)]
        if let url = parts.url { web.load(URLRequest(url: url)) }
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        canBack = webView.canGoBack
    }
    func report(_ error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { message = error.localizedDescription }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { report(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { report(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { webView.reload() }
}

struct WebPanel: UIViewRepresentable {
    let web: WKWebView
    func makeUIView(context: Context) -> WKWebView { web }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
struct Routes: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.prioritizesVideoDevices = true
        picker.tintColor = .white
        picker.activeTintColor = .systemMint
        return picker
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}
struct PlayerScreen: View {
    @StateObject private var browser = Browser()
    @State private var query = ""
    @State private var showShelf = false
    @State private var direct: Clip?
    @State private var help = false
    @FocusState private var typing: Bool
    func submit() { typing = false; browser.search(query) }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("ZG PLAY").font(.headline.bold()).foregroundStyle(.mint)
                Spacer()
                Button { showShelf = true } label: {
                    Image(systemName: "bookmark.fill").frame(width: 38,height: 44)
                }.accessibilityLabel("ჩემი ვიდეოები")
                Button { help = true } label: { Image(systemName: "info.circle").frame(width: 40,height: 44) }
                Button { browser.toggle() } label: {
                    Image(systemName: browser.filtering ? "checkmark.shield.fill" : "shield.slash")
                        .foregroundStyle(browser.filtering ? Color.mint : Color.gray).frame(width: 40,height: 44)
                }.accessibilityLabel("საცდელი ფილტრი")
                Routes().frame(width: 44,height: 44)
            }.padding(.horizontal)
            HStack {
                Button { browser.web.goBack() } label: { Image(systemName: "chevron.left").frame(width: 32,height: 44) }
                Button { query = ""; typing = false; browser.start() } label: { Image(systemName: "house").frame(height: 44) }
                TextField("ძიება ან YouTube ბმული", text: $query)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().focused($typing)
                    .submitLabel(.search).onSubmit { submit() }.textFieldStyle(.roundedBorder)
                Button { submit() } label: { Image(systemName: "magnifyingglass").frame(width: 34,height: 44) }
            }.padding(.horizontal, 10)
            if !browser.message.isEmpty {
                Button(browser.message + "  ✕") { browser.message = "" }.font(.caption).padding(8)
            }
            WebPanel(web: browser.web)
            Text("ვიდეოს უყურე მხოლოდ გაჩერებულ მანქანაში").font(.caption2).foregroundStyle(.secondary).padding(6)
        }.tint(.mint).background(Color(white: 0.065))
        .onReceive(NotificationCenter.default.publisher(for: .parkedPlayerStarted)) { _ in
            browser.web.pauseAllMediaPlayback(completionHandler: nil)
            direct = nil
        }
        .sheet(isPresented: $showShelf) {
            ShelfView(open: { clip in
                if clip.isWeb { browser.search(clip.id) }
                else {
                    browser.web.pauseAllMediaPlayback(completionHandler: nil)
                    direct = clip
                }
            }, address: browser.web.url?.absoluteString ?? "", title: browser.web.title ?? "")
        }
        .fullScreenCover(item: $direct) { clip in
            DirectPlayer(clip: clip).overlay(alignment: .topTrailing) {
                Button("დახურვა") { direct = nil }.buttonStyle(.borderedProminent).padding()
            }
        }
        .alert("ZG Play", isPresented: $help) {
            Button("გასაგებია", role: .cancel) {}
        } message: {
            Text("მწვანე ფარი ბლოკავს რამდენიმე სარეკლამო დომენს და რთავს Skip პანელს. Skip გამოტოვებს რეკლამას მხოლოდ მაშინ, როცა ღილაკი ხელმისაწვდომია. ყველა რეკლამას ვერ აჩერებს. თუ ვიდეო არ იწყება, გამორთე ფარი. AirPlay-სთვის საჭიროა ვიდეოს თავსებადი მიმღები. მანქანის ვებფანჯარა ექსპერიმენტულია. CarPlay-ის ვიდეომენიუს სჭირდება Apple-ის ნებართვა და მანქანის მხარდაჭერა.")
        }
    }
}
