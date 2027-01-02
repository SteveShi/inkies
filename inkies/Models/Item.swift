//
//  Item.swift
//  inkies
//
//  Created by 石屿 on 2026/1/12.
//

import CryptoKit
import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    var title: String
    var content: String

    var uuid: UUID = UUID()
    var createdAt: Date = Date()
    var contentHash: String = ""

    init(
        timestamp: Date = Date(),
        title: String = "Untitled",
        content: String = "",
        uuid: UUID = UUID(),
        createdAt: Date? = nil
    ) {
        self.timestamp = timestamp
        self.title = title
        self.content = content
        self.uuid = uuid
        self.createdAt = createdAt ?? timestamp
        self.contentHash = Self.computeContentHash(title: title, content: content)
    }

    nonisolated static func computeContentHash(title: String, content: String) -> String {
        let data = Data((title + "\u{0}" + content).utf8)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    func refreshMetadata(now: Date = Date()) {
        timestamp = now
        if createdAt > timestamp {
            createdAt = timestamp
        }
        contentHash = Self.computeContentHash(title: title, content: content)
    }

    @discardableResult
    func ensureMetadataBackfilled() -> Bool {
        var didChange = false
        if createdAt > timestamp {
            createdAt = timestamp
            didChange = true
        }
        if contentHash.isEmpty {
            contentHash = Self.computeContentHash(title: title, content: content)
            didChange = true
        }
        return didChange
    }
}
