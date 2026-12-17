import Foundation

@main struct ScannerTests {
    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sub = root.appendingPathComponent("folder")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        let a = root.appendingPathComponent("a.txt"), b = sub.appendingPathComponent("b.txt"), c = root.appendingPathComponent("c.txt")
        try Data("same".utf8).write(to: a); try Data("same".utf8).write(to: b); try Data("diff".utf8).write(to: c)
        let link = root.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: a)
        let result = Scanner.scan(root, token: ScanToken()) { _ in }
        precondition(result.files.count == 3)
        precondition(result.duplicates.count == 1 && result.duplicates[0].count == 2)
        precondition(result.folders.first?.1 == 4)
        let group = result.duplicates[0], first = group[0]
        precondition(Scanner.canTrashDuplicate(first, group: group, selected: [first.url]))
        precondition(!Scanner.canTrashDuplicate(first, group: group, selected: Set(group.map(\.url))))
        try Data("changed".utf8).write(to: group[1].url)
        precondition(!Scanner.canTrashDuplicate(first, group: group, selected: [first.url]))
        let token = ScanToken(); token.cancel()
        precondition(Scanner.scan(root, token: token) { _ in }.files.isEmpty)
        print("Passed scan, duplicate, symlink, folder size, revalidation and cancellation checks")
    }
}
