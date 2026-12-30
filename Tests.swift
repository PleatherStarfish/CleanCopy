let cases = [
("https://example.com/?utm_source=abc&fbclid=z","https://example.com/"),
("https://youtu.be/abc?si=hello&t=82#x","https://youtu.be/abc?t=82#x"),
("https://example.org/?q=hello+world&%75tm_medium=X&x=%2f&x=2#faq","https://example.org/?q=hello+world&x=%2f&x=2#faq"),
("https://x.com/a/status/1?s=1&t=x","https://x.com/a/status/1"),
("https://example.com/?si=a&t=3&ref=y&source=z&utm_campaign=z","https://example.com/?si=a&t=3&ref=y&source=z"),
("https://instagram.com/p/1?igsh=X","https://instagram.com/p/1"),
("https://example.com/?GCLID=x#section","https://example.com/#section")]
for (a,b) in cases { precondition(clean(a)==b && clean(b)==b) }
for a in ["see https://a.com?utm_medium=x","https://example.com/?sig=abc&utm_source=x","https://example.com/#a?utm_source=b","file:///a?utm_source=x","https://notyoutube.com/?si=x","plain text"] { precondition(clean(a)==a) }
print("13 URL checks passed")
let board = NSPasteboard.withUniqueName()
board.clearContents()
let (a,b) = cases[0]
let item = NSPasteboardItem()
item.setString(a,forType:.string)
item.setString(a,forType:.URL)
item.setString(a,forType:.html)
precondition(board.writeObjects([item]))
precondition(!scrub(board,board.changeCount-1))
precondition(scrub(board,board.changeCount))
precondition(board.string(forType:.string)==b && board.string(forType:.URL)==b && board.string(forType:.html)==b)
board.clearContents()
let hidden = NSPasteboardItem()
hidden.setString(a,forType:.string)
hidden.setString("",forType:NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
precondition(board.writeObjects([hidden]))
precondition(!scrub(board,board.changeCount))
print("Private clipboard tests passed")
let sample = "Notes 📝 [One](https://example.org/a?utm_source=chatgpt.com) and [Two](https://example.net/?utm_source=chatgpt.com)\n[Three](https://example.com/?id=2)\n"
let expected = sample.replacingOccurrences(of:"?utm_source=chatgpt.com",with:"")
precondition(cleanText(sample).utf8.elementsEqual(expected.utf8))
precondition(cleanText(expected)==expected)
precondition(cleanText("♟️ [X](https://a.com/a_(b)?utm_source=foo&v=2#p), https://b.org/?fbclid=x.") == "♟️ [X](https://a.com/a_(b)?v=2#p), https://b.org/.")
precondition(cleanText(String(repeating:sample,count:60)) == String(repeating:expected,count:60))
for (a,b) in cases { precondition(cleanText(a)==b) }
board.clearContents()
let rich = NSPasteboardItem()
let markup = #"<b><a href="https://example.org/?q=hello&amp;utm_source=x&amp;n=1">Chess</a></b>"#
rich.setString("Chess",forType:.string)
rich.setString(markup,forType:.html)
precondition(board.writeObjects([rich]) && scrub(board,board.changeCount))
precondition(board.string(forType:.string)=="Chess" && board.string(forType:.html)==markup.replacingOccurrences(of:"&amp;utm_source=x",with:""))
board.clearContents()
board.setString(sample,forType:.string)
precondition(scrub(board,board.changeCount) && board.string(forType:.string)==expected)
board.releaseGlobally()
print("Full sample, large text, Markdown and HTML passed")

let suite = "CleanCopyTests."+UUID().uuidString
let prefs = UserDefaults(suiteName:suite)!
defer { prefs.removePersistentDomain(forName:suite) }
let safari = "com.apple.Safari", firefox = "org.mozilla.firefox"
let browsers = [BrowserScope.chrome:"Chrome", safari:"Safari", firefox:"Firefox"]
var scope = BrowserScope(prefs)
precondition(scope.allows(BrowserScope.chrome,in:browsers) && !scope.allows(safari,in:browsers))
scope.toggle(safari)
scope.toggle(BrowserScope.chrome)
precondition(scope.allows(safari,in:browsers) && !scope.allows(BrowserScope.chrome,in:browsers))
scope.toggle(nil)
scope = BrowserScope(prefs)
precondition(browsers.keys.allSatisfy { scope.allows($0,in:browsers) })
precondition(!scope.allows("com.apple.TextEdit",in:browsers))
scope.toggle(nil)
scope = BrowserScope(prefs)
precondition(scope.allows(safari,in:browsers) && !scope.allows(firefox,in:browsers))
scope.toggle(safari)
precondition(!browsers.keys.contains { scope.allows($0,in:browsers) })
print("Browser preferences passed. Detected:",BrowserScope.discover().values.sorted())
precondition(BrowserScope.discover()["com.googlecode.iterm2"] == nil)

func verifyRichPaste() {
    let pb = NSPasteboard.withUniqueName()
    defer { pb.releaseGlobally() }
    let custom = NSPasteboard.PasteboardType("org.example.editor")
    for tagged in [true,false] {
        pb.clearContents()
        let input = NSPasteboardItem()
        let link = #"<a href="https://example.com/?utm_source=chatgpt.com&amp;id=42">Example</a>"#
        let expected = String(repeating:link.replacingOccurrences(of:"utm_source=chatgpt.com&amp;",with:""),count:8)
        input.setString("Example",forType:.string)
        input.setString(tagged ? String(repeating:link,count:8) : expected,forType:.html)
        input.setString(link,forType:custom)
        precondition(pb.writeObjects([input]))
        precondition(processClipboard(pb,pb.changeCount,manual:!tagged) == (tagged ? .cleaned : .normalized))
        precondition(pb.string(forType:.html)==expected && pb.string(forType:custom)==nil)
        precondition(processClipboard(pb,pb.changeCount,manual:true) == .unchanged)
    }
}
verifyRichPaste()
print("Verified eight hidden links and removal of stale alternate formats")

for command in [false,true] {
    for recent in [false,true] {
        precondition(PollPolicy.interval(enabled:false,command:command,recent:recent) == nil)
        precondition(PollPolicy.interval(enabled:true,command:command,recent:recent) == (command || recent ? 0.020 : 0.125))
    }
}
print("Polling policy checks passed")
