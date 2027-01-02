import Foundation

nonisolated struct ResolvedFolderBookmark: Sendable {
    let url: URL
    let isSecurityScoped: Bool
}

nonisolated enum LibraryBookmarkStore {
    static func saveFolder(_ url: URL, pathKey: String, bookmarkKey: String) {
        UserDefaults.standard.set(url.path, forKey: pathKey)
        if let bookmark = try? url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
        } else if let bookmark = try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
        }
    }

    static func clearFolder(pathKey: String, bookmarkKey: String) {
        UserDefaults.standard.removeObject(forKey: pathKey)
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
    }

    static func resolveFolder(pathKey: String, bookmarkKey: String) -> ResolvedFolderBookmark? {
        if let data = UserDefaults.standard.data(forKey: bookmarkKey) {
            var isStale = false
            if let url = try? URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                if isStale {
                    saveFolder(url, pathKey: pathKey, bookmarkKey: bookmarkKey)
                }
                return ResolvedFolderBookmark(url: url, isSecurityScoped: true)
            }
            if let url = try? URL(
                resolvingBookmarkData: data,
                options: [],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                return ResolvedFolderBookmark(url: url, isSecurityScoped: false)
            }
        }

        let path = (UserDefaults.standard.string(forKey: pathKey) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else { return nil }
        return ResolvedFolderBookmark(url: URL(fileURLWithPath: path), isSecurityScoped: false)
    }

    static func withAccessedFolder<T>(
        _ resolved: ResolvedFolderBookmark,
        _ body: (URL) throws -> T
    ) rethrows -> T {
        let accessing = resolved.isSecurityScoped ? resolved.url.startAccessingSecurityScopedResource() : false
        defer { if accessing { resolved.url.stopAccessingSecurityScopedResource() } }
        return try body(resolved.url)
    }
}
