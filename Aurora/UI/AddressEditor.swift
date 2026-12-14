import SwiftUI

/// Адресная строка во весь экран: вкладки, закладки, история и подсказки поиска.
struct AddressEditor: View {
    @ObservedObject var browser: Browser
    let close: () -> Void

    @State private var text = ""
    @State private var chooseAll = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            field
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { AddressSuggestions(browser: browser, text: text, open: open) }.padding(.vertical, 8).arrive()
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .background(Theme.background.ignoresSafeArea())
        .onAppear {
            text = browser.active?.editText ?? ""
            chooseAll = !text.isEmpty
            focused = true
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundColor(Theme.accent)
                TextField("Поиск или адрес сайта", text: $text)
                    .focused($focused)
                    .keyboardType(.webSearch)
                    .submitLabel(.go)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundColor(Theme.text)
                    .onSubmit { go(text) }
                    .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                        // Открытый адрес сразу выделен: новый набирается поверх.
                        guard chooseAll, let field = note.object as? UITextField else { return }
                        chooseAll = false
                        DispatchQueue.main.async { field.selectAll(nil) }
                    }
                if !text.isEmpty {
                    Button { text = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(Theme.tertiary).frame(width: 32, height: 44)
                    }
                    .accessibilityLabel("Стереть")
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .frame(minHeight: 48)
            .background(Theme.fillStrong, in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.accent.opacity(0.6)))
            Button("Отмена", action: close).foregroundColor(Theme.accent).frame(minHeight: 44)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func go(_ input: String) {
        browser.navigate(input)
        close()
    }

    private func open(_ url: URL) {
        browser.open(url)
        close()
    }
}
