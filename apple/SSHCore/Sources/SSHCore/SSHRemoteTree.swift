import Citadel

/// What deleting needs from a server. Types come from a folder's listing and never from asking about a path: that question follows a link, so a link to a folder comes back as the folder.
protocol SSHRemoteTree {
    func entries(in folder: String) async throws -> [SSHRemoteEntry]
    func removeFile(at path: String) async throws
    func removeEmptyFolder(at path: String) async throws
}

struct SSHRemoteEntry: Equatable {
    let name: String
    /// False for a link, whatever it points at.
    let isFolder: Bool
}

struct SFTPRemoteTree: SSHRemoteTree {
    let client: SFTPClient

    func entries(in folder: String) async throws -> [SSHRemoteEntry] {
        try await client.listDirectory(atPath: folder).flatMap(\.components).map { component in
            SSHRemoteEntry(
                name: component.filename,
                isFolder: (component.attributes.permissions ?? 0) & 0o170_000 == 0o040_000
            )
        }
    }

    func removeFile(at path: String) async throws {
        try await client.remove(at: path)
    }

    func removeEmptyFolder(at path: String) async throws {
        try await client.rmdir(at: path)
    }
}
