import Foundation

/// Android: WorkspaceResolution / WorkspaceRepository.resolveAfterLogin
struct PendingInvitation: Decodable, Identifiable {
    let id: String
    let workspaceName: String
    let role: String
    let joinCode: String

    enum CodingKeys: String, CodingKey { case id, workspaceName, role, joinCode }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.str(.id)
        workspaceName = c.str(.workspaceName)
        role = c.str(.role)
        joinCode = c.str(.joinCode)
    }
}

enum WorkspaceResolution {
    case ready
    case chooseInvitation([PendingInvitation])
    /// key of an AL string explaining why no farm could be opened
    case missing(String)
}

extension FarmStore {
    private func activate(_ workspace: Workspace) {
        self.workspace = workspace
        UserDefaults.standard.set(workspace.id, forKey: "bfm.workspace")
        api.useWorkspace(workspace.id)
    }

    func resolveAfterLogin(email: String) async throws -> WorkspaceResolution {
        api.useWorkspace(nil)
        let memberships: [Workspace] = try await api.get("/api/v1/workspaces", includeWorkspace: false)
        let pending = RegistrationProfileStore.load(email: email)
        let invitations: [PendingInvitation] = (try? await api.get("/api/v1/workspace-invitations/pending", includeWorkspace: false)) ?? []

        // Employee onboarding is invitation-first; a stored Farm ID narrows the list.
        if let pending, pending.mode == .invited {
            let code = pending.joinCode.trimmingCharacters(in: .whitespacesAndNewlines)
            let matching = code.isEmpty ? invitations : invitations.filter { $0.joinCode.lowercased() == code.lowercased() }
            if matching.count == 1 {
                try await accept(matching[0])
                return .ready
            }
            if matching.count > 1 { return .chooseInvitation(matching) }
            return .missing("no_invitation_for_email")
        }

        // Recovery for old accounts: a pending invitation is always offered first.
        if !invitations.isEmpty { return .chooseInvitation(invitations) }

        if memberships.count == 1, let only = memberships.first {
            activate(only)
            return .ready
        }
        if memberships.count > 1 { return .missing("multiple_active_workspaces") }

        // First sign-in of a new account: create the farm chosen at registration.
        guard let pending else { return .missing("no_workspace_for_account") }
        let name = pending.farmName.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty { return .missing("farm_name_missing") }

        let body: [String: Any] = [
            "name": name,
            "type": pending.mode == .company ? "ORGANIZATION" : "PERSONAL"
        ]
        let data = try await api.sendJSON("POST", "/api/v1/workspaces/onboarding", body, includeWorkspace: false)
        let created = try JSONDecoder().decode(Workspace.self, from: data)
        activate(created)
        return .ready
    }

    func accept(_ invitation: PendingInvitation) async throws {
        let data = try await api.send("POST", "/api/v1/workspace-invitations/\(invitation.id)/accept", body: nil, includeWorkspace: false)
        let joined = try JSONDecoder().decode(Workspace.self, from: data)
        activate(joined)
    }
}
