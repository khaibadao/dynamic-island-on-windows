import Foundation
import Combine
import IslandCore

/// A linked sheet: its link, how it's read, when it was last read (Windows: ScheduleSource).
struct ScheduleSource: Codable, Equatable {
    var key = ""
    var url = ""
    var name = ""
    /// "auto", "classes" or "exams".
    var mode = "auto"
    var syncedAt: Date?
    var classes = 0
    var exams = 0
}

/// A kind of session the user named, with its colour (#RRGGBB).
struct SessionKind: Codable, Equatable {
    var key = ""
    var name = ""
    var color = "#FF6482"
}

/// The settings file kept between runs, at ~/Library/Application Support/DynamicIsland/settings.json.
/// Same fields as the Windows app's AppSettings (those that mean something on a Mac).
struct AppSettings: Codable {
    var musicEnabled = true
    var lastNotchTab = "music"
    var lyricsOpen = false

    // Focus (tree planting)
    var focusStart: Date?
    var focusMinutes = 0
    var focusKind: String?
    var lastFocusMinutes = 25
    var lastTreeKind: String?
    var deepFocus = true
    var deepFocusList: [String] = FocusService.defaultDistractions
    var focusMode = "free"
    var pomoPlan = "short"
    var pomoCustomStudy = 30
    var pomoCustomBreak = 5
    var pomoActive = false
    var pomoRound = 1
    var pomoStudy = 25
    var pomoBreak = 5
    var pomoBreakUntil: Date?
    var pomoLongBreak = false
    var pomoBreakMinutes = 0
    var pomoKind: String?
    var focusWidgetX: Double?
    var focusWidgetY: Double?
    var weeklySummaryDay: Date?

    // Hạn chót
    var deadlines: [Deadline] = []
    var notes: [QuickNote] = []
    var examNoticeDay: Date?
    var deadlinesBypassDnd = true

    // Lịch học
    var schedule: [ClassSlot] = []
    var scheduleSources: [ScheduleSource] = []
    var scheduleReminders = true
    var tomorrowNoticeDay: Date?
    var todayNoticeDay: Date?
    var scheduleKinds: [String: String] = [:]
    var customKinds: [SessionKind] = []

    // Look & behaviour
    var ambient = "full"
    var mayWalks = true
    var showCat = true
    var hideInFullscreen = true
    var doNotDisturb = false
    var readWindowTitles = true
    var listenToAudio = true
    var netEaseLyrics = true
    var respectReduceMotion = false
    var betaChannel = false
    var lightDuringCalls = true
    var autoStartConfigured = false
    var hideFromScreenShare = false

    // Thông báo: other apps' banners shown on the island instead (Accessibility)
    var mirrorBanners = true
    var mutedApps: [String] = []

    init() {}

    // Every field is optional in the file, so a file from an older version still opens.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppSettings()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? nil ?? def }
        musicEnabled = v(.musicEnabled, d.musicEnabled); lastNotchTab = v(.lastNotchTab, d.lastNotchTab); lyricsOpen = v(.lyricsOpen, d.lyricsOpen)
        focusStart = v(.focusStart, d.focusStart); focusMinutes = v(.focusMinutes, d.focusMinutes); focusKind = v(.focusKind, d.focusKind)
        lastFocusMinutes = v(.lastFocusMinutes, d.lastFocusMinutes); lastTreeKind = v(.lastTreeKind, d.lastTreeKind)
        deepFocus = v(.deepFocus, d.deepFocus); deepFocusList = v(.deepFocusList, d.deepFocusList)
        focusMode = v(.focusMode, d.focusMode); pomoPlan = v(.pomoPlan, d.pomoPlan)
        pomoCustomStudy = v(.pomoCustomStudy, d.pomoCustomStudy); pomoCustomBreak = v(.pomoCustomBreak, d.pomoCustomBreak)
        pomoActive = v(.pomoActive, d.pomoActive); pomoRound = v(.pomoRound, d.pomoRound)
        pomoStudy = v(.pomoStudy, d.pomoStudy); pomoBreak = v(.pomoBreak, d.pomoBreak)
        pomoBreakUntil = v(.pomoBreakUntil, d.pomoBreakUntil); pomoLongBreak = v(.pomoLongBreak, d.pomoLongBreak)
        pomoBreakMinutes = v(.pomoBreakMinutes, d.pomoBreakMinutes); pomoKind = v(.pomoKind, d.pomoKind)
        focusWidgetX = v(.focusWidgetX, d.focusWidgetX); focusWidgetY = v(.focusWidgetY, d.focusWidgetY)
        weeklySummaryDay = v(.weeklySummaryDay, d.weeklySummaryDay)
        deadlines = v(.deadlines, d.deadlines); notes = v(.notes, d.notes); examNoticeDay = v(.examNoticeDay, d.examNoticeDay)
        deadlinesBypassDnd = v(.deadlinesBypassDnd, d.deadlinesBypassDnd)
        schedule = v(.schedule, d.schedule); scheduleSources = v(.scheduleSources, d.scheduleSources)
        scheduleReminders = v(.scheduleReminders, d.scheduleReminders); tomorrowNoticeDay = v(.tomorrowNoticeDay, d.tomorrowNoticeDay); todayNoticeDay = v(.todayNoticeDay, d.todayNoticeDay)
        scheduleKinds = v(.scheduleKinds, d.scheduleKinds); customKinds = v(.customKinds, d.customKinds)
        ambient = v(.ambient, d.ambient); mayWalks = v(.mayWalks, d.mayWalks); showCat = v(.showCat, d.showCat)
        hideInFullscreen = v(.hideInFullscreen, d.hideInFullscreen); doNotDisturb = v(.doNotDisturb, d.doNotDisturb)
        readWindowTitles = v(.readWindowTitles, d.readWindowTitles); listenToAudio = v(.listenToAudio, d.listenToAudio)
        netEaseLyrics = v(.netEaseLyrics, d.netEaseLyrics); respectReduceMotion = v(.respectReduceMotion, d.respectReduceMotion)
        betaChannel = v(.betaChannel, d.betaChannel); lightDuringCalls = v(.lightDuringCalls, d.lightDuringCalls)
        autoStartConfigured = v(.autoStartConfigured, d.autoStartConfigured); hideFromScreenShare = v(.hideFromScreenShare, d.hideFromScreenShare)
        mirrorBanners = v(.mirrorBanners, d.mirrorBanners); mutedApps = v(.mutedApps, d.mutedApps)
    }
}

/// The one settings object. Change it with `Store.shared.change { $0.x = … }`: saved at once
/// (written fully, then swapped in, so the file is never half-written), and the panel updates.
final class Store: ObservableObject {
    static let shared = Store()
    @Published private(set) var s: AppSettings
    /// Pictures mode: nothing is read from or written to disk.
    static var inMemory = false

    static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("DynamicIsland", isDirectory: true)
    }()
    private static var file: URL { folder.appendingPathComponent("settings.json") }

    private init() {
        if !Store.inMemory, let data = try? Data(contentsOf: Store.file),
           let loaded = try? Store.decoder.decode(AppSettings.self, from: data) {
            s = loaded
        } else {
            s = AppSettings()
        }
    }

    static let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; e.dateEncodingStrategy = .iso8601; return e }()
    static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    func change(_ edit: (inout AppSettings) -> Void) {
        var copy = s
        edit(&copy)
        s = copy
        save()
    }

    func save() {
        if Store.inMemory { return }
        do {
            try FileManager.default.createDirectory(at: Store.folder, withIntermediateDirectories: true)
            let data = try Store.encoder.encode(s)
            let temp = Store.file.appendingPathExtension("tmp")
            try data.write(to: temp, options: .atomic)
            _ = try FileManager.default.replaceItemAt(Store.file, withItemAt: temp)
        } catch {
            try? Store.encoder.encode(s).write(to: Store.file, options: .atomic)
        }
    }
}
