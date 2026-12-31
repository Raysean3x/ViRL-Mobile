import UIKit

extension Model {
    func setVirlTheme(theme: SettingsVirlTheme) {
        database.virl.theme = theme
        applyVirlTheme()
    }

    func applyVirlTheme() {
        let theme = database.virl.theme
        guard theme != virlTheme else {
            return
        }
        VirlTheme.colors = theme.colors()
        virlTheme = theme
    }

    func setVirlAppIcon(icon: VirlAppIcon, onChanged: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            do {
                try await UIApplication.shared.setAlternateIconName(icon.alternateName())
            } catch {
                makeErrorToast(title: String(localized: "Couldn't change the app icon"),
                               subTitle: error.localizedDescription)
            }
            onChanged()
        }
    }
}
