//
//  ServerLink.swift
//  NufNaf Chat
//
//  Состояние связи с сервером для точки справа от названия в шапке.
//

import Combine
import Network
import SwiftUI

@MainActor
final class ServerLink: ObservableObject {
    static let shared = ServerLink()

    enum Phase: Equatable {
        case connecting
        case online
        case offline
    }

    @Published private(set) var phase: Phase = .connecting

    /// Есть ли вообще сеть. Пишется с очереди монитора сразу, не дожидаясь главного потока.
    var interfaceUp: Bool { InterfaceFlag.get() }

    private let pathMonitor = NWPathMonitor()
    /// Текущая проверка связи. Когда сеть возвращается, её обрываем и начинаем заново,
    /// а не ждём, пока старый запрос сам отвалится по таймеру.
    private var linkAttempt: Task<Void, Never>?
    private var interfaceWait: CheckedContinuation<Void, Never>?

    private init() {
        pathMonitor.pathUpdateHandler = { path in
            let up = path.status == .satisfied
            let wasUp = InterfaceFlag.get()
            InterfaceFlag.set(up)
            Task { @MainActor in
                ServerLink.shared.applyInterface(up: up, wasUp: wasUp)
            }
        }
        pathMonitor.start(queue: DispatchQueue(label: "nufnaf.link"))
    }

    private func applyInterface(up: Bool, wasUp: Bool) {
        if !up {
            markOffline()
        } else if !wasUp {
            markConnecting()
            linkAttempt?.cancel()
            linkAttempt = nil
            interfaceWait?.resume()
            interfaceWait = nil
        }
    }

    func beginLinkAttempt(_ task: Task<Void, Never>) {
        linkAttempt = task
    }

    /// Спит, пока интерфейса нет. Как только сеть появилась — сразу просыпается.
    func waitUntilInterfaceUp() async {
        if interfaceUp { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if interfaceUp {
                continuation.resume()
                return
            }
            interfaceWait = continuation
        }
    }

    /// Новая попытка. Уже установленную связь не мигаем крутилкой.
    func beginAttempt() {
        if phase != .online {
            phase = .connecting
        }
    }

    func markConnecting() {
        phase = .connecting
    }

    func markOnline() {
        phase = .online
    }

    func markOffline() {
        phase = .offline
    }
}

/// Сеть есть или нет — без главного актора, чтобы авиарежим был виден ещё до перерисовки точки.
private nonisolated enum InterfaceFlag {
    static let lock = NSLock()
    nonisolated(unsafe) static var up = true

    static func get() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return up
    }

    static func set(_ value: Bool) {
        lock.lock()
        up = value
        lock.unlock()
    }
}

struct ServerLinkMark: View {
    let phase: ServerLink.Phase

    var body: some View {
        ZStack {
            switch phase {
            case .connecting:
                ProgressView()
                    .controlSize(.small)
                    .tint(.white)
            case .online:
                Circle()
                    .fill(Color(red: 0.30, green: 0.82, blue: 0.46))
                    .frame(width: 8, height: 8)
            case .offline:
                Circle()
                    .fill(Color.red.opacity(0.92))
                    .frame(width: 8, height: 8)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        switch phase {
        case .connecting:
            return "Подключение к серверу"
        case .online:
            return "Связь с сервером есть"
        case .offline:
            return "Нет связи с сервером"
        }
    }
}
