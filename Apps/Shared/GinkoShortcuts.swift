import AppIntents
import Foundation

enum GinkoShortcutSection: String, AppEnum {
    case home
    case search
    case downloads
    case recent

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "GinkoMusic 页面")
    static let caseDisplayRepresentations: [GinkoShortcutSection: DisplayRepresentation] = [
        .home: "首页",
        .search: "搜索",
        .downloads: "已下载",
        .recent: "最近播放"
    ]
}

struct OpenGinkoSectionIntent: AppIntent {
    static let title: LocalizedStringResource = "打开 GinkoMusic 页面"
    static let openAppWhenRun = true

    @Parameter(title: "页面")
    var section: GinkoShortcutSection

    func perform() async throws -> some IntentResult {
        await MainActor.run {
            NotificationCenter.default.post(
                name: .openGinkoSection,
                object: section.rawValue
            )
        }
        return .result()
    }
}

struct GinkoMusicShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenGinkoSectionIntent(),
            phrases: ["在 \(.applicationName) 中打开 \(\.$section)"],
            shortTitle: "打开音乐页面",
            systemImageName: "music.note"
        )
    }
}

extension Notification.Name {
    static let openGinkoSection = Notification.Name("GinkoMusic.openSection")
}
