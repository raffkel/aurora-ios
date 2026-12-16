import PhotosUI
import SwiftUI

/// Кружок профиля: своя картинка или первая буква имени на выбранном цвете.
struct AvatarView: View {
    @ObservedObject var account: Account
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            if let image = account.isSignedIn ? account.profile.image : nil {
                Image(uiImage: image).resizable().scaledToFill()
            } else if account.isSignedIn {
                Color(UIColor(hex: LocalProfile.colors[account.profile.color % LocalProfile.colors.count]))
                Text(String(account.displayName.prefix(1)).uppercased())
                    .font(Theme.badge(size * 0.42)).foregroundColor(.white)
            } else {
                Theme.fillStrong
                Image(systemName: "person.fill").font(.system(size: size * 0.42, weight: .semibold)).foregroundColor(Theme.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(Color.white.opacity(0.1), lineWidth: 1))
        .accessibilityHidden(true)
    }
}

/// Раздел «Аккаунт» в настройках: вход или профиль с синхронизацией.
struct AccountView: View {
    @ObservedObject var account: Account

    var body: some View {
        Group {
            if account.isSignedIn {
                ProfileForm(account: account)
            } else {
                ScrollView {
                    SignInForm(account: account).padding(20)
                }
                .background(Theme.background)
            }
        }
        .navigationTitle("Аккаунт")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Профиль: аватарка, имя, «о себе», цвет и синхронизация.
private struct ProfileForm: View {
    @ObservedObject var account: Account
    @State private var picked: PhotosPickerItem?
    @State private var photoProblem = false
    @State private var asksToLeave = false

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    PhotosPicker(selection: $picked, matching: .images) {
                        AvatarView(account: account, size: 96)
                            .overlay(alignment: .bottomTrailing) {
                                Image(systemName: "camera.fill").font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                                    .frame(width: 30, height: 30).background(Theme.button, in: Circle())
                                    .overlay(Circle().strokeBorder(Theme.panel, lineWidth: 3))
                            }
                    }
                    .accessibilityLabel("Выбрать аватарку")
                    Text(account.displayName).font(Theme.font(.title3, .bold)).foregroundColor(Theme.text).lineLimit(1)
                    if !account.profile.name.isEmpty {
                        Text(account.email).font(Theme.font(.footnote)).foregroundColor(Theme.secondary).lineLimit(1)
                    }
                    if photoProblem {
                        Text("Эту картинку открыть не получилось. Возьмите другую").font(Theme.font(.footnote)).foregroundColor(Theme.danger)
                    }
                    if !account.profile.photo.isEmpty {
                        Button("Убрать фото", role: .destructive) { account.editProfile { $0.photo = "" } }.font(Theme.font(.footnote, .semibold))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }
            Section {
                TextField("Имя", text: binding(\.name))
                    .textContentType(.name)
                TextField("О себе", text: binding(\.bio), axis: .vertical).lineLimit(2...5)
                colors
            } header: { Text("Профиль").font(Theme.font(.footnote, .semibold)) } footer: {
                Text("Профиль общий с Aurora на компьютере и плеером Lyra.").font(Theme.font(.footnote))
            }
            Section {
                HStack {
                    SettingLabel("Синхронизация", "arrow.triangle.2.circlepath", tint: 2)
                    Spacer()
                    if account.state == .syncing { ProgressView() }
                }
                Button("Синхронизировать сейчас") { Task { await account.sync() } }
                    .disabled(account.state == .syncing)
            } header: { Text("Данные").font(Theme.font(.footnote, .semibold)) } footer: {
                Text(syncNote).font(Theme.font(.footnote))
                    .foregroundColor(isFailed ? Theme.danger : Theme.secondary)
            }
            Section {
                Button("Выйти из аккаунта", role: .destructive) { asksToLeave = true }
            } footer: {
                Text("После выхода закладки, история и входы на сайтах пропадут с iPhone. Когда войдёте снова, всё вернётся.").font(Theme.font(.footnote))
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .onChange(of: picked) { item in load(item) }
        .confirmationDialog("Выйти из аккаунта?", isPresented: $asksToLeave, titleVisibility: .visible) {
            Button("Выйти", role: .destructive) { account.signOut() }
            Button("Отмена", role: .cancel) {}
        }
    }

    private var isFailed: Bool {
        if case .failed = account.state { return true }
        return false
    }

    private var syncNote: String {
        if isFailed { return account.state.text }
        let base = "Закладки, история и профиль синхронизируются сами каждые две минуты. Шифруются вашим паролем: сервер их не видит."
        guard account.lastSync > 0 else { return base }
        let date = Date(timeIntervalSince1970: TimeInterval(account.lastSync))
        return base + " Последний раз — " + date.formatted(date: .omitted, time: .shortened) + "."
    }

    private var colors: some View {
        HStack(spacing: 10) {
            ForEach(LocalProfile.colors.indices, id: \.self) { index in
                let chosen = account.profile.color == index
                Button { account.editProfile { $0.color = index } } label: {
                    Circle().fill(Color(UIColor(hex: LocalProfile.colors[index])))
                        .frame(width: 28, height: 28)
                        .overlay(Circle().strokeBorder(Theme.text, lineWidth: chosen ? 2 : 0).padding(-4))
                        .frame(width: 36, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Цвет \(index + 1)")
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }

    private func binding(_ field: WritableKeyPath<LocalProfile, String>) -> Binding<String> {
        Binding(get: { account.profile[keyPath: field] }, set: { value in account.editProfile { $0[keyPath: field] = value } })
    }

    private func load(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            let data = try? await item.loadTransferable(type: Data.self)
            guard let data, let image = UIImage(data: data), let photo = Self.square(image) else {
                photoProblem = true
                return
            }
            photoProblem = false
            account.editProfile { $0.photo = photo }
            picked = nil
        }
    }

    private static let side: CGFloat = 160

    /// Середина картинки квадратом 160×160 в JPEG: 5–20 КБ, как на компьютере.
    static func square(_ image: UIImage) -> String? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            let scale = side / min(image.size.width, image.size.height)
            let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
            image.draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
        for quality in [0.86, 0.7, 0.5] {
            if let data = small.jpegData(compressionQuality: quality) {
                let photo = "data:image/jpeg;base64," + data.base64EncodedString()
                if LocalProfile.validPhoto(photo) { return photo }
            }
        }
        return nil
    }
}

/// Вход и регистрация: тот же аккаунт, что у плеера Lyra.
struct SignInForm: View {
    @ObservedObject var account: Account
    var onLater: (() -> Void)?

    private enum Field { case email, password, repeated }

    @State private var creates = false
    @State private var email = ""
    @State private var password = ""
    @State private var repeated = ""
    @State private var working = false
    @State private var note: Note?
    @FocusState private var focus: Field?
    @Environment(\.accessibilityReduceMotion) private var calm
    @Namespace private var modes

    private struct Note: Equatable {
        var text: String
        var failed: Bool
    }

    var body: some View {
        VStack(spacing: 0) {
            Wave(size: 46).padding(.bottom, 16).shadow(color: Theme.colors[1].opacity(0.5), radius: 14)
            (Text("Добро пожаловать в ") + Text("Aurora").foregroundColor(Theme.accent))
                .font(Theme.font(.title3, .bold)).foregroundColor(Theme.text).multilineTextAlignment(.center)
            Text("Один аккаунт с плеером Lyra: закладки, история и профиль на всех ваших устройствах")
                .font(Theme.font(.footnote)).foregroundColor(Theme.secondary).multilineTextAlignment(.center)
                .padding(.top, 8).frame(maxWidth: 300)
            VStack(spacing: 10) {
                switcher.padding(.bottom, 6)
                field("Почта", text: $email, secure: false, field: .email)
                field("Пароль", text: $password, secure: true, field: .password)
                if creates {
                    field("Пароль ещё раз", text: $repeated, secure: true, field: .repeated)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    Text("Пароль нельзя восстановить: данные шифруются им. Запишите его.")
                        .font(Theme.font(.caption)).foregroundColor(Theme.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                }
                if let note {
                    Text(note.text).font(Theme.font(.footnote)).foregroundColor(note.failed ? Theme.danger : Theme.mint)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .transition(.opacity)
                }
                go.padding(.top, 6)
            }
            .padding(.top, 24)
            if let onLater {
                Button("Позже", action: onLater).font(Theme.font(.subheadline, .semibold)).foregroundColor(Theme.secondary)
                    .frame(minHeight: 44).padding(.top, 8)
            }
        }
        .animation(calm ? nil : .spring(response: 0.35, dampingFraction: 1), value: creates)
        .animation(calm ? nil : .easeOut(duration: 0.2), value: note)
    }

    private var switcher: some View {
        HStack(spacing: 0) {
            ForEach([false, true], id: \.self) { value in
                Button { creates = value; note = nil } label: {
                    Text(value ? "Регистрация" : "Вход").font(Theme.font(.footnote, .semibold))
                        .foregroundColor(creates == value ? Theme.text : Theme.secondary)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background {
                            if creates == value {
                                Capsule().fill(Theme.panel).shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "mode", in: modes)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(creates == value ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Theme.fill, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.line))
    }

    @ViewBuilder
    private func field(_ title: String, text: Binding<String>, secure: Bool, field: Field) -> some View {
        Group {
            if secure {
                SecureField(title, text: text).textContentType(creates ? .newPassword : .password)
            } else {
                TextField(title, text: text).textContentType(.username).keyboardType(.emailAddress)
            }
        }
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .font(.system(size: 16))
        .focused($focus, equals: field)
        .submitLabel(field == .email || (creates && field == .password) ? .next : .go)
        .onSubmit { advance(from: field) }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(Theme.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(focus == field ? Theme.accent : Theme.line))
    }

    private var go: some View {
        Button(action: submit) {
            HStack(spacing: 10) {
                if working { ProgressView().tint(.white) }
                Text(working ? (creates ? "Создаю аккаунт…" : "Вхожу…") : (creates ? "Создать аккаунт" : "Войти"))
            }
            .font(Theme.font(.body, .semibold)).foregroundColor(.white)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(Theme.button, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressStyle())
        .disabled(working)
    }

    private func advance(from field: Field) {
        switch field {
        case .email: focus = .password
        case .password where creates: focus = .repeated
        default: submit()
        }
    }

    private func submit() {
        guard !working else { return }
        if creates, password != repeated {
            note = Note(text: "Пароли не совпадают", failed: true)
            focus = .repeated
            return
        }
        if let problem = Account.check(Vault.normalize(email), password, create: creates) {
            note = Note(text: problem, failed: true)
            return
        }
        focus = nil
        working = true
        note = nil
        Task {
            let result = await account.signIn(email: email, password: password, create: creates)
            working = false
            if let result {
                note = Note(text: result.text, failed: !result.confirm)
                if result.confirm { creates = false; repeated = "" }
            } else {
                password = ""
                repeated = ""
            }
        }
    }
}

/// Окно входа при первом запуске: карточка поверх затемнения, как в плеере Lyra.
struct WelcomeView: View {
    @ObservedObject var account: Account
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.55 : 0).ignoresSafeArea()
            ScrollView {
                SignInForm(account: account) { close() }
                    .padding(.horizontal, 26).padding(.top, 32).padding(.bottom, 14)
                    .background(Theme.panel, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Theme.line))
                    .shadow(color: Theme.colors[1].opacity(0.25), radius: 30, y: 10)
                    .padding(16)
                    .frame(maxWidth: 440)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown || calm ? 0 : 28)
                    .scaleEffect(shown || calm ? 1 : 0.98)
            }
        }
        .onAppear { withAnimation(calm ? .easeOut(duration: 0.2) : .spring(response: 0.45, dampingFraction: 1)) { shown = true } }
        .onChange(of: account.isSignedIn) { signed in if signed { close() } }
    }

    private func close() {
        withAnimation(.easeOut(duration: 0.2)) { shown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { account.later() }
    }
}
