import Foundation

/// Holds detection-service credential bytes in scrambled form so the secret never appears
/// as a contiguous plaintext string in source or in a trivial binary string dump.
nonisolated enum CredentialMaterial {
    /// Rotating XOR mask — not the secret; only the keystream used to undo the fragments.
    private static let stream: [UInt8] = [0xA7, 0x3C, 0x91, 0x5E, 0x22, 0xF4, 0x0B, 0x6D]

    /// Scrambled slices kept out of order so a linear dump does not recover the token.
    private static let sliceC: [UInt8] = [0x57, 0xBC, 0x20, 0x34, 0xE1, 0x5E]
    private static let sliceA: [UInt8] = [0x91, 0x04, 0xDB, 0x3C, 0x61, 0xB0]
    private static let sliceD: [UInt8] = [0xD8, 0x3C, 0x16, 0x83, 0x36, 0x50]
    private static let sliceB: [UInt8] = [0x53, 0x42, 0xF4, 0x5D, 0xF3, 0x19]

    /// Rebuilds the authorization token only when needed. Result is not cached as a static String.
    static func assemble() -> String {
        let ordered = sliceA + sliceB + sliceC + sliceD
        var plain = [UInt8]()
        plain.reserveCapacity(ordered.count)
        for (index, byte) in ordered.enumerated() {
            plain.append(byte ^ stream[index % stream.count])
        }
        // Scramble the temporary buffer after decoding into a String.
        defer {
            for i in plain.indices { plain[i] = 0 }
        }
        return String(bytes: plain, encoding: .utf8) ?? ""
    }

#if DEBUG
    /// Sanity check used by unit tests — never logs or returns the secret.
    static var assembledByteCount: Int { assemble().utf8.count }
#endif
}
