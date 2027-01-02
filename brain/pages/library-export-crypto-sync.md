---
id: library-export-crypto-sync
title: "Adopt unified encrypted envelope, plain .ink folder export, rolling backups, and folder-based per-document sync"
category: decision
status: active
tags: [storage, crypto, sync, backup, export]
created: "2027-01-02T17:46:47"
updated: "2027-01-02T17:46:47"
---

<!-- compiled_truth -->
## Decision

Implement Inkies library portability, encryption, backup, and multi-Mac sync on a single shared data contract and encryption envelope:

1. **Encryption Boundary (Archive / Backup / Sync E2E only)**:
   - Local SwiftData (`inkies.sqlite`) remains unencrypted on disk (relying on macOS FileVault) to preserve `@Query`, instant search, and zero runtime overhead.
   - Exported vaults (`.inkiesvault`), optional encrypted backups, and encrypted sync files use zero-dependency Apple native cryptography: `CryptoKit` AES-256-GCM (`AEAD`) + `CommonCrypto` PBKDF2-HMAC-SHA256 (`>= 600,000` iterations, random 32-byte salt, 12-byte nonce, versioned binary header). Passphrases are never written to disk in plaintext; optional macOS Keychain storage (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`) enables hands-free auto-backup and folder sync.
2. **Dual Library Export & Import Formats**:
   - **Open plain folder**: `<sanitized-title>.ink` files + `manifest.json` (UUID, title, timestamps, filename map) for zero lock-in, Git friendliness, and direct `INCLUDE` compatibility.
   - **Portable single-file archive**: `.inkiesbackup` (LZFSE/Zlib-compressed versioned JSON) and `.inkiesvault` (AES-256-GCM encrypted envelope).
   - **Import semantics**: Never silently overwrite; support UUID-based smart merge (conflict copies named `Title (Imported)`) and replace-all (which forces a pre-replace local safety snapshot first).
3. **Rolling Local Backups + Folder-Based Per-Document Atomic Sync**:
   - **Backup**: Rolling deduplicated snapshots (SHA-256 content digest check) stored in default `Application Support/inkies/Backups/` or user-selected folder via Security-Scoped Bookmark, with retention pruning and single-doc/full-library restore.
   - **Sync**: Folder-based per-document atomic sync (`meta.json`, `docs/<uuid>.inkdoc` or `.inkenc`, `tombstones/<uuid>.json`) using `NSFileCoordinator`, atomic temp-replace writes, `FSEvents` watching, and iCloud Drive `.icloud` placeholder download checks. Compatible with iCloud Drive, Dropbox, OneDrive, Syncthing, and mounted NAS folders.

## Why Not Alternatives

- **CloudKit / SwiftData iCloud**: Blocked by current distribution pipeline (`.github/workflows/release.yml` builds with `ENABLE_APP_SANDBOX: NO` and ad-hoc `codesign --sign -`, without Apple Developer ID + embedded Provisioning Profile; restricted iCloud entitlements trigger AMFI launch crash).
- **Direct `.sqlite` copy/sync**: WAL mode makes raw copies corrupt-prone across cloud drives and locks backups to internal SwiftData CoreData schemas.
- **SQLCipher**: Incompatible with SwiftData without rewriting the persistence layer.
- **Local field-level encryption / App Lock**: Deferred; adds memory-decryption search/lock-screen complexity not currently required.

## Schema & Blast Radius

- Additive SwiftData lightweight migration on `Item`: `uuid: UUID`, `createdAt: Date`, `updatedAt: Date` (replacing ad-hoc `timestamp` tracking), `contentHash: String`, plus a `DeletedDocumentTombstone` `@Model` (`uuid`, `deletedAt`).
- All editor/rename mutation paths must update `updatedAt` and `contentHash` (debounced on typing, flushed on save/background).
- New UTIs in `project.yml` / `Info.plist`: `.inkiesbackup` and `.inkiesvault`.


## Timeline

- time: 2027-01-02T17:46:47
  kind: decision
  summary: "Adopt unified encrypted envelope, plain .ink folder export, rolling backups, and folder-based per-document sync"
  source: architecture design session
  affects: [library-export-crypto-sync]

- time: 2027-01-02T17:46:47
  kind: decision
  summary: "Locked in archive/sync E2E encryption, dual export formats, rolling backups, and folder-based per-document sync"
  source: user decision
  affects: [library-export-crypto-sync]
