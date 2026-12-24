import Foundation
for valid in ["https://youtu.be/example", "https://m.youtube.com/watch?v=a", "https://example.org/video.MP4?token=abc","https://example.org/a.m3u8"] {
    let clip = Clip.make(valid,title:" ვიდეო ")!
    precondition(clip.name == "ვიდეო")
    precondition(clip.isWeb == valid.contains("youtu"))
    let encoded = try JSONEncoder().encode(clip)
    let decoded = try JSONDecoder().decode(Clip.self,from: encoded)
    precondition(decoded == clip)
}
for bad in ["javascript:alert(1)", "https://youtube.com.example.com/watch", "https://user:pass@example.com/video.mp4", "http://example.org/file.mp4", "file:///a.mov", ""] {
    precondition(Clip.make(bad,title:"") == nil)
}
print("Clip validation passed")
