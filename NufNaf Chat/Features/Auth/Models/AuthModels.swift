//
//  AuthModels.swift
//  myclearprojectIOS
//
//  Created by GitHub Copilot on 24.03.2026.
//

import Foundation

struct APIErrorEnvelope: Decodable {
    let error: APIErrorPayload
}

struct APIErrorPayload: Decodable {
    let code: String
    let message: String
}

// Настройки прав пользователя на конкретном складе (per-warehouse).
struct EstablishmentPermission: Codable, Equatable {
    let establishmentID: Int
    let viewScope: String
    let canCreate: Bool
    let editScope: String
    let deleteScope: String

    enum CodingKeys: String, CodingKey {
        case establishmentID = "establishment_id"
        case viewScope = "view_scope"
        case canCreate = "can_create"
        case editScope = "edit_scope"
        case deleteScope = "delete_scope"
    }
}

struct AuthUser: Codable, Equatable {
    let userID: Int
    let userLogin: String
    let userAdmin: Bool
    let userActive: Bool
    let userFirstName: String
    let userSecondName: String
    let userProfilePhoto: String?
    let userAge: Int
    let userAddress: String
    let userVerifiedUserID: Int?
    let userCreatedAt: String?
    // Права по складам: по строке настроек на каждый склад-членство.
    let userEstablishmentRoles: [EstablishmentPermission]?
    // Разрешённые разделы меню (ось A). nil = все операционные разделы.
    let userSections: [String]?
    // Какие пуши присылать. nil или отсутствие ключа = включено.
    // Без значения по умолчанию: Swift иначе не читает и не пишет это поле.
    let userPushPreferences: [String: Bool]?
    // Какие экраны и разделы СРМ оставить в меню. Та же семантика, что у пушей.
    let userScreenPreferences: [String: Bool]?

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case userLogin = "user_login"
        case userAdmin = "user_admin"
        case userActive = "user_active"
        case userFirstName = "user_first_name"
        case userSecondName = "user_second_name"
        case userProfilePhoto = "user_profile_photo"
        case userAge = "user_age"
        case userAddress = "user_address"
        case userVerifiedUserID = "user_verified_user_id"
        case userCreatedAt = "user_created_at"
        case userEstablishmentRoles = "user_establishment_roles"
        case userSections = "user_sections"
        case userPushPreferences = "user_push_preferences"
        case userScreenPreferences = "user_screen_preferences"
    }
}

struct LoginRequest: Encodable {
    let userLogin: String
    let userPassword: String

    enum CodingKeys: String, CodingKey {
        case userLogin = "user_login"
        case userPassword = "user_password"
    }
}

struct RegisterRequest: Encodable {
    let userLogin: String
    let userPassword: String
    let userFirstName: String
    let userSecondName: String

    enum CodingKeys: String, CodingKey {
        case userLogin = "user_login"
        case userPassword = "user_password"
        case userFirstName = "user_first_name"
        case userSecondName = "user_second_name"
    }
}

struct RefreshTokenRequest: Encodable {
    let refreshToken: String

    enum CodingKeys: String, CodingKey {
        case refreshToken = "refresh_token"
    }
}

struct AuthResponse: Decodable {
    let token: String
    let accessToken: String
    let accessExpiresAt: String?
    let refreshToken: String
    let refreshExpiresAt: String?
    let user: AuthUser

    enum CodingKeys: String, CodingKey {
        case token
        case accessToken = "access_token"
        case accessExpiresAt = "access_expires_at"
        case refreshToken = "refresh_token"
        case refreshExpiresAt = "refresh_expires_at"
        case user
    }
}

struct RegisterResponse: Decodable {
    let message: String
    let user: AuthUser
}

struct AuthMeResponse: Decodable {
    let user: AuthUser
}

struct StoredSession: Codable {
    let accessToken: String
    let refreshToken: String
    let user: AuthUser
    // Срок жизни токенов (для проактивного рефреша). Optional — старые сохранённые
    // сессии без этих полей декодируются с nil.
    var accessExpiresAt: Date?
    var refreshExpiresAt: Date?
}

enum SessionScreenState: Equatable {
    case loading
    case login
    case authenticated(AuthUser)
    case awaitingApproval(AuthUser)
}

enum AuthServiceError: LocalizedError {
    case invalidResponse
    case backend(statusCode: Int, message: String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Некорректный ответ сервера"
        case let .backend(_, message):
            return message
        case let .transport(message):
            return message
        }
    }
}
