import AppKit

func sizeText(_ size: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
}

final class App: NSObject, NSApplicationDelegate, NSTableViewDataSource, NSTableViewDelegate {
    var window: NSWindow!
    let table = NSTableView()
    let tabs = NSSegmentedControl()
    let status = NSTextField(labelWithString: "Choose a folder to scan.")
    let path = NSTextField(labelWithString: "No folder selected")
    let trash = NSButton(title: "Move to Trash…", target: nil, action: nil)
    let stop = NSButton(title: "Stop", target: nil, action: nil)
    var token: ScanToken?
    var result = ScanResult()
    var root: URL?
    var rows: [FileEntry] = []
    var folderRows: [(URL, Int64)] = []
    var groupNumbers: [URL: Int] = [:]
    var busy = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 850, height: 590), styleMask: [.titled,.closable,.miniaturizable,.resizable], backing: .buffered, defer: false)
        window.title = "SpaceSweep"; window.minSize = NSSize(width: 650, height: 460)
        let rootView = NSView(); window.contentView = rootView
        let stack = NSStackView(); stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 12; stack.translatesAutoresizingMaskIntoConstraints = false
        rootView.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: rootView.leadingAnchor, constant: 22), stack.trailingAnchor.constraint(equalTo: rootView.trailingAnchor, constant: -22), stack.topAnchor.constraint(equalTo: rootView.topAnchor, constant: 20), stack.bottomAnchor.constraint(equalTo: rootView.bottomAnchor, constant: -20)])
        let title = NSTextField(labelWithString: "SpaceSweep"); title.font = .systemFont(ofSize: 28, weight: .bold); stack.addArrangedSubview(title)
        let subtitle = NSTextField(labelWithString: "Review storage and duplicates safely."); subtitle.textColor = .secondaryLabelColor; stack.addArrangedSubview(subtitle)
        let choose = NSButton(title: "Choose folder…", target: self, action: #selector(chooseFolder))
        let downloads = NSButton(title: "Scan Downloads", target: self, action: #selector(scanDownloads))
        stop.target = self; stop.action = #selector(cancelScan); stop.isEnabled = false
        let top = NSStackView(views: [choose, downloads, stop]); top.spacing = 10; stack.addArrangedSubview(top)
        path.textColor = .secondaryLabelColor; path.lineBreakMode = .byTruncatingMiddle; stack.addArrangedSubview(path)
        tabs.segmentCount = 4
        for (i, label) in ["Large Files", "Duplicates", "Downloads", "Folders"].enumerated() { tabs.setLabel(label, forSegment: i) }
        tabs.selectedSegment = 0; tabs.target = self; tabs.action = #selector(changeTab); tabs.segmentStyle = .rounded
        stack.addArrangedSubview(tabs)
        for (id, label, width) in [("name","Name",200.0),("size","Size",85.0),("detail","Location / group",360.0)] {
            let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier(id)); column.title = label; column.width = width; table.addTableColumn(column)
        }
        table.rowHeight = 24; table.usesAlternatingRowBackgroundColors = true; table.allowsMultipleSelection = true
        table.dataSource = self; table.delegate = self
        let scroll = NSScrollView(); scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.borderType = .bezelBorder
        stack.addArrangedSubview(scroll); scroll.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant: 130).isActive = true
        scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
        trash.target = self; trash.action = #selector(moveToTrash); trash.isEnabled = false
        let reveal = NSButton(title: "Reveal in Finder", target: self, action: #selector(revealFile))
        let bottom = NSStackView(views: [trash, reveal, status]); bottom.spacing = 10; stack.addArrangedSubview(bottom)
        window.center(); window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true)
    }
    @objc func chooseFolder() {
        guard !busy else { return }
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url { scan(url) }
    }
    @objc func scanDownloads() {
        guard !busy else { return }
        tabs.selectedSegment = 2
        scan(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true))
    }
    func scan(_ url: URL) {
        guard !busy else { return }
        root = url; path.stringValue = url.path; busy = true
        let current = ScanToken(); token = current; stop.isEnabled = true
        result = ScanResult(); refresh()
        status.stringValue = "Scanning and comparing files…"
        DispatchQueue.global(qos: .userInitiated).async {
            let scanned = Scanner.scan(url, token: current) { count in
                DispatchQueue.main.async { if self.token === current { self.status.stringValue = "Scanning: \(count) files…" } }
            }
            DispatchQueue.main.async {
                guard self.token === current else { return }
                self.busy = false; self.stop.isEnabled = false; self.token = nil
                if current.cancelled { self.status.stringValue = "Scan cancelled."; return }
                self.result = scanned; self.refresh()
                self.status.stringValue = "\(scanned.files.count) files · \(scanned.warnings) read warnings"
            }
        }
    }
    @objc func cancelScan() { token?.cancel(); status.stringValue = "Stopping…"; stop.isEnabled = false }
    @objc func changeTab() { refresh() }
    func refresh() {
        groupNumbers = [:]; folderRows = []
        switch tabs.selectedSegment {
        case 1:
            rows = []
            for (index, group) in result.duplicates.enumerated() {
                rows += group
                for file in group { groupNumbers[file.url] = index + 1 }
            }
        case 2:
            let downloads = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").standardizedFileURL.path + "/"
            rows = result.files.filter { $0.url.standardizedFileURL.path.hasPrefix(downloads) && $0.modified < Date().addingTimeInterval(-30 * 86400) }
            rows.sort { $0.modified < $1.modified }
        case 3: rows = []; folderRows = result.folders
        default: rows = result.files.filter { $0.size >= 10 * 1024 * 1024 }
        }
        table.reloadData(); trash.isEnabled = false
    }
    func numberOfRows(in tableView: NSTableView) -> Int { tabs.selectedSegment == 3 ? folderRows.count : rows.count }
    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let id = column?.identifier.rawValue ?? ""
        if tabs.selectedSegment == 3 {
            let item = folderRows[row]
            if id == "size" {
                let label = NSTextField(labelWithString: sizeText(item.1))
                let bar = NSLevelIndicator()
                bar.levelIndicatorStyle = .continuousCapacity
                bar.minValue = 0
                bar.maxValue = Double(max(1, folderRows.first?.1 ?? 1))
                bar.doubleValue = Double(item.1)
                bar.widthAnchor.constraint(equalToConstant: 25).isActive = true
                return NSStackView(views: [label, bar])
            }
            return NSTextField(labelWithString: id == "name" ? item.0.lastPathComponent : item.0.path)
        }
        let file = rows[row]
        let detail = tabs.selectedSegment == 1 ? "Group \(groupNumbers[file.url] ?? 0) · \(file.url.deletingLastPathComponent().path)" : file.url.deletingLastPathComponent().path
        let field = NSTextField(labelWithString: id == "name" ? file.url.lastPathComponent : id == "size" ? sizeText(file.size) : detail)
        field.lineBreakMode = .byTruncatingMiddle
        return field
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        trash.isEnabled = !busy && tabs.selectedSegment != 3 && table.selectedRow >= 0
    }
    func selectedURLs() -> [URL] {
        table.selectedRowIndexes.compactMap { index in
            if tabs.selectedSegment == 3 { return folderRows.indices.contains(index) ? folderRows[index].0 : nil }
            return rows.indices.contains(index) ? rows[index].url : nil
        }
    }
    @objc func revealFile() {
        let urls = selectedURLs()
        if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    }
    @objc func moveToTrash() {
        guard !busy, tabs.selectedSegment != 3 else { return }
        let selected = Set(selectedURLs())
        let items = rows.filter { selected.contains($0.url) }
        guard !items.isEmpty else { return }
        let alert = NSAlert(); alert.messageText = "Move \(items.count) file(s) to Trash?"
        alert.informativeText = "Selected files total \(sizeText(items.reduce(0) { $0 + $1.size })). Files can be restored from Trash."
        alert.addButton(withTitle: "Move to Trash"); alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let duplicateMode = tabs.selectedSegment == 1
        let groups = result.duplicates
        if duplicateMode && items.contains(where: { item in
            !groups.contains { group in group.contains { $0.url == item.url } && group.contains { !selected.contains($0.url) && $0.identity != item.identity } }
        }) {
            let warning = NSAlert(); warning.messageText = "Keep at least one copy per group."; warning.runModal(); return
        }
        busy = true; trash.isEnabled = false; status.stringValue = "Moving files…"
        DispatchQueue.global(qos: .userInitiated).async {
            var moved = 0, bytes: Int64 = 0, failed = 0
            for item in items {
                if duplicateMode {
                    let group = groups.first { $0.contains { $0.url == item.url } } ?? []
                    if !Scanner.canTrashDuplicate(item, group: group, selected: selected) { failed += 1; continue }
                }
                do { try FileManager.default.trashItem(at: item.url, resultingItemURL: nil); moved += 1; bytes += item.size }
                catch { failed += 1 }
            }
            let count = moved, total = bytes, errors = failed
            DispatchQueue.main.async {
                self.busy = false
                if let root = self.root { self.scan(root) }
                let message = NSAlert(); message.messageText = "Moved \(count) file(s) to Trash"
                message.informativeText = "\(sizeText(total)) moved. \(errors) skipped or failed. Empty Trash in Finder to reclaim disk space."
                message.runModal()
            }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let menu = NSMenu(), item = NSMenuItem(), submenu = NSMenu()
menu.addItem(item); item.submenu = submenu
submenu.addItem(withTitle: "Quit SpaceSweep", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
app.mainMenu = menu
let delegate = App()
app.setActivationPolicy(.regular); app.delegate = delegate; app.run()
