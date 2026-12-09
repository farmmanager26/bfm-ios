import Foundation

/// Android: RegistrationMode / RegistrationProfileStore (the choice made at registration,
/// kept until the first sign-in creates or joins the farm).
enum RegistrationMode: String {
    case privateProfile = "PRIVATE"
    case company = "COMPANY"
    case invited = "INVITED"
}

struct PendingRegistration {
    let mode: RegistrationMode
    let farmName: String
    let joinCode: String
}

enum RegistrationProfileStore {
    private static func key(_ email: String, _ suffix: String) -> String {
        "bfm.pending." + email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() + ":" + suffix
    }

    static func save(email: String, mode: RegistrationMode, farmName: String, joinCode: String) {
        let d = UserDefaults.standard
        d.set(mode.rawValue, forKey: key(email, "mode"))
        d.set(farmName.trimmingCharacters(in: .whitespacesAndNewlines), forKey: key(email, "farm_name"))
        d.set(joinCode.trimmingCharacters(in: .whitespacesAndNewlines), forKey: key(email, "join_code"))
    }

    static func load(email: String) -> PendingRegistration? {
        let d = UserDefaults.standard
        guard let raw = d.string(forKey: key(email, "mode")), let mode = RegistrationMode(rawValue: raw) else { return nil }
        return PendingRegistration(
            mode: mode,
            farmName: d.string(forKey: key(email, "farm_name")) ?? "",
            joinCode: d.string(forKey: key(email, "join_code")) ?? ""
        )
    }
}

/// GET /api/v1/public/workspaces/join/{joinCode}
struct PublicFarm: Decodable {
    let workspaceId: String
    let workspaceName: String
    let joinCode: String

    enum CodingKeys: String, CodingKey { case workspaceId, workspaceName, joinCode }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        workspaceId = c.str(.workspaceId)
        workspaceName = c.str(.workspaceName)
        joinCode = c.str(.joinCode)
    }
}
