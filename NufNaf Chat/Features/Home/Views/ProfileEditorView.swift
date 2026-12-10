//
//  ProfileEditorView.swift
//  myclearprojectIOS
//
//  Created by GitHub Copilot on 24.03.2026.
//

import Combine
import ImageIO
import PhotosUI
import SwiftUI
import UIKit

struct ProfileEditorView: View {
    @EnvironmentObject private var session: AppSession
    @ObservedObject private var photoCache = ProfilePhotoCache.shared
    @FocusState private var isInputFocused: Bool
    @State private var firstName: String
    @State private var secondName: String
    @State private var profilePhoto: String
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var selectedPhotoData: Data?
    @State private var age: String
    @State private var address: String
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var settingsErrorMessage: String?
    @State private var preferences: [String: Bool]
    @State private var screenPreferences: [String: Bool]
    @State private var selectedSection: ProfileSection = .profile
    @State private var activeSection: ProfileSection?
    @State private var pendingSection: ProfileSection?
    @State private var preferenceSaveID = 0
    @State private var screenSaveID = 0

    let user: AuthUser
    let store: HomeStore
    let onClose: () -> Void
    let onUserUpdated: (AuthUser) -> Void

    init(user: AuthUser, store: HomeStore, onClose: @escaping () -> Void, onUserUpdated: @escaping (AuthUser) -> Void) {
        self.user = user
        self.store = store
        self.onClose = onClose
        self.onUserUpdated = onUserUpdated
        _firstName = State(initialValue: user.userFirstName)
        _secondName = State(initialValue: user.userSecondName)
        _profilePhoto = State(initialValue: user.userProfilePhoto ?? "")
        _age = State(initialValue: String(user.userAge))
        _address = State(initialValue: user.userAddress)
        _preferences = State(initialValue: user.userPushPreferences ?? [:])
        _screenPreferences = State(initialValue: user.userScreenPreferences ?? [:])
    }

    fileprivate enum ProfileSection: String, Hashable, CaseIterable, Identifiable {
        case profile = "Профиль"
        case settings = "Настройки"

        var id: String { rawValue }

        var subtitle: String {
            switch self {
            case .profile:
                return "Редактирование фото и основных данных пользователя"
            case .settings:
                return "Уведомления и экраны"
            }
        }
    }

    private struct PushPreference: Identifiable {
        let key: String
        let title: String
        let detail: String
        var id: String { key }
    }

    /// То, что сейчас реально уходит в APNS. Накладная СДЭК — не отдельный пуш:
    /// бот пишет комментарий в заказ, и он идёт как «комментарий».
    private let pushPreferences: [PushPreference] = [
        PushPreference(key: "order", title: "Новый заказ", detail: "Имя создал заказ №…"),
        PushPreference(key: "order_comment", title: "Комментарий в заказе", detail: "Имя в заказе №…: текст. Сюда же накладная СДЭК"),
        PushPreference(key: "chat_message", title: "Сообщение", detail: "Имя: текст сообщения"),
        PushPreference(key: "order_items", title: "Состав заказа", detail: "Имя изменил заказ №…: добавлен или удалён товар"),
        PushPreference(key: "mention", title: "Упоминание", detail: "Имя вас отметил в чате или в заказе"),
        PushPreference(key: "inventory", title: "Инвентаризация", detail: "Имя создал инвентаризацию №…"),
        PushPreference(key: "product_registration", title: "Приёмка", detail: "Имя создал приемку №…"),
        PushPreference(key: "todo_assigned", title: "Задача", detail: "Имя назначил вас ответственным"),
        PushPreference(key: "price_updated", title: "Прайс обновлён", detail: "Прайс прошёл все этапы обновления"),
        PushPreference(key: "system", title: "Служебные", detail: "Сообщения от системы"),
    ]

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                sectionPicker

                Text(selectedSection.subtitle)
                    .font(AppTheme.PageHeader.subtitleFont)
                    .foregroundStyle(AppTheme.mutedText)
            }
            .padding(.top, AppTheme.PageLayout.topPadding)
            .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
            .padding(.bottom, 12)

            GeometryReader { proxy in
                ProfileSectionPager(
                    selection: $selectedSection,
                    activeSection: $activeSection,
                    pendingSection: $pendingSection,
                    pageWidth: proxy.size.width,
                    profilePage: {
                        profilePage
                    },
                    settingsPage: {
                        settingsPage
                    }
                )
            }

            logoutBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: selectedPhotoItem) { _, newItem in
            guard let newItem else { return }
            Task {
                await loadSelectedPhoto(from: newItem)
            }
        }
        .onChange(of: selectedSection) { _, newValue in
            pendingSection = newValue
            if activeSection != newValue {
                withAnimation(.interactiveSpring(response: 0.32, dampingFraction: 0.86)) {
                    activeSection = newValue
                }
            }
            if newValue != .profile {
                isInputFocused = false
            }
        }
        .onAppear {
            activeSection = selectedSection
            pendingSection = selectedSection
        }
    }

    private var profilePage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 18) {
                    ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.10))

                            if let selectedPhotoData,
                               let image = UIImage(data: selectedPhotoData) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                            } else if let cached = photoCache.image(matching: profilePhoto) {
                                Image(uiImage: cached)
                                    .resizable()
                                    .scaledToFill()
                            } else if let url = AppConfig.mediaURL(for: profilePhoto) {
                                AsyncImage(url: url) { image in
                                    image.resizable().scaledToFill()
                                } placeholder: {
                                    Image(systemName: "person.crop.circle.fill")
                                        .font(.system(size: 48))
                                        .foregroundStyle(.white.opacity(0.7))
                                }
                            } else {
                                Text(initials)
                                    .font(.system(size: 34, weight: .bold, design: .rounded))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: 96, height: 96)
                        .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 10) {
                            Text("Фото профиля")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.64))

                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                HStack {
                                    Image(systemName: "photo.on.rectangle.angled")
                                    Text("Выбрать из галереи")
                                }
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(Color.white)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)

                            if selectedPhotoData != nil || !profilePhoto.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                Button("Убрать фото") {
                                    selectedPhotoData = nil
                                    selectedPhotoItem = nil
                                    profilePhoto = ""
                                }
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.78))
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Group {
                        profileField(title: "Фамилия", text: $secondName)
                        profileField(title: "Имя", text: $firstName)
                        profileField(title: "Возраст", text: $age, keyboard: .numberPad)
                        profileField(title: "Адрес", text: $address)
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(AppTheme.dangerText)
                    }

                    Button {
                        Task {
                            await saveProfile()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if isSaving {
                                ProgressView()
                                    .tint(.black)
                            } else {
                                Text("Сохранить")
                                    .font(.system(size: 16, weight: .bold, design: .rounded))
                            }
                            Spacer()
                        }
                        .foregroundStyle(.black)
                        .frame(height: 50)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isSaving)
                }
                .padding(.top, 4)
                .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            .onTapGesture {
                isInputFocused = false
            }
    }

    private var settingsPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Уведомления")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.64))

                VStack(spacing: 0) {
                    ForEach(Array(pushPreferences.enumerated()), id: \.element.id) { index, item in
                        Toggle(isOn: preferenceBinding(item.key)) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.title)
                                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.white)
                                Text(item.detail)
                                    .font(.system(size: 13, weight: .medium, design: .rounded))
                                    .foregroundStyle(AppTheme.mutedText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(.vertical, 10)
                        }
                        .tint(Color(red: 0.09, green: 0.64, blue: 0.35))
                        .padding(.horizontal, 14)

                        if index < pushPreferences.count - 1 {
                            Rectangle()
                                .fill(Color.white.opacity(0.08))
                                .frame(height: 1)
                                .padding(.leading, 14)
                        }
                    }
                }
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                screenSettings

                if let settingsErrorMessage {
                    Text(settingsErrorMessage)
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(AppTheme.dangerText)
                }
            }
            .padding(.top, 4)
            .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private var logoutBar: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)

            Button {
                Task {
                    await session.logout()
                }
            } label: {
                HStack {
                    Spacer()
                    Text("Выйти из аккаунта")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                    Spacer()
                }
                .foregroundStyle(.white)
                .frame(height: 48)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isSaving)
            .padding(.horizontal, AppTheme.PageLayout.horizontalPadding)
            .padding(.top, 12)
            .padding(.bottom, AppTheme.PageLayout.bottomPadding)
        }
    }

    private var sectionPicker: some View {
        GeometryReader { proxy in
            let controlWidth = max(proxy.size.width - 4, 0)
            let knobWidth = controlWidth / 2

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color.white.opacity(0.14), lineWidth: 1)
                    )

                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white)
                    .frame(width: knobWidth)
                    .padding(2)
                    .offset(x: selectedSection == .profile ? 0 : knobWidth)
                    .animation(.interactiveSpring(response: 0.32, dampingFraction: 0.86), value: selectedSection)

                HStack(spacing: 0) {
                    sectionToggleButton(.profile)
                    sectionToggleButton(.settings)
                }
            }
        }
        .frame(height: 32)
    }

    private func sectionToggleButton(_ section: ProfileSection) -> some View {
        let isSelected = selectedSection == section

        return Button {
            selectedSection = section
        } label: {
            Text(section.rawValue)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(isSelected ? Color.black : Color.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var screenSettings: some View {
        let screens = session.configurableDisplayModes()
        if !screens.isEmpty {
            settingsToggleCard(title: "Экраны", count: screens.count) { index in
                let mode = screens[index]
                settingsToggle(
                    title: mode.settingsTitle,
                    isOn: screenBinding(mode),
                    isLocked: session.isOnlyVisibleDisplayMode(mode, preferences: screenPreferences)
                )
            }
        }

        if session.hasSectionAccess("crm") {
            let sections = session.permittedCRMSections()
            if !sections.isEmpty {
                settingsToggleCard(title: "Разделы СРМ", count: sections.count) { index in
                    let section = sections[index]
                    settingsToggle(
                        title: section.rawValue,
                        isOn: crmSectionBinding(section),
                        isLocked: session.isOnlyVisibleCRMSection(section, preferences: screenPreferences)
                    )
                }
            }
        }
    }

    private func settingsToggleCard<Content: View>(
        title: String,
        count: Int,
        @ViewBuilder row: @escaping (Int) -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.64))

            VStack(spacing: 0) {
                ForEach(0..<count, id: \.self) { index in
                    row(index)
                        .padding(.horizontal, 14)

                    if index < count - 1 {
                        Rectangle()
                            .fill(Color.white.opacity(0.08))
                            .frame(height: 1)
                            .padding(.leading, 14)
                    }
                }
            }
            .background(Color.white.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func settingsToggle(title: String, isOn: Binding<Bool>, isLocked: Bool) -> some View {
        Toggle(isOn: isOn) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.vertical, 10)
        }
        .tint(Color(red: 0.09, green: 0.64, blue: 0.35))
        .disabled(isLocked && isOn.wrappedValue)
    }

    private func screenBinding(_ mode: HomeDisplayMode) -> Binding<Bool> {
        Binding(
            get: { session.isDisplayModeVisible(mode, preferences: screenPreferences) },
            set: { enabled in
                guard enabled || !session.isOnlyVisibleDisplayMode(mode, preferences: screenPreferences) else { return }
                setScreenPreference(mode.rawValue, enabled: enabled)
            }
        )
    }

    private func crmSectionBinding(_ section: CRMSection) -> Binding<Bool> {
        Binding(
            get: { session.visibleCRMSections(preferences: screenPreferences).contains(section) },
            set: { enabled in
                guard enabled || !session.isOnlyVisibleCRMSection(section, preferences: screenPreferences) else { return }
                setScreenPreference(section.sectionKey, enabled: enabled)
            }
        )
    }

    private func preferenceBinding(_ key: String) -> Binding<Bool> {
        Binding(
            get: { preferences[key] ?? true },
            set: { enabled in
                setPreference(key, enabled: enabled)
            }
        )
    }

    private func setPreference(_ key: String, enabled: Bool) {
        let previous = preferences
        preferences[key] = enabled
        preferenceSaveID += 1
        let saveID = preferenceSaveID
        let snapshot = preferences

        Task {
            var request = HomeProfileUpdateRequest()
            request.userPushPreferences = snapshot
            do {
                let updated = try await store.saveProfile(accessToken: session.currentAccessToken, request: request)
                guard saveID == preferenceSaveID else { return }
                preferences = updated.userPushPreferences ?? snapshot
                settingsErrorMessage = nil
                onUserUpdated(updated)
            } catch let error as AuthServiceError {
                guard saveID == preferenceSaveID else { return }
                preferences = previous
                settingsErrorMessage = resolveActionError(error)
            } catch {
                guard saveID == preferenceSaveID else { return }
                preferences = previous
                settingsErrorMessage = "Не удалось сохранить уведомления"
            }
        }
    }

    private func setScreenPreference(_ key: String, enabled: Bool) {
        let previous = screenPreferences
        screenPreferences[key] = enabled
        screenSaveID += 1
        let saveID = screenSaveID
        let snapshot = screenPreferences

        Task {
            var request = HomeProfileUpdateRequest()
            request.userScreenPreferences = snapshot
            do {
                let updated = try await store.saveProfile(accessToken: session.currentAccessToken, request: request)
                guard saveID == screenSaveID else { return }
                screenPreferences = updated.userScreenPreferences ?? snapshot
                settingsErrorMessage = nil
                onUserUpdated(updated)
            } catch let error as AuthServiceError {
                guard saveID == screenSaveID else { return }
                screenPreferences = previous
                settingsErrorMessage = resolveActionError(error)
            } catch {
                guard saveID == screenSaveID else { return }
                screenPreferences = previous
                settingsErrorMessage = "Не удалось сохранить экраны"
            }
        }
    }

    private var initials: String {
        let first = secondName.prefix(1)
        let second = firstName.prefix(1)
        return "\(first)\(second)".uppercased()
    }

    private func profileField(title: String, text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.64))

            TextField(title, text: text)
                .focused($isInputFocused)
                .keyboardType(keyboard)
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .padding(14)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func saveProfile() async {
        let trimmedFirstName = firstName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecondName = secondName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmedFirstName.isEmpty else {
            errorMessage = "Имя не должно быть пустым"
            return
        }

        guard !trimmedSecondName.isEmpty else {
            errorMessage = "Фамилия не должна быть пустой"
            return
        }

        guard !trimmedAddress.isEmpty else {
            errorMessage = "Адрес не должен быть пустым"
            return
        }

        guard let ageValue = Int(age) else {
            errorMessage = "Возраст должен быть числом"
            return
        }

        var request = HomeProfileUpdateRequest()

        var latestUser = user
        var didUploadPhoto = false

        if let selectedPhotoData {
            do {
                latestUser = try await store.uploadProfilePhoto(accessToken: session.currentAccessToken, jpegData: selectedPhotoData)
                profilePhoto = latestUser.userProfilePhoto ?? ""
                self.selectedPhotoData = nil
                selectedPhotoItem = nil
                didUploadPhoto = true
            } catch let error as AuthServiceError {
                errorMessage = resolveActionError(error)
                return
            } catch {
                errorMessage = "Не удалось загрузить фото профиля"
                return
            }
        }

        let trimmedProfilePhoto = profilePhoto.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedFirstName != latestUser.userFirstName {
            request.userFirstName = trimmedFirstName
        }
        if trimmedSecondName != latestUser.userSecondName {
            request.userSecondName = trimmedSecondName
        }
        if ageValue != latestUser.userAge {
            request.userAge = ageValue
        }
        if trimmedAddress != latestUser.userAddress {
            request.userAddress = trimmedAddress
        }

        let normalizedExistingPhoto = (latestUser.userProfilePhoto ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedProfilePhoto != normalizedExistingPhoto {
            request.userProfilePhoto = trimmedProfilePhoto.isEmpty ? nil : trimmedProfilePhoto
        }

        let hasRemoteChanges = request.userFirstName != nil
            || request.userSecondName != nil
            || request.userAge != nil
            || request.userAddress != nil
            || trimmedProfilePhoto != normalizedExistingPhoto

        if !hasRemoteChanges && !didUploadPhoto {
            errorMessage = "Нет изменений для сохранения"
            return
        }

        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            if hasRemoteChanges {
                let updatedUser = try await store.saveProfile(
                    accessToken: session.currentAccessToken,
                    request: request
                )
                onUserUpdated(updatedUser)
            } else {
                onUserUpdated(latestUser)
            }
            onClose()
        } catch let error as AuthServiceError {
            errorMessage = resolveActionError(error)
        } catch {
            errorMessage = "Не удалось сохранить профиль"
        }
    }

    private func loadSelectedPhoto(from item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                errorMessage = "Не удалось прочитать выбранное фото"
                return
            }

            guard let optimizedData = optimizedJPEGData(from: data) else {
                await MainActor.run {
                    errorMessage = "Не удалось подготовить фото к загрузке"
                }
                return
            }

            await MainActor.run {
                selectedPhotoData = optimizedData
                errorMessage = nil
            }
        } catch {
            await MainActor.run {
                errorMessage = "Не удалось открыть фото из галереи"
            }
        }
    }

    private func optimizedJPEGData(from data: Data) -> Data? {
        guard let image = UIImage(data: data) else {
            return nil
        }

        let maxDimension: CGFloat = 1024
        let originalSize = image.size
        let scale = min(maxDimension / max(originalSize.width, originalSize.height), 1)
        let targetSize = CGSize(width: originalSize.width * scale, height: originalSize.height * scale)

        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let renderedImage = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }

        return renderedImage.jpegData(compressionQuality: 0.82)
    }
}

/// Фото профиля качается при входе в приложение, а не в момент открытия экрана.
@MainActor
final class ProfilePhotoCache: ObservableObject {
    static let shared = ProfilePhotoCache()

    @Published private var image: UIImage?
    private var loadedKey: String?
    private var requestID = UUID()

    func prefetch(_ photoKey: String?) {
        let key = photoKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !key.isEmpty, AppConfig.mediaURL(for: key) != nil else {
            image = nil
            loadedKey = nil
            return
        }
        guard loadedKey != key || image == nil else { return }
        guard let url = AppConfig.mediaURL(for: key) else { return }

        let token = UUID()
        requestID = token
        Task.detached {
            do {
                let (data, response) = try await URLSession.shared.data(from: url)
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    return
                }
                let thumbnail = ProfilePhotoCache.thumbnail(from: data, maxPixel: 320)
                await MainActor.run {
                    guard ProfilePhotoCache.shared.requestID == token else { return }
                    ProfilePhotoCache.shared.image = thumbnail
                    ProfilePhotoCache.shared.loadedKey = key
                }
            } catch {
                return
            }
        }
    }

    func image(matching photoKey: String) -> UIImage? {
        let key = photoKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard loadedKey == key else { return nil }
        return image
    }

    nonisolated private static func thumbnail(from data: Data, maxPixel: CGFloat) -> UIImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ] as CFDictionary
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

private struct ProfileSectionPager<ProfilePage: View, SettingsPage: View>: View {
    @Binding var selection: ProfileEditorView.ProfileSection
    @Binding var activeSection: ProfileEditorView.ProfileSection?
    @Binding var pendingSection: ProfileEditorView.ProfileSection?
    let pageWidth: CGFloat
    @ViewBuilder let profilePage: () -> ProfilePage
    @ViewBuilder let settingsPage: () -> SettingsPage

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                profilePage()
                    .frame(width: pageWidth)
                    .id(ProfileEditorView.ProfileSection.profile)

                settingsPage()
                    .frame(width: pageWidth)
                    .id(ProfileEditorView.ProfileSection.settings)
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $activeSection)
        .onScrollPhaseChange { _, newPhase in
            guard newPhase == .idle,
                  let pendingSection,
                  pendingSection != selection else {
                return
            }
            selection = pendingSection
        }
        .onChange(of: activeSection) { _, section in
            guard let section else { return }
            pendingSection = section
        }
    }
}
