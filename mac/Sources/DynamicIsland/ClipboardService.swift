import AppKit

struct ClipItem: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String?
    var image: Data?          // PNG, kept only while the app runs
    var date = Date()

    enum CodingKeys: String, CodingKey { case id, text, date }   // pictures aren't saved to disk
}

/// The last 40 things you copied (text and pictures). Click one to copy it again.
/// Text is kept between runs in the app's own settings; pictures only while it runs.
final class ClipboardService: ObservableObject {
    @Published private(set) var items: [ClipItem] = []
    private var lastChange = NSPasteboard.general.changeCount
    private var timer: Timer?
    private let key = "clipboardItems"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([ClipItem].self, from: data) { items = saved }
    }

    func start() {
        timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in self?.check() }
    }

    private func check() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChange else { return }
        lastChange = pb.changeCount
        // Password managers mark what they copy; leave those alone
        if pb.types?.contains(NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) == true { return }

        if let text = pb.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            add(ClipItem(text: text))
        } else if let image = NSImage(pasteboard: pb), let png = Self.png(image) {
            add(ClipItem(image: png))
        }
    }

    private func add(_ item: ClipItem) {
        items.removeAll { ($0.text != nil && $0.text == item.text) || ($0.image != nil && $0.image == item.image) }
        items.insert(item, at: 0)
        if items.count > 40 { items.removeLast(items.count - 40) }
        save()
    }

    func copy(_ item: ClipItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        if let t = item.text { pb.setString(t, forType: .string) }
        else if let d = item.image, let img = NSImage(data: d) { pb.writeObjects([img]) }
        lastChange = pb.changeCount
        // Move it to the top
        items.removeAll { $0.id == item.id }
        items.insert(ClipItem(text: item.text, image: item.image), at: 0)
        save()
    }

    /// For pictures of the panel.
    func preview(_ list: [ClipItem]) { items = list }

    func remove(_ item: ClipItem) { items.removeAll { $0.id == item.id }; save() }

    func clear() { items.removeAll(); save() }

    private func save() {
        let texts = items.filter { $0.text != nil }
        if let data = try? JSONEncoder().encode(texts) { UserDefaults.standard.set(data, forKey: key) }
    }

    private static func png(_ image: NSImage) -> Data? {
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else { return nil }
        return rep.representation(using: .png, properties: [:])
    }
}
