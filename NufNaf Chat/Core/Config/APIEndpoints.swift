//
//  APIEndpoints.swift
//  NufNaf Chat
//
//  Основной и резервный адрес бэкенда. Все запросы идут на текущий адрес; если он не
//  отвечает (домен не находится, нет соединения, TLS, тайм-аут, 502/503/504 от прокси),
//  приложение переключается на второй и повторяет запрос там, где это безопасно.
//  На резервном живём, пока основной не поднимется: раз в 5 минут проверяем его
//  `/health/live` в фоне и возвращаемся.
//
//  Адреса — из Info.plist: API_BASE_URL (основной) и API_FALLBACK_BASE_URL (резерв).
//  Сейчас оба домена смотрят на один сервер; резерв даёт возможность поднять запасной
//  бэкенд на втором домене, ничего не меняя в приложении.
//

import Foundation

final class APIEndpoints: @unchecked Sendable {
    static let shared = APIEndpoints()

    /// Адреса по приоритету: [основной, резерв?].
    let bases: [URL]

    private let lock = NSLock()
    private var currentIndex = 0
    private var lastPrimaryProbe = Date.distantPast
    private var isProbing = false
    private static let primaryProbeInterval: TimeInterval = 300

    init(bases: [URL]) {
        self.bases = bases
    }

    private convenience init() {
        let primary = Self.plistURL("API_BASE_URL") ?? URL(string: "https://chat.nufnaf.ru/api/v1")!
        var bases = [primary]
        // Резерв — только для боевого https-адреса: в Debug (схема Local) основной адрес
        // подменён на локальный бэкенд, и уходить с него на прод нельзя.
        if primary.scheme == "https",
           let fallback = Self.plistURL("API_FALLBACK_BASE_URL"),
           fallback.host != primary.host {
            bases.append(fallback)
        }
        self.init(bases: bases)
    }

    private static func plistURL(_ key: String) -> URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme != nil else { return nil }
        return url
    }

    /// Текущий адрес API. На резервном — заодно изредка проверяет, не ожил ли основной.
    var current: URL {
        lock.lock()
        let index = currentIndex
        let shouldProbe = index != 0 && !isProbing && Date().timeIntervalSince(lastPrimaryProbe) > Self.primaryProbeInterval
        if shouldProbe {
            isProbing = true
            lastPrimaryProbe = Date()
        }
        lock.unlock()
        if shouldProbe {
            Task.detached { [weak self] in await self?.probePrimary() }
        }
        return bases[index]
    }

    /// Запрос, собранный под любой адрес, — на конкретный адрес (схема, хост, порт).
    func request(_ request: URLRequest, on base: URL) -> URLRequest {
        guard let url = request.url,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let baseComponents = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return request
        }
        components.scheme = baseComponents.scheme
        components.host = baseComponents.host
        components.port = baseComponents.port
        var rebased = request
        rebased.url = components.url ?? url
        return rebased
    }

    /// `base` не отвечает — переключиться на следующий адрес. Возвращает адрес для повтора
    /// или nil, если запасного нет. Если другой запрос уже переключил адрес, просто
    /// возвращает текущий — без второго переключения.
    func failover(from base: URL) -> URL? {
        guard bases.count > 1 else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if bases[currentIndex] != base {
            return bases[currentIndex]
        }
        currentIndex = (currentIndex + 1) % bases.count
        if currentIndex != 0 {
            // Только что ушли с основного — проверять его начнём не сразу.
            lastPrimaryProbe = Date()
        }
        return bases[currentIndex]
    }

    private func probePrimary() async {
        defer { lock.withLock { isProbing = false } }
        var probe = URLRequest(url: bases[0].appending(path: "health").appending(path: "live"))
        probe.timeoutInterval = 5
        guard let (_, response) = try? await URLSession.shared.data(for: probe),
              let http = response as? HTTPURLResponse,
              (200 ..< 300).contains(http.statusCode) else { return }
        lock.withLock { currentIndex = 0 }
    }

    // MARK: - Выполнение запроса с переключением

    /// Выполнить запрос на текущем адресе; при недоступности — переключиться и повторить.
    ///
    /// Повтор (и на том же адресе после обрыва, и на запасном) — только когда он не может
    /// задвоить запись: запрос не дошёл до сервера (адрес не нашёлся, соединение не
    /// установилось) или запрос сам по себе безопасен для повтора (`safeToRetry`: GET, PUT,
    /// DELETE или POST с Idempotency-Key). Иначе адрес всё равно переключается — следующий
    /// запрос пойдёт уже на рабочий, — а ошибка уходит пользователю.
    func perform(_ request: URLRequest, session: URLSession, safeToRetry: Bool) async throws -> (Data, URLResponse) {
        let base = current
        do {
            let (data, response) = try await sendWithTransientRetry(self.request(request, on: base), session: session, safeToRetry: safeToRetry)
            if let http = response as? HTTPURLResponse, Self.isGatewayFailure(http.statusCode),
               let next = failover(from: base), next != base, safeToRetry {
                return try await session.data(for: self.request(request, on: next))
            }
            return (data, response)
        } catch {
            guard Self.isUnreachable(error), let next = failover(from: base), next != base,
                  safeToRetry || Self.neverReachedServer(error) else {
                throw error
            }
            return try await session.data(for: self.request(request, on: next))
        }
    }

    /// Протухшее keep-alive соединение (телефон спал, сменилась сеть) часто роняет ПЕРВЫЙ
    /// запрос, хотя сервер доступен. Один повтор на том же адресе — до переключения.
    private func sendWithTransientRetry(_ request: URLRequest, session: URLSession, safeToRetry: Bool) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch {
            guard Self.isTransient(error), safeToRetry || Self.neverReachedServer(error) else { throw error }
            return try await session.data(for: request)
        }
    }

    private static func isTransient(_ error: Error) -> Bool {
        guard let code = (error as? URLError)?.code else { return false }
        return [.networkConnectionLost, .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed].contains(code)
    }

    /// Адрес недоступен: стоит попробовать второй. «Нет интернета» сюда не входит —
    /// там не поможет никакой адрес.
    private static func isUnreachable(_ error: Error) -> Bool {
        guard let code = (error as? URLError)?.code else { return false }
        return [
            .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost, .timedOut, .networkConnectionLost,
            .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
            .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot,
        ].contains(code)
    }

    /// Запрос гарантированно не дошёл до сервера — повторять можно даже POST.
    private static func neverReachedServer(_ error: Error) -> Bool {
        guard let code = (error as? URLError)?.code else { return false }
        return [
            .cannotFindHost, .dnsLookupFailed, .cannotConnectToHost, .secureConnectionFailed,
            .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid,
            .serverCertificateHasUnknownRoot,
        ].contains(code)
    }

    /// Прокси жив, а бэкенд за ним — нет.
    private static func isGatewayFailure(_ statusCode: Int) -> Bool {
        [502, 503, 504].contains(statusCode)
    }

    /// Можно ли повторить запрос, не рискуя задвоить запись.
    static func isSafeToRetry(_ request: URLRequest) -> Bool {
        switch (request.httpMethod ?? "GET").uppercased() {
        case "GET", "HEAD", "PUT", "DELETE", "OPTIONS":
            return true
        default:
            return request.value(forHTTPHeaderField: "Idempotency-Key") != nil
        }
    }
}
