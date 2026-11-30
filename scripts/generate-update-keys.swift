#!/usr/bin/env swift
import CryptoKit
import Foundation

/// Generates a fresh Ed25519 (Curve25519) signing keypair for Sukun software updates.
///
/// Usage:
///   swift scripts/generate-update-keys.swift
///
/// - Put the PUBLIC key into `Info.plist` under `<key>SukunUpdatePublicEDKey</key>`.
/// - Store the PRIVATE key ONLY in your GitHub Actions repository secret `SUKUN_ED25519_PRIVATE_KEY`
///   (and keep a secure offline backup). NEVER commit the private key to Git!
let privateKey = Curve25519.Signing.PrivateKey()
let publicKey = privateKey.publicKey

let privateBase64 = privateKey.rawRepresentation.base64EncodedString()
let publicBase64 = publicKey.rawRepresentation.base64EncodedString()

print("""
=== Sukun Ed25519 Update Signing Keypair ===

PUBLIC KEY (add to Info.plist under key `SukunUpdatePublicEDKey`):
\(publicBase64)

PRIVATE KEY (save ONLY in GitHub Actions secret `SUKUN_ED25519_PRIVATE_KEY` — NEVER commit):
\(privateBase64)
""")
