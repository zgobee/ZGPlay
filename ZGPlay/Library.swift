import Foundation

struct Clip: Codable, Identifiable, Equatable {
    let url: URL
    let name: String
    var id: String { url.absoluteString }
    var isWeb: Bool { Self.youtubeHosts.contains(url.host?.lowercased() ?? "") }
    static let youtubeHosts = ["youtube.com","www.youtube.com","m.youtube.com","youtu.be","music.youtube.com"]
    static func make(_ text: String, title: String) -> Clip? {
        guard let u = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              u.scheme?.lowercased() == "https", let host = u.host?.lowercased(), !host.isEmpty,
              u.user == nil, u.password == nil else { return nil }
        if !youtubeHosts.contains(host) && !["m3u8","mp4","m4v","mov"].contains(u.pathExtension.lowercased()) { return nil }
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return Clip(url: u, name: String((t.isEmpty ? (u.lastPathComponent.isEmpty ? host : u.lastPathComponent) : t).prefix(96)))
    }
}
