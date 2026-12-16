import Foundation
import Compression

/// Just enough ZIP to unpack an IPA: stored and deflated entries, directories, symlinks, POSIX modes.
enum ZipReader {
    enum Failure: LocalizedError {
        case notZip, corrupt(String), unsupported(String)
        var errorDescription: String? {
            switch self {
            case .notZip: return "The download isn’t a valid IPA."
            case .corrupt(let name): return "The download is damaged (\(name))."
            case .unsupported(let name): return "The IPA uses a compression TagLens can’t read (\(name))."
            }
        }
    }

    static func extract(_ data: Data, to destination: URL) throws {
        let bytes = [UInt8](data)
        let fm = FileManager.default
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)

        guard let eocd = findEndOfCentralDirectory(bytes) else { throw Failure.notZip }
        let count = Int(u16(bytes, eocd + 10))
        var p = Int(u32(bytes, eocd + 16))

        for _ in 0..<count {
            guard p + 46 <= bytes.count, u32(bytes, p) == 0x0201_4b50 else { throw Failure.notZip }
            let method = u16(bytes, p + 10)
            let compressedSize = Int(u32(bytes, p + 20))
            let size = Int(u32(bytes, p + 24))
            let nameLength = Int(u16(bytes, p + 28))
            let extraLength = Int(u16(bytes, p + 30))
            let commentLength = Int(u16(bytes, p + 32))
            let attributes = u32(bytes, p + 38)
            let localOffset = Int(u32(bytes, p + 42))
            guard p + 46 + nameLength <= bytes.count else { throw Failure.notZip }
            let name = String(decoding: bytes[(p + 46)..<(p + 46 + nameLength)], as: UTF8.self)
            p += 46 + nameLength + extraLength + commentLength

            // Never write outside the destination.
            let parts = name.split(separator: "/")
            if name.hasPrefix("/") || parts.contains("..") { throw Failure.corrupt(name) }
            let target = destination.appendingPathComponent(name)

            if name.hasSuffix("/") {
                try fm.createDirectory(at: target, withIntermediateDirectories: true)
                continue
            }

            guard localOffset + 30 <= bytes.count, u32(bytes, localOffset) == 0x0403_4b50 else { throw Failure.corrupt(name) }
            let start = localOffset + 30 + Int(u16(bytes, localOffset + 26)) + Int(u16(bytes, localOffset + 28))
            guard start + compressedSize <= bytes.count else { throw Failure.corrupt(name) }

            let content: [UInt8]
            switch method {
            case 0:
                content = Array(bytes[start..<(start + compressedSize)])
            case 8:
                content = try inflate(bytes, start: start, count: compressedSize, expected: size, name: name)
            default:
                throw Failure.unsupported(name)
            }

            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            let mode = (attributes >> 16) & 0o177777
            if mode & 0o170000 == 0o120000 {
                let link = String(decoding: content, as: UTF8.self)
                try? fm.removeItem(at: target)
                try fm.createSymbolicLink(atPath: target.path, withDestinationPath: link)
                continue
            }
            try Data(content).write(to: target)
            if mode & 0o777 != 0 {
                try fm.setAttributes([.posixPermissions: NSNumber(value: Int(mode & 0o777))], ofItemAtPath: target.path)
            }
        }
    }

    private static func inflate(_ bytes: [UInt8], start: Int, count: Int, expected: Int, name: String) throws -> [UInt8] {
        if expected == 0 { return [] }
        var output = [UInt8](repeating: 0, count: expected)
        let written = bytes.withUnsafeBufferPointer { source in
            output.withUnsafeMutableBufferPointer { destination in
                // COMPRESSION_ZLIB is raw DEFLATE, which is what ZIP stores.
                compression_decode_buffer(destination.baseAddress!, expected,
                                          source.baseAddress! + start, count,
                                          nil, COMPRESSION_ZLIB)
            }
        }
        guard written == expected else { throw Failure.corrupt(name) }
        return output
    }

    private static func findEndOfCentralDirectory(_ bytes: [UInt8]) -> Int? {
        guard bytes.count >= 22 else { return nil }
        let lowest = max(0, bytes.count - 22 - 65_535)
        var i = bytes.count - 22
        while i >= lowest {
            if u32(bytes, i) == 0x0605_4b50 { return i }
            i -= 1
        }
        return nil
    }

    private static func u16(_ b: [UInt8], _ i: Int) -> UInt16 {
        UInt16(b[i]) | UInt16(b[i + 1]) << 8
    }

    private static func u32(_ b: [UInt8], _ i: Int) -> UInt32 {
        UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24
    }
}
