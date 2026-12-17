import Foundation
import CryptoKit

struct FileEntry {
    let url: URL
    let size: Int64
    let modified: Date
    let identity: String
}

struct ScanResult {
    var files: [FileEntry] = []
    var duplicates: [[FileEntry]] = []
    var folders: [(URL, Int64)] = []
    var warnings = 0
}

final class ScanToken {
    private let lock = NSLock()
    private var stopped = false
    func cancel() { lock.lock(); stopped = true; lock.unlock() }
    var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
}

enum Scanner {
    static func digest(_ url: URL, token: ScanToken) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hash = SHA256()
        while !token.cancelled {
            let data = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if data.isEmpty { return hash.finalize().map { String(format: "%02x", $0) }.joined() }
            hash.update(data: data)
        }
        throw CocoaError(.userCancelled)
    }

    static func scan(_ root: URL, token: ScanToken, progress: @escaping (Int) -> Void) -> ScanResult {
        var result = ScanResult()
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey, .fileResourceIdentifierKey, .isPackageKey]
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles, .skipsPackageDescendants], errorHandler: { _, _ in true }) else {
            result.warnings += 1; return result
        }
        var folderSizes: [URL: Int64] = [:]
        let base = root.standardizedFileURL.path
        for case let url as URL in enumerator {
            if token.cancelled { return result }
            guard let values = try? url.resourceValues(forKeys: keys) else { result.warnings += 1; continue }
            if values.isSymbolicLink == true { enumerator.skipDescendants(); continue }
            guard values.isRegularFile == true else { continue }
            let size = Int64(values.fileSize ?? 0)
            let identity = values.fileResourceIdentifier.map { String(describing: $0) } ?? url.path
            result.files.append(FileEntry(url: url, size: size, modified: values.contentModificationDate ?? .distantPast, identity: identity))
            let relative = String(url.standardizedFileURL.path.dropFirst(base.count)).split(separator: "/")
            if relative.count > 1 {
                let folder = root.appendingPathComponent(String(relative[0]), isDirectory: true)
                folderSizes[folder, default: 0] += size
            }
            if result.files.count % 500 == 0 { progress(result.files.count) }
        }
        result.folders = folderSizes.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
        let bySize = Dictionary(grouping: result.files.filter { $0.size > 0 }, by: \.size)
        for group in bySize.values where group.count > 1 {
            if token.cancelled { break }
            var hashes: [String: [FileEntry]] = [:]
            for file in group {
                if token.cancelled { break }
                do { hashes[try digest(file.url, token: token), default: []].append(file) }
                catch { result.warnings += 1 }
            }
            for matches in hashes.values where Set(matches.map(\.identity)).count > 1 {
                result.duplicates.append(matches.sorted { $0.url.path < $1.url.path })
            }
        }
        result.files.sort { $0.size > $1.size }
        result.duplicates.sort { ($0.first?.size ?? 0) > ($1.first?.size ?? 0) }
        return result
    }

    // Recheck the file and a surviving copy immediately before moving duplicates.
    static func canTrashDuplicate(_ file: FileEntry, group: [FileEntry], selected: Set<URL>) -> Bool {
        guard let hash = try? digest(file.url, token: ScanToken()) else { return false }
        return group.contains { other in
            other.identity != file.identity && !selected.contains(other.url) &&
            (try? digest(other.url, token: ScanToken())) == hash
        }
    }
}
