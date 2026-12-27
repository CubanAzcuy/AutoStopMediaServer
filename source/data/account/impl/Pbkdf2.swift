// SHA-256 (FIPS 180-4), HMAC (RFC 2104) and PBKDF2 (RFC 8018) in plain Swift, so they are the same on Android, Linux and Apple.

private let sha256BlockBytes = 64

private let sha256Start: [UInt32] = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19]

private let sha256Constants: [UInt32] = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]

private func rotatedRight(_ word: UInt32, _ bits: UInt32) -> UInt32 { (word >> bits) | (word << (32 - bits)) }

/// Takes one 64-byte block, starting at `start` of `bytes`, into `state`.
private func sha256Compress(_ state: inout [UInt32], _ bytes: [UInt8], from start: Int) {
    var schedule = [UInt32](repeating: 0, count: 64)
    for index in 0 ..< 16 {
        let place = start + index * 4
        schedule[index] = UInt32(bytes[place]) << 24 | UInt32(bytes[place + 1]) << 16 | UInt32(bytes[place + 2]) << 8 | UInt32(bytes[place + 3])
    }
    for index in 16 ..< 64 {
        let early = schedule[index - 15], late = schedule[index - 2]
        let first = rotatedRight(early, 7) ^ rotatedRight(early, 18) ^ (early >> 3)
        let second = rotatedRight(late, 17) ^ rotatedRight(late, 19) ^ (late >> 10)
        schedule[index] = schedule[index - 16] &+ first &+ schedule[index - 7] &+ second
    }
    var a = state[0], b = state[1], c = state[2], d = state[3], e = state[4], f = state[5], g = state[6], h = state[7]
    for index in 0 ..< 64 {
        let upperSum = rotatedRight(e, 6) ^ rotatedRight(e, 11) ^ rotatedRight(e, 25)
        let choice = (e & f) ^ (~e & g)
        let first = h &+ upperSum &+ choice &+ sha256Constants[index] &+ schedule[index]
        let lowerSum = rotatedRight(a, 2) ^ rotatedRight(a, 13) ^ rotatedRight(a, 22)
        let majority = (a & b) ^ (a & c) ^ (b & c)
        let second = lowerSum &+ majority
        h = g
        g = f
        f = e
        e = d &+ first
        d = c
        c = b
        b = a
        a = first &+ second
    }
    state[0] &+= a
    state[1] &+= b
    state[2] &+= c
    state[3] &+= d
    state[4] &+= e
    state[5] &+= f
    state[6] &+= g
    state[7] &+= h
}

/// The digest of `message` after `hashedBefore` bytes (whole blocks) already taken into `state`.
private func sha256Finish(_ state: [UInt32], _ message: [UInt8], hashedBefore: Int) -> [UInt8] {
    var state = state
    var padded = message
    padded.append(0x80)
    while padded.count % sha256BlockBytes != sha256BlockBytes - 8 { padded.append(0) }
    let bits = UInt64(hashedBefore + message.count) * 8
    for shift in stride(from: 56, through: 0, by: -8) { padded.append(UInt8(truncatingIfNeeded: bits >> UInt64(shift))) }
    for start in stride(from: 0, to: padded.count, by: sha256BlockBytes) { sha256Compress(&state, padded, from: start) }
    return state.flatMap { word in
        [UInt8(truncatingIfNeeded: word >> 24), UInt8(truncatingIfNeeded: word >> 16), UInt8(truncatingIfNeeded: word >> 8),
         UInt8(truncatingIfNeeded: word)]
    }
}

func sha256(_ message: [UInt8]) -> [UInt8] { sha256Finish(sha256Start, message, hashedBefore: 0) }

/// HMAC-SHA256 with its key already taken in, for many messages under one key.
struct HmacSHA256 {
    private let inner: [UInt32]
    private let outer: [UInt32]

    init(key: [UInt8]) {
        var block = key.count > sha256BlockBytes ? sha256(key) : key
        block += [UInt8](repeating: 0, count: sha256BlockBytes - block.count)
        var innerState = sha256Start
        sha256Compress(&innerState, block.map { $0 ^ 0x36 }, from: 0)
        var outerState = sha256Start
        sha256Compress(&outerState, block.map { $0 ^ 0x5c }, from: 0)
        inner = innerState
        outer = outerState
    }

    func code(_ message: [UInt8]) -> [UInt8] {
        sha256Finish(outer, sha256Finish(inner, message, hashedBefore: sha256BlockBytes), hashedBefore: sha256BlockBytes)
    }
}

func pbkdf2HmacSHA256(password: [UInt8], salt: [UInt8], iterations: Int, keyLength: Int) -> [UInt8] {
    let hmac = HmacSHA256(key: password)
    var key: [UInt8] = []
    var blockNumber: UInt32 = 1
    while key.count < keyLength {
        let number = [UInt8(truncatingIfNeeded: blockNumber >> 24), UInt8(truncatingIfNeeded: blockNumber >> 16),
                      UInt8(truncatingIfNeeded: blockNumber >> 8), UInt8(truncatingIfNeeded: blockNumber)]
        var last = hmac.code(salt + number)
        var block = last
        for _ in 1 ..< max(iterations, 1) {
            last = hmac.code(last)
            for place in block.indices { block[place] ^= last[place] }
        }
        key += block
        blockNumber += 1
    }
    return Array(key.prefix(keyLength))
}
