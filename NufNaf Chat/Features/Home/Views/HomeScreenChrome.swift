// Куски главного экрана, вынесенные из HomeView: листание страниц и меню сообщений.

import SwiftUI
import UIKit

struct HomePagingContainer<ChatPage: View, CRMPage: View, PricePage: View, TodoPage: View>: View {
    let currentPage: HomeDisplayMode
    let onSettledPage: (HomeDisplayMode) -> Void
    var onInteractionBegan: () -> Void = {}
    let showChat: Bool
    let showCrm: Bool
    let showPrice: Bool
    let showTodo: Bool
    /// Временный запрет листания: страница просит не перехватывать её жест.
    var isPagingDisabled: Bool = false
    @ViewBuilder let chatPage: () -> ChatPage
    @ViewBuilder let crmPage: () -> CRMPage
    @ViewBuilder let pricePage: () -> PricePage
    @ViewBuilder let todoPage: () -> TodoPage

    @State private var activePage: HomeDisplayMode?
    @State private var pendingPage: HomeDisplayMode?

    // Сигнатура набора видимых страниц: меняется при выдаче/отзыве раздела.
    private var pageSignature: String { "\(showChat)-\(showCrm)-\(showPrice)-\(showTodo)" }

    var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1)

            ScrollView(.horizontal) {
                // Порядок страниц: Прайс → Чат → СРМ → Задачи.
                HStack(spacing: 0) {
                    if showPrice {
                        pricePage()
                            .frame(width: width)
                            .id(HomeDisplayMode.price)
                    }

                    if showChat {
                        chatPage()
                            .frame(width: width)
                            .id(HomeDisplayMode.chat)
                    }

                    if showCrm {
                        crmPage()
                            .frame(width: width)
                            .id(HomeDisplayMode.crm)
                    }

                    if showTodo {
                        todoPage()
                            .frame(width: width)
                            .id(HomeDisplayMode.todo)
                    }
                }
                .scrollTargetLayout()
                // Гасим rubber-band оверскролл ТОЛЬКО у этого (горизонтального) пейджера,
                // чтобы по краям не появлялся пустой горизонтальный «паддинг».
                // Не используем глобальный UIScrollView.appearance().bounces — он бы убил
                // вертикальный bounce у списка чата и всех остальных скроллов.
                .background(PagerBounceDisabler())
            }
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.paging)
            .scrollDisabled(isPagingDisabled)
            .scrollPosition(id: $activePage)
            .onScrollPhaseChange { _, newPhase in
                // Как только распознано боковое движение пальца — закрываем клавиатуру,
                // чтобы она уезжала вместе с началом свайпа, а не после перелистывания.
                if newPhase == .interacting {
                    onInteractionBegan()
                }
                guard newPhase == .idle,
                      let pendingPage,
                      pendingPage != currentPage else {
                    return
                }
                onSettledPage(pendingPage)
            }
            .onChange(of: activePage) { _, page in
                guard let page else { return }
                pendingPage = page
            }
            .onChange(of: currentPage) { _, page in
                pendingPage = page
                guard activePage != page else { return }
                withAnimation(.interactiveSpring(response: 0.32, dampingFraction: 0.86)) {
                    activePage = page
                }
            }
            .onChange(of: pageSignature) { _, _ in
                // Набор доступных страниц изменился (выдали/забрали раздел). Переякориваем
                // пейджер на ТЕКУЩИЙ режим, чтобы вставка/удаление страницы слева не сдвигала
                // экран (при добавлении прав пользователь остаётся там, где был).
                let target = currentPage
                activePage = target
                pendingPage = target
                DispatchQueue.main.async { activePage = target }
            }
            .onAppear {
                activePage = currentPage
                pendingPage = currentPage
            }
        }
    }
}

/// Находит ближайший вышестоящий UIScrollView (горизонтальный пейджер) и отключает у него
/// bounce. Scoped: затрагивает только пейджер, в котором размещён, не глобально.
struct PagerBounceDisabler: UIViewRepresentable {
    final class Coordinator {
        var applied = false
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        DispatchQueue.main.async { Self.disableBounce(from: view, coordinator: context.coordinator) }
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        // Применяем один раз — без повторного обхода иерархии на каждом обновлении.
        guard !context.coordinator.applied else { return }
        DispatchQueue.main.async { Self.disableBounce(from: uiView, coordinator: context.coordinator) }
    }

    private static func disableBounce(from view: UIView, coordinator: Coordinator) {
        guard !coordinator.applied else { return }
        var candidate = view.superview
        while let current = candidate {
            if let scrollView = current as? UIScrollView {
                scrollView.bounces = false
                scrollView.alwaysBounceHorizontal = false
                coordinator.applied = true
                return
            }
            candidate = current.superview
        }
    }
}

struct AttachmentActionMenu: View {
    let onPhotoTap: () -> Void
    let onCameraTap: () -> Void
    let onFileTap: () -> Void
    let onOrderTap: () -> Void
    let onProductRegistrationTap: () -> Void
    let onInventoryTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Файл или фото")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.64))
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 12)

            menuDivider

            AttachmentMenuButton(title: "Фото", action: onPhotoTap)
            AttachmentMenuButton(title: "Камера", action: onCameraTap)
            AttachmentMenuButton(title: "Файл", action: onFileTap)

            Text("Документы")
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.54))
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 10)

            menuDivider

            AttachmentMenuButton(title: "Заказ", action: onOrderTap)
            AttachmentMenuButton(title: "Приемка", action: onProductRegistrationTap)
            AttachmentMenuButton(title: "Инвентаризация", action: onInventoryTap)
        }
        .frame(width: 228, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(red: 0.10, green: 0.10, blue: 0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.24), radius: 18, x: 0, y: 10)
        )
        .overlay(alignment: .bottomLeading) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Color(red: 0.10, green: 0.10, blue: 0.12))
                .frame(width: 14, height: 14)
                .rotationEffect(.degrees(45))
                .offset(x: 18, y: 6)
        }
    }

    private var menuDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
            .padding(.horizontal, 12)
    }
}

struct AttachmentMenuButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ChatMessageActionMenu: View {
    let message: HomeMessage
    let isOwnMessage: Bool
    let onReply: () -> Void
    let onEdit: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void

    private var canReply: Bool {
        !message.isLocalOnly
    }

    private var canEdit: Bool {
        message.documentKind == nil && message.attachments.isEmpty && message.messageType == "message" && message.deliveryState == .sent
    }

    private var canCopy: Bool {
        // Только текст: без карточек-документов и без вложений, и есть что копировать.
        message.documentKind == nil && message.attachments.isEmpty && !message.visibleMessageText.isEmpty
    }

    private var canDelete: Bool {
        message.documentKind == nil && isOwnMessage
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if canReply {
                MessageActionButton(title: "Ответить", action: onReply)
            }

            if canEdit {
                if canReply {
                    menuDivider
                }
                MessageActionButton(title: "Изменить", action: onEdit)
            }

            if canCopy {
                if canReply || canEdit {
                    menuDivider
                }
                MessageActionButton(title: "Скопировать", action: onCopy)
            }

            if canDelete {
                if canReply || canEdit || canCopy {
                    menuDivider
                }
                MessageActionButton(title: "Удалить", isDestructive: true, action: onDelete)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(red: 0.10, green: 0.10, blue: 0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private var menuDivider: some View {
        Rectangle()
            .fill(Color.white.opacity(0.08))
            .frame(height: 1)
            .padding(.horizontal, 12)
    }
}

struct ChatMessageFocusOverlay: View {
    let message: HomeMessage
    let isOwnMessage: Bool
    let onReply: () -> Void
    let onEdit: () -> Void
    let onCopy: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack {
            if isOwnMessage {
                Spacer(minLength: 54)
            }

            VStack(alignment: .trailing, spacing: 10) {
                ChatFocusedMessagePreview(message: message, isOwnMessage: isOwnMessage)

                ChatMessageActionMenu(
                    message: message,
                    isOwnMessage: isOwnMessage,
                    onReply: onReply,
                    onEdit: onEdit,
                    onCopy: onCopy,
                    onDelete: onDelete
                )
            }
            .frame(maxWidth: 310, alignment: .trailing)

            if !isOwnMessage {
                Spacer(minLength: 54)
            }
        }
    }
}

struct ChatFocusedMessagePreview: View {
    let message: HomeMessage
    let isOwnMessage: Bool

    var body: some View {
        Group {
            if message.documentKind != nil {
                documentPreview
            } else if !message.attachments.isEmpty {
                attachmentPreview
            } else {
                textPreview
            }
        }
        .shadow(color: .black.opacity(0.18), radius: 18, x: 0, y: 8)
    }

    private var textPreview: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let reply = message.replyFragment {
                VStack(alignment: .leading, spacing: 3) {
                    Text(reply.author)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(replyForegroundColor)
                        .lineLimit(1)

                    if !reply.message.isEmpty {
                        Text(reply.message)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(replyForegroundColor.opacity(0.82))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(replyBackgroundColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            if !message.visibleMessageText.isEmpty {
                Text(message.visibleMessageText)
                    .font(.system(size: 17, weight: .medium, design: .rounded))
                    .foregroundStyle(primaryTextColor)
                    .fixedSize(horizontal: false, vertical: true)
            }

            metaLine
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(textBubbleBackgroundColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(textBubbleBorderColor, lineWidth: 1)
                )
        )
    }

    private var attachmentPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(message.attachments) { attachment in
                HStack(alignment: .top, spacing: 12) {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(attachmentPreviewBackgroundColor)
                        .frame(width: 52, height: 52)
                        .overlay {
                            if attachment.isPhoto, let mediaURL = attachment.mediaURL {
                                AsyncImage(url: mediaURL) { phase in
                                    switch phase {
                                    case let .success(image):
                                        image
                                            .resizable()
                                            .scaledToFill()
                                    case .failure:
                                        Image(systemName: "photo")
                                            .font(.system(size: 22, weight: .semibold))
                                            .foregroundStyle(iconForegroundColor)
                                    default:
                                        ProgressView()
                                            .tint(iconForegroundColor)
                                    }
                                }
                            } else {
                                Image(systemName: attachment.isPhoto ? "photo" : "doc")
                                    .font(.system(size: 22, weight: .semibold))
                                    .foregroundStyle(iconForegroundColor)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 5) {
                        Text(attachment.attachmentOriginalFilename)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .foregroundStyle(primaryAttachmentTextColor)
                            .lineLimit(2)

                        if let attachmentSizeBytes = attachment.attachmentSizeBytes {
                            Text(sizeTitle(bytes: attachmentSizeBytes))
                                .font(.system(size: 13, weight: .medium, design: .rounded))
                                .foregroundStyle(secondaryAttachmentTextColor)
                        }
                    }

                    Spacer(minLength: 0)
                }
            }

            metaLine
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(attachmentBubbleBackgroundColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(attachmentBubbleBorderColor, lineWidth: 1)
                )
        )
    }

    private var documentPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(documentTitle)
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)

                    Text(documentSubtitle)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.68))
                }

                Spacer(minLength: 0)

                if let status = message.messageStatus {
                    Text(status)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(statusBackgroundColor, in: Capsule())
                }
            }

            if let messageText = message.messageText, !messageText.isEmpty {
                Text(messageText)
                    .font(.system(size: 14, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.86))
                    .fixedSize(horizontal: false, vertical: true)
            }

            metaLine
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0.18, green: 0.18, blue: 0.21))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
    }

    private var metaLine: some View {
        HStack {
            Spacer(minLength: 0)

            Text(formattedTimestamp)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(secondaryForegroundColor)
        }
    }

    private var replyForegroundColor: Color {
        isOwnMessage ? Color.black.opacity(0.72) : Color.white.opacity(0.82)
    }

    private var replyBackgroundColor: Color {
        isOwnMessage ? Color.black.opacity(0.08) : Color.white.opacity(0.08)
    }

    private var secondaryForegroundColor: Color {
        isOwnMessage ? Color.black.opacity(0.68) : Color.white.opacity(0.68)
    }

    private var iconForegroundColor: Color {
        (isOwnMessage ? Color.black : Color.white).opacity(0.8)
    }

    private var primaryTextColor: Color {
        isOwnMessage ? Color.black : Color.white
    }

    private var textBubbleBackgroundColor: Color {
        isOwnMessage ? Color.white : Color(red: 0.16, green: 0.16, blue: 0.19)
    }

    private var textBubbleBorderColor: Color {
        isOwnMessage ? Color.black.opacity(0.06) : Color.white.opacity(0.08)
    }

    private var attachmentBubbleBackgroundColor: Color {
        isOwnMessage ? Color.white : Color(red: 0.18, green: 0.18, blue: 0.21)
    }

    private var attachmentBubbleBorderColor: Color {
        isOwnMessage ? Color.black.opacity(0.06) : Color.white.opacity(0.08)
    }

    private var primaryAttachmentTextColor: Color {
        isOwnMessage ? Color.black : Color.white
    }

    private var secondaryAttachmentTextColor: Color {
        (isOwnMessage ? Color.black : Color.white).opacity(0.68)
    }

    private var attachmentPreviewBackgroundColor: Color {
        isOwnMessage ? Color.black.opacity(0.06) : Color.white.opacity(0.10)
    }

    private var documentTitle: String {
        switch message.documentKind {
        case "order":
            if let documentID = message.documentID {
                return "Заказ №\(documentID)"
            }
            return "Заказ"
        case "inventory":
            return "Инвентаризация"
        case "product_registration":
            return "Приемка"
        default:
            return "Документ"
        }
    }

    private var documentSubtitle: String {
        if message.documentKind == "order" {
            let establishment = orderEstablishmentTitle
            let orderCustomer = orderCustomerTitle

            if !orderCustomer.isEmpty {
                return "\(establishment) * \(orderCustomer)"
            }
            return establishment
        }

        if message.documentKind == "inventory" {
            return inventoryEstablishmentTitle
        }

        if message.documentKind == "product_registration" {
            let establishment = productRegistrationEstablishmentTitle
            let supplier = productRegistrationSupplierTitle

            if !supplier.isEmpty {
                return "\(establishment) * \(supplier)"
            }
            return establishment
        }

        if let documentID = message.documentID {
            return "document_id: \(documentID)"
        }

        return ""
    }

    private var orderCustomerTitle: String {
        if let orderCustomer = message.order?.orderCustomer.trimmingCharacters(in: .whitespacesAndNewlines), !orderCustomer.isEmpty {
            return orderCustomer
        }

        guard let messageText = message.messageText else { return "" }
        let firstSegment = messageText
            .components(separatedBy: "|")
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return firstSegment
    }

    private var orderEstablishmentTitle: String {
        if let establishment = message.order?.orderEstablishmentName?.trimmingCharacters(in: .whitespacesAndNewlines), !establishment.isEmpty {
            return establishment
        }
        return "Точка"
    }

    private var inventoryEstablishmentTitle: String {
        if let establishment = message.inventory?.inventoryEstablishmentName?.trimmingCharacters(in: .whitespacesAndNewlines), !establishment.isEmpty {
            return establishment
        }
        return "Точка"
    }

    private var productRegistrationEstablishmentTitle: String {
        if let establishment = message.productRegistration?.productRegistrationEstablishmentName?.trimmingCharacters(in: .whitespacesAndNewlines), !establishment.isEmpty {
            return establishment
        }
        return "Точка"
    }

    private var productRegistrationSupplierTitle: String {
        if let supplier = message.productRegistration?.productRegistrationSupplier?.trimmingCharacters(in: .whitespacesAndNewlines), !supplier.isEmpty {
            return supplier
        }

        guard let messageText = message.messageText else { return "" }
        let firstSegment = messageText
            .components(separatedBy: "|")
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return firstSegment
    }

    private var statusBackgroundColor: Color {
        BusinessDocumentColors.statusColor(message.messageStatusColor)
    }

    private var formattedTimestamp: String {
        if let date = message.parsedCreatedAt {
            return Self.displayFormatter.string(from: date)
        }
        return message.messageCreatedAt ?? ""
    }

    private func sizeTitle(bytes: Int) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: Int64(bytes))
    }

    private static let displayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

struct ChatMessageDeleteSheet: View {
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Удалить сообщение?")
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Сообщение будет удалено для всех участников чата.")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))

            HStack(spacing: 12) {
                Button(action: onCancel) {
                    Text("Отмена")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                Button(action: onConfirm) {
                    Text("Удалить для всех")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(Color.red.opacity(0.88), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0.10, green: 0.10, blue: 0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct MessageActionButton: View {
    let title: String
    var isDestructive = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(isDestructive ? Color.red.opacity(0.92) : .white)
                .frame(alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
    }
}

#Preview {
    PageTemplate {
        HomeView(
            user: AuthUser(
                userID: 1,
                userLogin: "demo",
                userAdmin: false,
                userActive: true,
                userFirstName: "Иван",
                userSecondName: "Иванов",
                userProfilePhoto: nil,
                userAge: 0,
                userAddress: "-",
                userVerifiedUserID: nil,
                userCreatedAt: nil,
                userEstablishmentRoles: nil,
                userSections: nil,
                userPushPreferences: nil,
                userScreenPreferences: nil
            )
        )
    }
    .environmentObject(AppSession())
}
