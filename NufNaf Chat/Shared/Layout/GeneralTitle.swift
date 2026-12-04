//
//  GeneralTitle.swift
//  myclearprojectIOS
//
//  Created by Александр Воробьев on 24.03.2026.
//

import SwiftUI

struct GeneralTitle: View {
    static let contentHeight: CGFloat = 56

    @EnvironmentObject private var session: AppSession
    @ObservedObject private var serverLink = ServerLink.shared

    let topInset: CGFloat

    private var showsFilterButton: Bool {
        // Фильтр относится к ленте (чат и СРМ) — на экране «Задачи» фильтровать нечего.
        guard session.chatFilterState.displayMode != .todo else { return false }
        return session.currentUser != nil && !session.isProfileOpen && session.activeDocument == nil
    }

    private var isCRMMode: Bool {
        session.chatFilterState.displayMode == .crm
    }

    /// Чек-лист нужен только в «Товарах» — он про сборку позиций. В «Заказах» и
    /// «Отгрузках» на этом месте создание заказа.
    private var showsChecklistButton: Bool {
        isCRMMode && session.crmSection == .products
    }

    private var showsCreateOrderButton: Bool {
        isCRMMode && session.crmSection != .products
    }

    // Активные (не дефолтные) критерии фильтра подсвечиваем зелёным, чтобы не забыть
    // про, например, оставленный фильтр по складу. Приоритет у «открыт» (чёрный на белом).
    private var filterIconColor: Color {
        if session.isChatFilterPresented {
            return .black
        }
        return session.chatFilterState.hasActiveCriteria
            ? Color(red: 0.30, green: 0.82, blue: 0.46)
            : .white
    }

    private var trailingIconName: String {
        if showsCreateOrderButton { return "plus" }
        if showsChecklistButton { return "checklist" }
        return "person.crop.circle"
    }

    private var isTrailingButtonActive: Bool {
        if showsCreateOrderButton { return false }
        if showsChecklistButton { return session.isChecklistOpen }
        return session.isProfileOpen
    }

    private var trailingAccessibilityLabel: String {
        if showsCreateOrderButton { return "Создать заказ" }
        if showsChecklistButton { return "Чек-лист" }
        return "Профиль"
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            AppTheme.titleBackground

            HStack(spacing: 12) {
                if showsFilterButton {
                    Button {
                        session.toggleChatFilterPanel()
                    } label: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(filterIconColor)
                            .frame(width: 36, height: 36)
                            .background(session.isChatFilterPresented ? Color.white : Color.white.opacity(0.08))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Фильтр")
                } else {
                    Color.clear
                        .frame(width: 36, height: 36)
                }

                Spacer()

                HStack(spacing: 4) {
                    Image("GeneralTitle_Logo")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 16)
                        .offset(y: -1)

                    Text("NufNaf")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(AppTheme.titleText)

                    if case .authenticated = session.screenState {
                        ServerLinkMark(phase: serverLink.phase)
                    }
                }

                Spacer()

                if session.currentUser != nil {
                    Button {
                        if showsCreateOrderButton {
                            session.requestOrderComposer()
                        } else if showsChecklistButton {
                            session.toggleChecklist()
                        } else {
                            session.toggleProfile()
                        }
                    } label: {
                        Image(systemName: trailingIconName)
                            .font(.system(size: 19, weight: .medium))
                            .foregroundStyle(isTrailingButtonActive ? Color.black : Color.white)
                            .frame(width: 36, height: 36)
                            .background(isTrailingButtonActive ? Color.white : Color.white.opacity(0.08))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(trailingAccessibilityLabel)
                } else {
                    Color.clear
                        .frame(width: 36, height: 36)
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity)
        .frame(height: topInset + Self.contentHeight)
        .overlay(alignment: .bottom) {
            ZStack {
                LinearGradient(
                    colors: [
                        Color.clear,
                        Color.white.opacity(0.18),
                        Color.white.opacity(0.55),
                        Color.white.opacity(0.18),
                        Color.clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(height: 0.8)

                LinearGradient(
                    colors: [
                        Color.clear,
                        Color.white.opacity(0.10),
                        Color.clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(height: 6)
                .blur(radius: 3)
            }
            .offset(y: 1)
            .allowsHitTesting(false)
        }
    }
}

#Preview {
    GeneralTitle(topInset: 0)
        .environmentObject(AppSession())
}
