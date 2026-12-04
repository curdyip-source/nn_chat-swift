// Отправка, правка и вложения ленты.

import Foundation

extension HomeStore {
    func loadParticipants(accessToken: String?) async {
        guard let accessToken else { return }
        do {
            participants = try await client.fetchParticipants(accessToken: accessToken)
        } catch {
        }
    }

    func reloadMessages(accessToken: String?) async {
        guard let accessToken else { return }
        await syncDelta(accessToken: accessToken)
    }

    func sendMessage(accessToken: String?) async {
        _ = accessToken
    }

    func sendMessage(accessToken: String?, currentUser: AuthUser, text: String, clearDraft: Bool, mentionedUserIDs: [Int] = []) async {
        guard let accessToken else { return }
        let normalizedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedText.isEmpty else { return }

        let localMessageID = nextLocalMessageID()
        let localMessage = HomeMessage.makeLocalTextMessage(
            id: localMessageID,
            text: normalizedText,
            user: currentUser,
            deliveryState: .pending
        )

        if clearDraft {
            messageDraft = ""
        }
        mergeMessage(localMessage)

        let idempotencyKey = idempotencyKey(for: localMessageID)
        do {
            let createdMessage = try await client.sendMessage(accessToken: accessToken, text: normalizedText, mentionedUserIDs: mentionedUserIDs, idempotencyKey: idempotencyKey)
            replaceMessage(localID: localMessageID, with: createdMessage)
            localMessageIdempotencyKeys.removeValue(forKey: localMessageID)
            reloadMessagesInBackground(accessToken: accessToken)
        } catch {
            updateLocalMessageState(messageID: localMessageID, deliveryState: .failed)
            if error.isPermissionDenied {
                AppAlertCenter.shared.showPermissionDenied()
            }
        }
    }

    /// Returns the stable idempotency key for a pending local message, creating one on first use.
    /// Reusing it across retries lets the server collapse a re-sent create into the original.
    func idempotencyKey(for localMessageID: Int) -> String {
        if let existing = localMessageIdempotencyKeys[localMessageID] {
            return existing
        }
        let key = UUID().uuidString
        localMessageIdempotencyKeys[localMessageID] = key
        return key
    }

    func retryFailedMessage(accessToken: String?, currentUser: AuthUser, message: HomeMessage) async {
        guard let accessToken, message.canRetryDelivery else { return }

        if !message.attachments.isEmpty {
            guard let payload = localAttachmentPayloads[message.id] else { return }
            updateLocalMessageState(messageID: message.id, deliveryState: .pending)
            await finishSendingAttachment(accessToken: accessToken, localMessageID: message.id, payload: payload)
            return
        }

        if let creation = pendingBusinessDocumentCreations[message.id] {
            updateLocalMessageState(messageID: message.id, deliveryState: .pending)
            await finishBusinessDocumentCreation(accessToken: accessToken, localMessageID: message.id, creation: creation)
            return
        }

        guard let messageText = message.messageText else { return }

        updateLocalMessageState(messageID: message.id, deliveryState: .pending)

        do {
            let createdMessage = try await client.sendMessage(accessToken: accessToken, text: messageText, idempotencyKey: idempotencyKey(for: message.id))
            replaceMessage(localID: message.id, with: createdMessage)
            localMessageIdempotencyKeys.removeValue(forKey: message.id)
            reloadMessagesInBackground(accessToken: accessToken)
        } catch {
            updateLocalMessageState(messageID: message.id, deliveryState: .failed)
            if error.isPermissionDenied {
                AppAlertCenter.shared.showPermissionDenied()
            }
        }
    }

    func updateMessage(accessToken: String?, messageID: Int, text: String) async throws -> HomeMessage {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }
        let updatedMessage = try await client.updateMessage(accessToken: accessToken, messageID: messageID, text: text)
        mergeMessage(updatedMessage)
        reloadMessagesInBackground(accessToken: accessToken)
        return updatedMessage
    }

    func deleteMessage(accessToken: String?, message: HomeMessage) async throws {
        if message.isLocalOnly {
            discardLocalMessage(message)
            return
        }

        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }

        messages.removeAll { $0.id == message.id }

        do {
            try await client.deleteMessage(accessToken: accessToken, messageID: message.id)
        } catch {
            mergeMessage(message)
            throw error
        }

        reloadMessagesInBackground(accessToken: accessToken)
    }

    func sendAttachment(accessToken: String?, currentUser: AuthUser, data: Data, filename: String, mimeType: String, attachmentKind: String) async throws -> HomeMessage {
        guard let accessToken else {
            throw AuthServiceError.transport("Сессия не найдена")
        }

        let localFileURL = try persistAttachmentToTemporaryURL(data: data, filename: filename)
        let localMessageID = nextLocalMessageID()
        let localAttachment = HomeMessageAttachment.makeLocal(
            id: localMessageID,
            kind: attachmentKind,
            filename: filename,
            mimeType: mimeType,
            sizeBytes: data.count,
            localFileURL: localFileURL
        )
        let localMessage = HomeMessage.makeLocalAttachmentMessage(
            id: localMessageID,
            attachment: localAttachment,
            user: currentUser,
            deliveryState: .pending
        )
        let payload = PendingAttachmentUpload(
            data: data,
            filename: filename,
            mimeType: mimeType,
            attachmentKind: attachmentKind,
            localFileURL: localFileURL
        )

        localAttachmentPayloads[localMessageID] = payload
        mergeMessage(localMessage)

        Task { [weak self] in
            await self?.finishSendingAttachment(accessToken: accessToken, localMessageID: localMessageID, payload: payload)
        }

        return localMessage
    }

    func finishSendingAttachment(accessToken: String, localMessageID: Int, payload: PendingAttachmentUpload) async {
        do {
            let uploadedAttachment = try await client.uploadMessageAttachment(
                accessToken: accessToken,
                data: payload.data,
                filename: payload.filename,
                mimeType: payload.mimeType,
                attachmentKind: payload.attachmentKind
            )
            let message = try await client.sendAttachmentMessage(
                accessToken: accessToken,
                attachments: [
                    HomeMessageAttachmentCreateRequest(
                        attachmentKind: uploadedAttachment.attachmentKind,
                        attachmentOriginalFilename: uploadedAttachment.attachmentOriginalFilename,
                        attachmentMimeType: uploadedAttachment.attachmentMimeType,
                        attachmentStorageKey: uploadedAttachment.attachmentStorageKey,
                        attachmentSizeBytes: uploadedAttachment.attachmentSizeBytes
                    )
                ],
                idempotencyKey: idempotencyKey(for: localMessageID)
            )
            localAttachmentPayloads.removeValue(forKey: localMessageID)
            localMessageIdempotencyKeys.removeValue(forKey: localMessageID)
            replaceMessage(localID: localMessageID, with: message)
            scheduleConfirmationReloads(accessToken: accessToken, localMessageID: message.id)
        } catch {
            updateLocalMessageState(messageID: localMessageID, deliveryState: .failed)
            if error.isPermissionDenied {
                AppAlertCenter.shared.showPermissionDenied()
            }
        }
    }

    func persistAttachmentToTemporaryURL(data: Data, filename: String) throws -> URL {
        let directoryURL = FileManager.default.temporaryDirectory.appendingPathComponent("chat-local-attachments", isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let sanitizedName = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = sanitizedName.isEmpty ? "attachment" : sanitizedName
        let targetURL = directoryURL.appendingPathComponent("\(UUID().uuidString)-\(finalName)")
        try data.write(to: targetURL, options: .atomic)
        return targetURL
    }

    func downloadAttachmentToTemporaryURL(_ attachment: HomeMessageAttachment) async throws -> URL {
        guard let url = attachment.mediaURL else {
            throw AuthServiceError.invalidResponse
        }

        let downloaded = try await client.downloadAttachment(from: url)
        let directoryURL = FileManager.default.temporaryDirectory.appendingPathComponent("chat-attachments", isDirectory: true)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let sanitizedFilename = attachment.attachmentOriginalFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetURL = directoryURL.appendingPathComponent(sanitizedFilename.isEmpty ? "attachment" : sanitizedFilename)
        if FileManager.default.fileExists(atPath: targetURL.path) {
            try FileManager.default.removeItem(at: targetURL)
        }
        try downloaded.data.write(to: targetURL, options: .atomic)
        return targetURL
    }

    func presentMediaPlaceholder(kind: String) {
        mediaAlertTitle = kind
        isMediaAlertPresented = true
    }
}
