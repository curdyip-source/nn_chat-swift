// Плашки позиции и комментарии заказа, вынесенные из экрана заказа.

import SwiftUI
import UIKit

/// Плашка «Кол-во/Цена/Валюта/Сумма» у позиции — общая для заказа, инвентаризации и приёмки.
struct OrderCompactMetricView: View {
    let title: String
    let value: String
    /// Заголовок всегда в одну строку: плашка не уже него (ряд делит ширину по содержимому).
    var keepsTitleOnOneLine = false

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(keepsTitleOnOneLine ? 1 : nil)
                .fixedSize(horizontal: keepsTitleOnOneLine, vertical: false)
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, keepsTitleOnOneLine ? 8 : 10)
        .padding(.vertical, 6)
        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct OrderCommentsSection: View {
    let comments: [HomeOrderComment]
    let currentUserID: Int?
    var currentUserIsAdmin: Bool = false
    var mentionNames: [String] = []
    let isComposerActive: Bool
    let onOpenAttachment: (HomeOrderCommentAttachment) -> Void
    let onRetryComment: (HomeOrderComment) -> Void
    let onReplyComment: (HomeOrderComment) -> Void
    let onEditComment: (HomeOrderComment) -> Void
    let onCopyComment: (HomeOrderComment) -> Void
    let onDeleteComment: (HomeOrderComment) -> Void
    let onTogglePinComment: (HomeOrderComment) -> Void
    let onBackgroundTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Чат заказа")
                .font(.system(size: 17, weight: .semibold, design: .rounded))

            Group {
                if comments.isEmpty {
                    Text("Пока без сообщений")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onBackgroundTap)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            VStack(spacing: 10) {
                                ForEach(comments) { comment in
                                    OrderCommentRow(
                                        comment: comment,
                                        isOwn: comment.ownerUserID == currentUserID,
                                        canEdit: comment.ownerUserID == currentUserID,
                                        canDelete: comment.ownerUserID == currentUserID || currentUserIsAdmin,
                                        mentionNames: mentionNames,
                                        onOpenAttachment: onOpenAttachment,
                                        onRetryComment: onRetryComment,
                                        onReplyComment: onReplyComment,
                                        onEditComment: onEditComment,
                                        onCopyComment: onCopyComment,
                                        onDeleteComment: onDeleteComment,
                                        onTogglePinComment: onTogglePinComment
                                    )
                                    .id(comment.id)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                        .scrollDismissesKeyboard(.interactively)
                        .frame(maxHeight: isComposerActive ? 380 : 310)
                        .contentShape(Rectangle())
                        .onTapGesture(perform: onBackgroundTap)
                        .onAppear {
                            if let lastID = comments.last?.id {
                                proxy.scrollTo(lastID, anchor: .bottom)
                            }
                        }
                        .onChange(of: comments.last?.id) { _, newID in
                            guard let newID else { return }
                            withAnimation(.easeOut(duration: 0.2)) {
                                proxy.scrollTo(newID, anchor: .bottom)
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.black.opacity(0.04), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct OrderCommentRow: View {
    let comment: HomeOrderComment
    let isOwn: Bool
    var canEdit: Bool = false
    var canDelete: Bool = false
    var mentionNames: [String] = []
    let onOpenAttachment: (HomeOrderCommentAttachment) -> Void
    let onRetryComment: (HomeOrderComment) -> Void
    let onReplyComment: (HomeOrderComment) -> Void
    let onEditComment: (HomeOrderComment) -> Void
    let onCopyComment: (HomeOrderComment) -> Void
    let onDeleteComment: (HomeOrderComment) -> Void
    let onTogglePinComment: (HomeOrderComment) -> Void

    // Редактировать можно только своё текстовое сообщение без вложений (как в чате).
    private var isEditable: Bool {
        canEdit && !comment.isLocalOnly && comment.attachments.isEmpty && comment.hasCopyableText
    }

    // Закреплять можно любое отправленное сообщение с текстом — своё и чужое.
    private var isPinnable: Bool {
        !comment.isLocalOnly && comment.hasCopyableText
    }

    var body: some View {
        VStack(alignment: isOwn ? .trailing : .leading, spacing: 6) {
            HStack(spacing: 4) {
                // Закреплённое видно сразу, без открытия меню: скрепка у имени автора.
                if comment.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                Text(comment.displayName)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: isOwn ? .trailing : .leading)

            VStack(alignment: .leading, spacing: 6) {
                if let reply = comment.replyFragment {
                    replyPreview(reply)
                }

                if !comment.visibleText.isEmpty {
                    Text(MentionEngine.attributedText(for: comment.visibleText, mentionNames: mentionNames, color: MentionEngine.mentionHighlightColor))
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(isOwn ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                if !comment.attachments.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(comment.attachments) { attachment in
                            OrderCommentAttachmentCard(attachment: attachment, isOwn: isOwn, onOpen: {
                                onOpenAttachment(attachment)
                            })
                        }
                    }
                }

                deliveryMeta
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                isOwn ? Color(red: 0.96, green: 0.44, blue: 0.27) : Color(uiColor: .secondarySystemBackground),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .frame(maxWidth: 320, alignment: isOwn ? .trailing : .leading)
            .contextMenu {
                // Первым пунктом — закрепление: текст закреплённого сообщения выводится
                // в карточке заказа в списках СРМ, поэтому вложения без текста закрепить
                // нечем (в карточке они не показываются).
                if isPinnable {
                    Button {
                        onTogglePinComment(comment)
                    } label: {
                        Label(comment.isPinned ? "Открепить" : "Закрепить", systemImage: comment.isPinned ? "pin.slash" : "pin")
                    }
                }

                if !comment.isLocalOnly {
                    Button {
                        onReplyComment(comment)
                    } label: {
                        Label("Ответить", systemImage: "arrowshape.turn.up.left")
                    }
                }

                if isEditable {
                    Button {
                        onEditComment(comment)
                    } label: {
                        Label("Изменить", systemImage: "pencil")
                    }
                }

                if comment.canRetryDelivery {
                    Button {
                        onRetryComment(comment)
                    } label: {
                        Label("Отправить снова", systemImage: "arrow.clockwise")
                    }
                }

                if comment.hasCopyableText {
                    Button {
                        onCopyComment(comment)
                    } label: {
                        Label("Скопировать", systemImage: "doc.on.doc")
                    }
                }

                if canDelete || comment.isLocalOnly {
                    Button(role: .destructive) {
                        onDeleteComment(comment)
                    } label: {
                        Label("Удалить", systemImage: "trash")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: isOwn ? .trailing : .leading)
    }

    @ViewBuilder
    private func replyPreview(_ reply: HomeReplyFragment) -> some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill((isOwn ? Color.white : Color.accentColor).opacity(isOwn ? 0.9 : 0.8))
                .frame(width: 3)
                .clipShape(Capsule())

            VStack(alignment: .leading, spacing: 1) {
                Text(reply.author)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(isOwn ? Color.white : Color.primary)
                    .lineLimit(1)

                if !reply.message.isEmpty {
                    Text(reply.message)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle((isOwn ? Color.white : Color.secondary).opacity(0.82))
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            (isOwn ? Color.white.opacity(0.16) : Color.primary.opacity(0.06)),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var deliveryMeta: some View {
        HStack(spacing: 6) {
            switch comment.deliveryState {
            case .pending:
                ProgressView()
                    .controlSize(.mini)
                    .tint((isOwn ? Color.white : Color.secondary).opacity(0.72))
            case .failed:
                Image(systemName: "exclamationmark.circle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.red.opacity(0.92))
            case .sent:
                EmptyView()
            }

            if let createdAt = comment.parsedCreatedAt {
                Text(Self.timeFormatter.string(from: createdAt))
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle((isOwn ? Color.white : Color.secondary).opacity(0.72))
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "HH:mm"
        return formatter
    }()
}

struct OrderCommentAttachmentCard: View {
    let attachment: HomeOrderCommentAttachment
    let isOwn: Bool
    let onOpen: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(isOwn ? 0.16 : 0.10))
                .frame(width: 50, height: 50)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    if attachment.isPhoto, let mediaURL = attachment.mediaURL {
                        AsyncImage(url: mediaURL) { phase in
                            switch phase {
                            case let .success(image):
                                image
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 50, height: 50)
                            case .failure:
                                Image(systemName: "photo")
                                    .font(.system(size: 20, weight: .semibold))
                                    .foregroundStyle((isOwn ? Color.white : Color.primary).opacity(0.82))
                            default:
                                ProgressView()
                                    .tint(isOwn ? .white : .primary)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .clipped()
                    } else {
                        Image(systemName: attachment.isPhoto ? "photo" : "doc")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle((isOwn ? Color.white : Color.primary).opacity(0.82))
                    }
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(attachment.attachmentOriginalFilename)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(isOwn ? Color.white : Color.primary)
                    .lineLimit(2)

                if let size = attachment.attachmentSizeBytes {
                    Text(Self.byteFormatter.string(fromByteCount: Int64(size)))
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle((isOwn ? Color.white : Color.secondary).opacity(0.72))
                }
            }

            Spacer(minLength: 0)
        }
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onTapGesture(perform: onOpen)
    }

    private static let byteFormatter: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()
}

struct OrderCommentPhotoViewer: View {
    let attachment: HomeOrderCommentAttachment
    let onDismiss: () -> Void

    var body: some View {
        PhotoAttachmentViewer(mediaURL: attachment.mediaURL, onDismiss: onDismiss)
    }
}

struct OrderCommentComposeBanner: View {
    let title: String
    var author: String?
    let snippet: String
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Rectangle()
                .fill(Color.accentColor.opacity(0.9))
                .frame(width: 3, height: 30)
                .clipShape(Capsule())

            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(.secondary)
                if let author {
                    Text(author)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                Text(snippet)
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .background(Color(uiColor: .secondarySystemBackground), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(uiColor: .secondarySystemBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct OrderCommentInputPanel: View {
    @Binding var text: String
    let isTextFieldFocused: FocusState<Bool>.Binding?
    let isSending: Bool
    let onAttach: () -> Void
    let onSend: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            Button(action: onAttach) {
                Image(systemName: "paperclip")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(Color(uiColor: .secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            TextField(
                "",
                text: $text,
                prompt: Text("Сообщение").foregroundStyle(.secondary),
                axis: .vertical
            )
            .orderCommentFocused(isTextFieldFocused)
            .font(.system(size: 16, weight: .medium, design: .rounded))
            .foregroundStyle(.primary)
            .lineLimit(1 ... 4)
            .textInputAutocapitalization(.sentences)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(Color(uiColor: .secondarySystemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color(uiColor: .separator).opacity(0.35), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

            Button(action: onSend) {
                Group {
                    if isSending {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "envelope.fill")
                            .font(.system(size: 16, weight: .bold))
                    }
                }
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.black)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(isSending || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

private extension View {
    @ViewBuilder
    func orderCommentFocused(_ binding: FocusState<Bool>.Binding?) -> some View {
        if let binding {
            self.focused(binding)
        } else {
            self
        }
    }
}

struct OrderCommentAttachmentMenu: View {
    let onPhotoTap: () -> Void
    let onCameraTap: () -> Void
    let onFileTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Файл или фото")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.64))
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 12)

            Rectangle()
                .fill(Color.white.opacity(0.08))
                .frame(height: 1)
                .padding(.horizontal, 12)

            OrderCommentAttachmentMenuButton(title: "Фото", action: onPhotoTap)
            OrderCommentAttachmentMenuButton(title: "Камера", action: onCameraTap)
            OrderCommentAttachmentMenuButton(title: "Файл", action: onFileTap)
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
}

struct OrderCommentAttachmentMenuButton: View {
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

struct OrderDocumentItemViewModel: Identifiable {
    let id: Int
    let name: String
    let statusTitle: String
    let statusColor: Color
    let selectedStatusID: Int?
    let statuses: [HomeStatus]
    let quantity: String
    let price: String
    let currencyTitle: String
    let quantityValue: Int
    let priceValue: Double?

    /// Сумма по позиции (цена × количество), если цена распарсилась.
    var lineTotal: Double? {
        priceValue.map { $0 * Double(quantityValue) }
    }
}

/// Парсит строковую цену бэкенда (возможны пробелы-разделители и запятая) в Double.
func parseOrderItemPrice(_ raw: String) -> Double? {
    let normalized = raw
        .replacingOccurrences(of: "\u{00A0}", with: "")
        .replacingOccurrences(of: " ", with: "")
        .replacingOccurrences(of: ",", with: ".")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    return normalized.isEmpty ? nil : Double(normalized)
}

/// Форматирует сумму: целые — без дробной части, иначе две цифры.
func formatOrderAmount(_ value: Double) -> String {
    if value.rounded() == value {
        return String(format: "%.0f", value)
    }
    return String(format: "%.2f", value)
}

struct OrderItemMovementSelection: Identifiable {
    let itemID: Int
    let statusID: Int
    let sourceEstablishmentID: Int?
    let destinationEstablishmentID: Int?

    var id: String {
        "\(itemID)-\(statusID)"
    }
}

struct OrderItemMovementRouteSheet: View {
    let establishments: [HomeEstablishment]
    let initialSourceEstablishmentID: Int?
    let initialDestinationEstablishmentID: Int?
    let onClose: () -> Void
    let onConfirm: (Int, Int) -> Void

    @State private var sourceEstablishmentID: Int?
    @State private var destinationEstablishmentID: Int?

    init(
        establishments: [HomeEstablishment],
        initialSourceEstablishmentID: Int?,
        initialDestinationEstablishmentID: Int?,
        onClose: @escaping () -> Void,
        onConfirm: @escaping (Int, Int) -> Void
    ) {
        self.establishments = establishments
        self.initialSourceEstablishmentID = initialSourceEstablishmentID
        self.initialDestinationEstablishmentID = initialDestinationEstablishmentID
        self.onClose = onClose
        self.onConfirm = onConfirm
        _sourceEstablishmentID = State(initialValue: initialSourceEstablishmentID)
        _destinationEstablishmentID = State(initialValue: initialDestinationEstablishmentID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Перемещение")
                .font(.system(size: 20, weight: .bold, design: .rounded))
                .foregroundStyle(.white)

            Text("Выбери точки Откуда и Куда")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.68))

            routeSelector(title: "Откуда", selection: $sourceEstablishmentID)
            routeSelector(title: "Куда", selection: $destinationEstablishmentID)

            HStack(spacing: 10) {
                Button(action: onClose) {
                    Text("Отмена")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    guard let sourceEstablishmentID, let destinationEstablishmentID else { return }
                    onConfirm(sourceEstablishmentID, destinationEstablishmentID)
                } label: {
                    Text("Сохранить")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(sourceEstablishmentID == nil || destinationEstablishmentID == nil || sourceEstablishmentID == destinationEstablishmentID)
                .opacity(sourceEstablishmentID == nil || destinationEstablishmentID == nil || sourceEstablishmentID == destinationEstablishmentID ? 0.55 : 1)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(red: 0.10, green: 0.10, blue: 0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(Color.white.opacity(0.08), lineWidth: 1)
                )
        )
        .shadow(color: .black.opacity(0.24), radius: 18, x: 0, y: 10)
    }

    private func routeSelector(title: String, selection: Binding<Int?>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.82))

            Menu {
                ForEach(establishments) { establishment in
                    Button {
                        selection.wrappedValue = establishment.id
                    } label: {
                        Text(establishment.establishmentName)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(establishmentTitle(for: selection.wrappedValue) ?? "Выбери точку")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }

    private func establishmentTitle(for id: Int?) -> String? {
        establishments.first(where: { $0.id == id })?.establishmentName
    }
}
