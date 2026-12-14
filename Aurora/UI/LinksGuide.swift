import SwiftUI

/// Как включить расширение для Safari: из программы это сделать нельзя.
struct LinksGuide: View {
    private static let steps = [
        "Откройте «Настройки» iPhone → «Приложения» → Safari → «Расширения».",
        "Выберите «Открывать в Aurora» и включите «Разрешить расширение».",
        "Ниже, в «Разрешениях», для всех сайтов выберите «Разрешить».",
        "Нажмите на любую ссылку в другой программе. Safari спросит, открыть ли её в Aurora.",
    ]

    var body: some View {
        Form {
            Section {
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        Text(String(index + 1)).font(Theme.font(.headline, .bold).monospacedDigit()).foregroundColor(Theme.accent)
                        Text(step)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            } footer: {
                Text("В iOS 17 и старше раздел Safari лежит сразу в «Настройках». Выключить передачу ссылок можно там же или в самом Safari: меню страницы → «Открывать в Aurora».")
                    .font(Theme.font(.footnote))
            }
            Section(header: Text("Telegram").font(Theme.font(.footnote, .semibold))) {
                Text("Telegram открывает ссылки внутри себя. Чтобы они попадали в Aurora, выберите Safari в его настройках: «Данные и память» → «Открывать ссылки в».")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Открывать в Aurora")
        .navigationBarTitleDisplayMode(.inline)
    }
}
