//
//  ContentView.swift
//  myclearprojectIOS
//
//  Created by Александр Воробьев on 24.03.2026.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var alertCenter: AppAlertCenter
    @EnvironmentObject private var versionGate: AppVersionGate
    @EnvironmentObject private var systemMessageCenter: SystemMessageCenter
    /// Один магазин на сохранение профиля. Не создаём новый при каждом открытии.
    @StateObject private var profileStore = HomeStore()
    /// Экран профиля собирается после первого кадра главного экрана и остаётся в памяти.
    @State private var isProfileWarmed = false

    var body: some View {
        ZStack {
            screenContent
            AppAlertOverlay(center: alertCenter)
                .zIndex(1000)
            // Блокер форс-апдейта — поверх всего, включая оверлей ошибок.
            AppUpdateGateOverlay(gate: versionGate)
                .zIndex(2000)
            // Системное сообщение — ещё выше: должно быть прочитано независимо от
            // того, заблокировано ли приложение форс-апдейтом.
            SystemMessageOverlay(center: systemMessageCenter)
                .zIndex(2100)
        }
        .animation(.easeInOut(duration: 0.2), value: versionGate.isBlocked)
        .animation(.easeInOut(duration: 0.18), value: systemMessageCenter.stage)
    }

    @ViewBuilder
    private var screenContent: some View {
        switch session.screenState {
        case .loading:
            ZStack {
                AppTheme.background
                    .ignoresSafeArea()

                ProgressView()
                    .tint(.white)
                    .scaleEffect(1.2)
            }
        case .login:
            LoginView()
        case let .authenticated(user):
            ZStack {
                PageTemplate {
                    HomeView(user: user)
                }

                if isProfileWarmed || session.isProfileOpen {
                    PageTemplate {
                        ProfileEditorView(user: session.currentUser ?? user, store: profileStore) {
                            session.closeProfile()
                        } onUserUpdated: { updatedUser in
                            session.updateAuthenticatedUser(updatedUser)
                        }
                    }
                    .opacity(session.isProfileOpen ? 1 : 0)
                    .allowsHitTesting(session.isProfileOpen)
                    .accessibilityHidden(!session.isProfileOpen)
                    .zIndex(session.isProfileOpen ? 20 : 0)
                    .animation(.easeInOut(duration: 0.18), value: session.isProfileOpen)
                }
            }
            .task(id: user.userID) {
                ProfilePhotoCache.shared.prefetch(user.userProfilePhoto)
                guard !isProfileWarmed else { return }
                // Сначала рисуется чат, следующим кадром прогревается профиль.
                await Task.yield()
                isProfileWarmed = true
            }
            .onChange(of: session.currentUser?.userProfilePhoto) { _, photo in
                ProfilePhotoCache.shared.prefetch(photo)
            }
        case let .awaitingApproval(user):
            PageTemplate {
                InactiveAccountView(user: user) {
                    session.showLogin()
                }
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppSession())
        .environmentObject(NotificationRouter.shared)
        .environmentObject(AppAlertCenter.shared)
        .environmentObject(AppVersionGate.shared)
}

