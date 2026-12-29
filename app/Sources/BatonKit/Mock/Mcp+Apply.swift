extension Mcp {
    /// What the real core would do, for previews and tests. Signing in always works.
    public mutating func apply(_ change: McpChange) throws {
        func index(_ id: String) throws -> Int {
            guard let found = profiles.firstIndex(where: { $0.id == id }) else { throw CoreError("There is no such profile") }
            return found
        }
        func edit(_ name: String, _ body: (inout Server) -> Void) {
            for p in profiles.indices {
                for s in profiles[p].servers.indices where profiles[p].servers[s].name == name { body(&profiles[p].servers[s]) }
            }
        }
        switch change {
        case .addProfile(let name):
            if profiles.contains(where: { $0.name == name }) { throw CoreError("This name is taken") }
            profiles.append(Profile(id: "p\(profiles.count + 1)-\(name.count)", name: name))
        case .renameProfile(let id, let name):
            if profiles.contains(where: { $0.name == name && $0.id != id }) { throw CoreError("This name is taken") }
            profiles[try index(id)].name = name
        case .removeProfile(let id):
            profiles.remove(at: try index(id))
            projects.removeAll { $0.profile == id }
        case .addServer(let profile, let service, let name, let url, let account):
            let place = try index(profile)
            let base = name.isEmpty ? service : name
            profiles[place].servers.append(Server(name: "\(base)-\(profiles[place].id)-\(profiles[place].servers.count)", service: service, url: url, account: account))
        case .signIn(let name), .check(let name): edit(name) { $0.state = "ok" }
        case .removeServer(let name): for p in profiles.indices { profiles[p].servers.removeAll { $0.name == name } }
        case .setProject(let path, let profile):
            projects.removeAll { $0.path == path }
            projects.append(Project(path: path, profile: profiles[try index(profile)].id))
        case .clearProject(let path): projects.removeAll { $0.path == path }
        case .share(let name, let on): for i in everywhere.indices where everywhere[i].name == name { everywhere[i].shared = on }
        case .connectors(let on): connectors = on
        }
    }
}
