// The bits of a QR code and the Reed-Solomon codes that repair them.

struct BitBuffer {
    var values: [Bool] = []

    mutating func append(_ value: Int, count: Int) {
        for position in stride(from: count - 1, through: 0, by: -1) {
            values.append(value >> position & 1 != 0)
        }
    }

    var bytes: [UInt8] {
        stride(from: 0, to: values.count, by: 8)
            .map { start in
                values[start..<start + 8].reduce(UInt8(0)) { $0 << 1 | ($1 ? 1 : 0) }
            }
    }
}

/// Reed-Solomon over the QR code's field, GF(256) with the polynomial 0x11D.
enum ReedSolomon {
    static func multiply(_ a: UInt8, _ b: UInt8) -> UInt8 {
        var product = 0
        for position in stride(from: 7, through: 0, by: -1) {
            product = (product << 1) ^ ((product >> 7) * 0x11D)
            product ^= Int(b >> position & 1) * Int(a)
        }
        return UInt8(product)
    }

    static func divisor(degree: Int) -> [UInt8] {
        var result = [UInt8](repeating: 0, count: degree - 1) + [1]
        var root: UInt8 = 1
        for _ in 0..<degree {
            for position in 0..<degree {
                result[position] = multiply(result[position], root)
                if position + 1 < degree { result[position] ^= result[position + 1] }
            }
            root = multiply(root, 2)
        }
        return result
    }

    static func remainder(_ data: [UInt8], divisor: [UInt8]) -> [UInt8] {
        var result = [UInt8](repeating: 0, count: divisor.count)
        for byte in data {
            let factor = byte ^ result.removeFirst()
            result.append(0)
            for position in divisor.indices {
                result[position] ^= multiply(divisor[position], factor)
            }
        }
        return result
    }
}
