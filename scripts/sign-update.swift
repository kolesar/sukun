#!/usr/bin/env swift
import CryptoKit
import Foundation

/// Signs a lowercase 64-character hex SHA-256 digest with a Base64 Ed25519 private key read from stdin.
///
/// Usage:
///   printf '%s' "$SUKUN_ED25519_PRIVATE_KEY" | swift scripts/sign-update.swift "<sha256-hex>"
guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: printf '%s' \"$KEY\" | swift scripts/sign-update.swift <sha256-hex>\n", stderr)
    exit(2)
}

let sha256Hex = CommandLine.arguments[1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
guard sha256Hex.count == 64 else {
    fputs("Error: Expected 64-character hex SHA-256 digest, got \(sha256Hex.count) chars.\n", stderr)
    exit(2)
}

let stdinData = FileHandle.standardInput.readDataToEndOfFile()
guard let keyBase64 = String(data: stdinData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
      !keyBase64.isEmpty,
      let keyRaw = Data(base64Encoded: keyBase64),
      let privateKey = try? Curve25519.Signing.PrivateKey(rawRepresentation: keyRaw) else {
    fputs("Error: Invalid Base64 Ed25519 private key on stdin.\n", stderr)
    exit(1)
}

do {
    let signature = try privateKey.signature(for: Data(sha256Hex.utf8))
    print(signature.base64EncodedString())
} catch {
    fputs("Error signing digest: \(error)\n", stderr)
    exit(1)
}
