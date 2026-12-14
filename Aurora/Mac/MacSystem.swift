#if targetEnvironment(macCatalyst)
import SwiftUI
import UIKit

/// То, что на Mac умеет только AppKit. Напрямую он отсюда недоступен, поэтому вызывается по имени.
@MainActor
enum MacSystem {
    private static let smallest = CGSize(width: 760, height: 520)
    private static let settingsPage = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension")

    /// Вкладки занимают строку заголовка, поэтому своего заголовка у окна нет.
    static func prepareWindow() {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            scene.titlebar?.titleVisibility = .hidden
            scene.titlebar?.toolbar = nil
            scene.sizeRestrictions?.minimumSize = smallest
        }
    }

    private static var workspace: NSObject? {
        guard let type = NSClassFromString("NSWorkspace") as? NSObject.Type else { return nil }
        return type.perform(NSSelectorFromString("sharedWorkspace"))?.takeUnretainedValue() as? NSObject
    }

    static var isDefaultBrowser: Bool {
        let find = NSSelectorFromString("URLForApplicationToOpenURL:")
        guard let workspace, workspace.responds(to: find), let page = NSURL(string: "https://example.com/") else { return false }
        let app = workspace.perform(find, with: page)?.takeUnretainedValue() as? URL
        return app?.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL
    }

    /// macOS сама спросит подтверждение. Если попросить её не вышло, открываем нужный раздел настроек.
    static func becomeDefaultBrowser(_ done: @escaping @MainActor (Bool) -> Void) {
        ask(scheme: "http") { _ in
            ask(scheme: "https") { _ in
                let isSet = isDefaultBrowser
                if !isSet, let settingsPage { UIApplication.shared.open(settingsPage) }
                done(isSet)
            }
        }
    }

    private static func ask(scheme: String, _ done: @escaping @MainActor (Error?) -> Void) {
        typealias Done = @convention(block) (NSError?) -> Void
        typealias Call = @convention(c) (NSObject, Selector, NSURL, NSString, Done) -> Void
        let name = NSSelectorFromString("setDefaultApplicationAtURL:toOpenURLsWithScheme:completionHandler:")
        guard let workspace, workspace.responds(to: name), let code = workspace.method(for: name) else {
            return done(CocoaError(.featureUnsupported))
        }
        let finished: Done = { error in
            if let error { log.error("браузер по умолчанию: \(error.localizedDescription, privacy: .public)") }
            Task { @MainActor in done(error) }
        }
        unsafeBitCast(code, to: Call.self)(workspace, name, Bundle.main.bundleURL as NSURL, scheme as NSString, finished)
    }
}

/// Раздел настроек: сделать Aurora браузером по умолчанию.
struct DefaultBrowserSection: View {
    @State private var isDefault = MacSystem.isDefaultBrowser

    var body: some View {
        Section {
            HStack {
                SettingLabel(isDefault ? "Aurora — браузер по умолчанию" : "Браузер по умолчанию", "globe", tint: 0)
                Spacer()
                if isDefault {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.mint).accessibilityHidden(true)
                } else {
                    Button("Сделать Aurora") { MacSystem.becomeDefaultBrowser { isDefault = $0 } }
                }
            }
        } header: {
            Text("Ссылки из других программ").font(Theme.font(.footnote, .semibold))
        } footer: {
            Text("Ссылки из почты и мессенджеров будут открываться в Aurora. macOS попросит подтвердить.").font(Theme.font(.footnote))
        }
    }
}
#endif
