import AppKit
import ServiceManagement

func clean(_ text: String) -> String {
    let s = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard s.utf8.count <= 131072, s.contains("?"),
          !s.contains(where: { $0.isWhitespace }),
          let u = URL(string: s), ["https","http"].contains(u.scheme?.lowercased() ?? ""),
          let host = u.host?.lowercased(), !host.isEmpty else { return text }
    let end = s.firstIndex(of: "#") ?? s.endIndex
    guard let q = s[..<end].firstIndex(of: "?") else { return text }
    let parts = s[s.index(after:q)..<end].split(separator:"&",omittingEmptySubsequences:false)
    func domain(_ name: String) -> Bool { host == name || host.hasSuffix("." + name) }
    var tags: Set<String> = ["gclid","dclid","gbraid","wbraid","gad_source","gad_campaignid","fbclid","msclkid","ttclid","twclid","yclid","li_fat_id","srsltid","igshid","igsh","mc_cid","mc_eid","mkt_tok","_hsenc","_hsmi","__hstc","__hssc","__hsfp","_ga","_gl","vero_id","oly_anon_id","oly_enc_id","ref_src","ref_url","epik","sc_cid","rb_clickid","irclickid","wickedid"]
    if domain("youtube.com") || domain("youtu.be") || domain("spotify.com") { tags.insert("si") }
    if domain("x.com") || domain("twitter.com") {
        if u.path.contains("/status/") { tags.formUnion(["s","t"]) }
    }
    if domain("tiktok.com") { tags.formUnion(["_t","_r","share_app_id","share_link_id","share_item_id","sender_device","sender_web_id"]) }
    if domain("linkedin.com") { tags.formUnion(["trk","trackingid","lipi"]) }
    if domain("facebook.com") { tags.insert("mibextid") }
    if domain("reddit.com") { tags.formUnion(["share_id","share_source"]) }
    if domain("amazon.com") || domain("amazon.co.uk") || domain("amazon.ca") {
        tags.formUnion(["tag","linkcode","linkid","ascsubtag","camp","creative","creativeasin","ref_"])
    }
    var kept = [Substring]()
    for part in parts {
        let raw = String(part.prefix { $0 != "=" })
        let key = (raw.removingPercentEncoding ?? raw).lowercased()
        if ["signature","sig","x-amz-signature","x-goog-signature","oauth_signature"].contains(key) { return text }
        if !tags.contains(key) && !key.hasPrefix("utm_") && !key.hasPrefix("mtm_") { kept.append(part) }
    }
    guard kept.count != parts.count else { return text }
    let query = kept.filter { !$0.isEmpty }.joined(separator:"&")
    let result = String(s[..<q]) + (query.isEmpty ? "" : "?" + query) + String(s[end...])
    return text.replacingOccurrences(of:s, with:result)
}

// Match web addresses in plain text, Markdown and Chrome's HTML representation.
// A closing Markdown parenthesis can be immediately followed by more prose.
private let webToken = try! NSRegularExpression(pattern: #"(?i)https?://[^\s<>"'“”‘’`\[\]{}|]+"#)
private let htmlAmp = try! NSRegularExpression(pattern: #"(?i)&(?:amp|#0*38|#x0*26);"#)

func cleanText(_ text: String, html: Bool = false) -> String {
    guard text.contains("?") else { return text }
    let source = text as NSString
    var output = "", start = 0, cursor = 0
    while cursor < source.length,
          let match = webToken.firstMatch(in:text, options:[], range:NSRange(location:cursor,length:source.length-cursor)) {
        let range = match.range
        var token = source.substring(with:range)[...]
        var depth = 0
        for i in token.indices {
            if token[i] == "(" { depth += 1 }
            if token[i] == ")" {
                if depth == 0 { token = token[..<i]; break }
                depth -= 1
            }
        }
        cursor = range.location + token.utf16.count
        let quotedAttribute = html && range.location > 0 && [34,39].contains(source.character(at:range.location-1))
        if !quotedAttribute {
            while let last = token.last, ".,;:!?…*_~，。！？".contains(last) {
                if last == "_" && !token.hasSuffix("__") { break }
                token = token.dropLast(last == "_" ? 2 : 1)
            }
        }
        let raw = String(token)
        let url = html ? htmlAmp.stringByReplacingMatches(in:raw,range:NSRange(raw.startIndex...,in:raw),withTemplate:"&") : raw
        let cleaned = clean(url)
        guard cleaned != url else { continue }
        output += source.substring(with:NSRange(location:start,length:range.location-start))
        output += html ? cleaned.replacingOccurrences(of:"&",with:"&amp;") : cleaned
        start = range.location + raw.utf16.count
    }
    guard start > 0 else { return text }
    return output + source.substring(from:start)
}

enum ClipboardResult {
    case skipped, unchanged, cleaned, normalized, failed
}

func processClipboard(_ board: NSPasteboard, _ version: Int, manual: Bool = false) -> ClipboardResult {
    guard let items = board.pasteboardItems, items.count == 1, let item = items.first,
          !item.types.contains(where: { $0 == .fileURL || $0 == .png || $0 == .tiff ||
            ["org.nspasteboard.ConcealedType","org.nspasteboard.TransientType","org.nspasteboard.AutoGeneratedType"].contains($0.rawValue) }),
          item.types.contains(.string) || item.types.contains(.URL) || item.types.contains(.html)
    else { return .skipped }
    let plain = item.string(forType:.string)
    let url = item.string(forType:.URL)
    let html = item.string(forType:.html)
    guard !item.types.contains(.string) || plain != nil,
          !item.types.contains(.html) || html != nil,
          !item.types.contains(.URL) || url != nil else { return .failed }
    let newPlain = plain.map { cleanText($0) }
    let newURL = url.map(clean)
    let newHTML = html.map { cleanText($0,html:true) }
    let changed = newPlain != plain || newURL != url || newHTML != html
    // A manual check can discard opaque editor formats that might override clean HTML.
    let extra = item.types.contains { ![NSPasteboard.PasteboardType.string, .html, .URL].contains($0) }
    let normalize = manual && extra && html?.range(of:"href=",options:.caseInsensitive) != nil
    guard changed || normalize else {
        return board.changeCount == version ? .unchanged : .failed
    }
    // Rebuild supported formats together so a stale rich link cannot override the edit.
    let replacement = NSPasteboardItem()
    if let value = newPlain ?? newURL, !replacement.setString(value,forType:.string) { return .failed }
    if let value = newURL, !replacement.setString(value,forType:.URL) { return .failed }
    if let value = newHTML, !replacement.setString(value,forType:.html) { return .failed }
    guard board.changeCount == version else { return .failed }
    board.clearContents()
    guard board.writeObjects([replacement]) else { return .failed }
    let written = board.changeCount
    guard let stored = board.pasteboardItems?.first,
          stored.string(forType:.string) == (newPlain ?? newURL),
          stored.string(forType:.html) == newHTML,
          stored.string(forType:.URL) == newURL,
          written == board.changeCount else { return .failed }
    return changed ? .cleaned : .normalized
}

func scrub(_ board:NSPasteboard, _ version:Int) -> Bool {
    processClipboard(board,version) == .cleaned
}

struct BrowserScope {
    static let chrome = "com.google.Chrome"
    static let defaults: Set<String> = [chrome, chrome+".beta", chrome+".dev", chrome+".canary"]
    static let known = defaults.union([
        "com.apple.Safari", "com.apple.SafariTechnologyPreview", "org.mozilla.firefox",
        "org.mozilla.firefoxdeveloperedition", "org.mozilla.nightly", "com.operasoftware.Opera",
        "com.operasoftware.OperaGX", "com.microsoft.edgemac", "com.brave.Browser",
        "company.thebrowser.Browser", "company.thebrowser.dia", "com.vivaldi.Vivaldi",
        "org.chromium.Chromium", "org.torproject.torbrowser", "com.duckduckgo.macos.browser",
        "com.kagi.kagimacOS", "app.zen-browser.zen", "org.mozilla.librewolf"
    ])
    var all: Bool
    var selected: Set<String>
    let preferences: UserDefaults

    init(_ preferences: UserDefaults = .standard) {
        self.preferences = preferences
        all = preferences.bool(forKey:"allBrowsers")
        selected = preferences.stringArray(forKey:"selectedBrowsers").map { Set($0) } ?? Self.defaults
    }

    mutating func toggle(_ id: String?) {
        if let id = id {
            if !selected.insert(id).inserted { selected.remove(id) }
            preferences.set(selected.sorted(), forKey:"selectedBrowsers")
        } else {
            all.toggle()
            preferences.set(all, forKey:"allBrowsers")
        }
    }

    func allows(_ id: String, in browsers: [String:String]) -> Bool {
        browsers[id] != nil && (all || selected.contains(id))
    }

    static func discover() -> [String:String] {
        var names = [chrome:"Google Chrome", "com.apple.Safari":"Safari"]
        for url in NSWorkspace.shared.urlsForApplications(toOpen: URL(string:"https://example.org/")!) {
            guard let bundle = Bundle(url:url), let id = bundle.bundleIdentifier,
                  names[id] == nil, !id.hasPrefix("com.parallels."), id != "com.googlecode.iterm2" else { continue }
            // Link handlers include utilities. Require unfamiliar browsers to also open HTML files.
            let types = bundle.infoDictionary?["CFBundleDocumentTypes"] as? [[String:Any]] ?? []
            let html = types.contains { entry in
                (entry["LSItemContentTypes"] as? [String] ?? []).contains("public.html") ||
                (entry["CFBundleTypeExtensions"] as? [String] ?? []).contains("html")
            }
            let schemes = (bundle.infoDictionary?["CFBundleURLTypes"] as? [[String:Any]] ?? [])
                .flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
            if known.contains(id) || (html && schemes.contains("file") && schemes.contains("http") && schemes.contains("https")) {
                names[id] = bundle.object(forInfoDictionaryKey:"CFBundleDisplayName") as? String
                    ?? url.deletingPathExtension().lastPathComponent
            }
        }
        return names
    }
}

struct PollPolicy {
    static func interval(enabled:Bool, command:Bool, recent:Bool) -> TimeInterval? {
        guard enabled else { return nil }
        return command || recent ? 0.020 : 0.125
    }
}

final class Monitor: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var scope = BrowserScope()
    var browsers = BrowserScope.discover()
    let browserMenu = NSMenu(title:"Browsers")

    func menuNeedsUpdate(_ menu:NSMenu) {
        browsers = BrowserScope.discover()
        menu.removeAllItems()
        let all = menu.addItem(withTitle:"All Browsers",action:#selector(selectBrowser(_:)),keyEquivalent:"")
        all.target = self
        all.state = scope.all ? .on : .off
        menu.addItem(.separator())
        for (id,name) in browsers.sorted(by: { $0.value.localizedStandardCompare($1.value) == .orderedAscending }) {
            let item = menu.addItem(withTitle:name,action:#selector(selectBrowser(_:)),keyEquivalent:"")
            item.representedObject = id
            item.target = self
            item.state = scope.all || scope.selected.contains(id) ? .on : .off
            item.isEnabled = !scope.all
        }
    }

    @objc func selectBrowser(_ item:NSMenuItem) {
        scope.toggle(item.representedObject as? String)
        syncBrowser()
        refresh()
    }


    let board = NSPasteboard.general
    var last = 0, count = 0
    var paused = false
    var busy = false
    var icon: NSStatusItem!
    let summary = NSMenuItem(title:"No copies cleaned yet",action:nil,keyEquivalent:"")
    func applicationDidFinishLaunching(_ note: Notification) {
        last = board.changeCount
        icon = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.addItem(withTitle:"Clean Copy 1.5", action:nil,keyEquivalent:"")
        menu.addItem(summary)
        menu.addItem(withTitle:"Clean Clipboard Now",action:#selector(cleanNow),keyEquivalent:"").target = self
        browserMenu.delegate = self
        browserMenu.autoenablesItems = false
        menu.addItem(withTitle:"Browsers",action:nil,keyEquivalent:"").submenu = browserMenu
        menu.addItem(.separator())
        menu.addItem(withTitle:"Pause",action:#selector(toggle(_:)),keyEquivalent:"").target = self
        menu.addItem(withTitle:"Quit Clean Copy",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let login = NSMenuItem(title:"Open at Login",action:#selector(changeLogin(_:)),keyEquivalent:"")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        let legacy = FileManager.default.fileExists(atPath:NSHomeDirectory()+"/Library/LaunchAgents/local.cleanCopy.chrome.plist")
        if !legacy { menu.insertItem(login,at:6) }
        icon.menu = menu
        if !legacy && !UserDefaults.standard.bool(forKey:"welcomed") {
            let alert = NSAlert()
            alert.messageText = "Clean Copy is in your menu bar"
            alert.informativeText = "When a selected browser is active, Clean Copy reads new clipboard items and removes known tracking tags from links, including links inside text. Chrome is selected by default. Use Browsers in the menu to change this. Clipboard contents stay on your Mac. Allow clipboard access when prompted.\n\nLook for the link icon to pause or quit. A checkmark means a link was cleaned."
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = "Open Clean Copy when I log in"
            alert.addButton(withTitle:"Start")
            alert.addButton(withTitle:"Quit")
            NSApp.activate(ignoringOtherApps:true)
            guard alert.runModal() == .alertFirstButtonReturn else { NSApp.terminate(nil); return }
            if alert.suppressionButton?.state == .on && login.state == .off { changeLogin(login) }
            UserDefaults.standard.set(true,forKey:"welcomed")
            last = board.changeCount
        }
        refresh()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector:#selector(leavingApp(_:)),
            name:NSWorkspace.didDeactivateApplicationNotification, object:nil)
        center.addObserver(self, selector:#selector(activated(_:)),
            name:NSWorkspace.didActivateApplicationNotification, object:nil)
        for event in [NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self, selector:#selector(suspendPolling(_:)), name:event, object:nil)
        }
        for event in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.addObserver(self, selector:#selector(resumePolling(_:)), name:event, object:nil)
        }
        syncBrowser()
    }

    private var timer: Timer?
    private var activeBrowser: String?
    private var fastUntil: TimeInterval = 0
    private var suspended = Set<Notification.Name>()

    @objc func suspendPolling(_ note:Notification) {
        suspended.insert(note.name)
        syncBrowser()
    }
    @objc func resumePolling(_ note:Notification) {
        suspended.remove(note.name == NSWorkspace.screensDidWakeNotification
            ? NSWorkspace.screensDidSleepNotification : NSWorkspace.sessionDidResignActiveNotification)
        syncBrowser()
    }
    @objc func activated(_ note:Notification) {
        syncBrowser()
    }
    func syncBrowser() {
        let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        let enabled = !paused && suspended.isEmpty && scope.allows(id,in:browsers)
        if enabled && activeBrowser != id {
            // Ignore items copied in another app while polling was stopped.
            last = board.changeCount
        }
        activeBrowser = enabled ? id : nil
        fastUntil = 0
        schedule()
    }
    private func schedule() {
        let enabled = activeBrowser != nil
        let delay = PollPolicy.interval(enabled:enabled,
            command:enabled && NSEvent.modifierFlags.contains(.command),
            recent:fastUntil > ProcessInfo.processInfo.systemUptime)
        guard timer?.timeInterval != delay else { return }
        timer?.invalidate()
        timer = nil
        guard let delay = delay else { return }
        let next = Timer(timeInterval:delay,target:self,selector:#selector(tick),userInfo:nil,repeats:true)
        next.tolerance = delay * 0.10
        RunLoop.main.add(next,forMode:.common)
        timer = next
    }
    @objc func changeLogin(_ item:NSMenuItem) {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() }
            else { try service.register() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { NSAlert(error:error).runModal() }
        item.state = service.status == .enabled ? .on : .off
    }
    func refresh() {
        icon.button?.image = NSImage(systemSymbolName: paused ? "pause.circle" : "link",accessibilityDescription:"Clean Copy")
        let active = browsers.filter { scope.allows($0.key, in:browsers) }.values.sorted()
        let label = scope.all ? "All Browsers" : active.isEmpty ? "No browsers selected" : active.joined(separator:", ")
        icon.button?.toolTip = paused ? "Clean Copy paused" : "Clean Copy · " + label
    }
    @objc func toggle(_ sender:NSMenuItem) {
        paused.toggle()
        syncBrowser()
        sender.title = paused ? "Resume" : "Pause"
        refresh()
    }
    @objc func leavingApp(_ note:Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              let id = app.bundleIdentifier, id == activeBrowser else { return }
        activeBrowser = nil
        schedule()
        checkChange(id,version:board.changeCount)
    }

    @objc func cleanNow() {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        let version = board.changeCount
        let result = processClipboard(board,version,manual:true)
        let alert = NSAlert()
        alert.messageText = "Clean Copy"
        switch result {
        case .cleaned:
            count += 1
            summary.title = "Copies cleaned this session · \(count)"
            alert.informativeText = "Removed tracking tags and verified the clipboard. Paste now."
        case .normalized:
            alert.informativeText = "Verified the standard clipboard formats and removed extra app-specific formats. Paste now."
        case .unchanged:
            alert.informativeText = "No removable tags found in the clipboard text, URL or HTML. Links already pasted into a document are unchanged."
        case .skipped:
            alert.informativeText = "No supported clipboard item available. Copy text or links and allow clipboard access."
        case .failed:
            alert.informativeText = "Could not verify the clipboard. Copy again and retry."
        }
        NSApp.activate(ignoringOtherApps:true)
        alert.runModal()
    }

    @objc func tick() {
        guard !paused, !busy, let id = activeBrowser else { return }
        let version = board.changeCount
        if version != last {
            guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == id else { return }
            fastUntil = ProcessInfo.processInfo.systemUptime + 0.30
            checkChange(id,version:version)
        }
        schedule()
    }

    func checkChange(_ id:String, version:Int) {
        guard !paused, !busy else { return }
        guard version != last else { return }
        last = version
        guard scope.allows(id, in:browsers) else { return }
        busy = true
        defer { busy = false }
        if #available(macOS 15.4, *), board.accessBehavior == .alwaysDeny { summary.title = "Clipboard access denied"; return }
        if scrub(board,version) {
            count += 1
            summary.title = "Copies cleaned this session · \(count)"
            icon.button?.image = NSImage(systemSymbolName:"checkmark.circle.fill",accessibilityDescription:"Link cleaned")
            DispatchQueue.main.asyncAfter(deadline:.now()+0.85) { self.refresh() }
        }
    }
}
let app = NSApplication.shared
let monitor = Monitor()
app.delegate = monitor
app.setActivationPolicy(.accessory)
app.run()
