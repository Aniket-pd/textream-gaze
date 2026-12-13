import Foundation
import CryptoKit

// Verify against the public key that ships in the app. No Keychain access.
let args = CommandLine.arguments
guard args.count == 6, let key = Data(base64Encoded: args[1]),
      let archiveSignature = Data(base64Encoded: args[2]),
      let feedSignature = Data(base64Encoded: args[3]) else { exit(1) }
let publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: key)
let archive = try Data(contentsOf: URL(fileURLWithPath: args[4]))
let feed = try Data(contentsOf: URL(fileURLWithPath: args[5]))
guard let marker = feed.range(of: Data("<!-- sparkle-signatures:".utf8), options: .backwards),
      publicKey.isValidSignature(feedSignature, for: feed.prefix(marker.lowerBound)),
      publicKey.isValidSignature(archiveSignature, for: archive) else {
    print("Invalid Sparkle signature")
    exit(1)
}
print("Verified signed feed and disk image")
