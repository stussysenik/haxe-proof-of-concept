// The macOS application. One window, one menu, one way in.
//
// This file used to draw a template rail with an NSTableView and a status line
// with an NSTextField, which meant the application was AppKit with a canvas
// inside it — and that is exactly why the first build read as "for viewing."
// The rail is now a document (`fixtures/studio-*.ir.json`), solved by the same
// solver as every app and drawn in the same pass, so the library, the demo and
// the editor are poses of one surface rather than panes of a window.
//
// What is left here is what only the platform can do: own a window, own a menu,
// and reach the filesystem. It reads a document and hands it to `kernel.open`.
// It does not parse, solve, lay out, or store — see `docs/STUDIO.md`, "What the
// shell keeps". The Swift shrank by two thirds, which is the correct direction
// for a repo whose core is renderer-blind.
//
// The renderer here is still WebGL behind WKWebView; a Metal viewport is the
// expensive half of "native" and stays deferred. What this buys is the cheap
// half, and the cheap half is what the demo needed: an icon in the dock.
import AppKit
import WebKit

// `file://` is not an origin WebKit will let a page fetch siblings from — the
// MSDF atlas comes back blocked and the canvas draws nothing. So the bundle is
// served under a scheme of its own: same bytes, real origin, no server and no
// port. Everything stays inside Resources/.
final class BundleScheme: NSObject, WKURLSchemeHandler {
	let root: URL
	init(root: URL) { self.root = root }

	static let types = [
		"html": "text/html", "js": "text/javascript", "json": "application/json",
		"css": "text/css", "png": "image/png",
	]

	func webView(_ view: WKWebView, start task: WKURLSchemeTask) {
		let path = String((task.request.url?.path ?? "").dropFirst())
		let file = root.appendingPathComponent(path).standardized
		// A page may not walk out of the bundle by asking for one.
		guard file.path.hasPrefix(root.path), let data = try? Data(contentsOf: file) else {
			task.didFailWithError(URLError(.fileDoesNotExist))
			return
		}
		let type = BundleScheme.types[file.pathExtension] ?? "application/octet-stream"
		task.didReceive(URLResponse(
			url: task.request.url!, mimeType: type,
			expectedContentLength: data.count, textEncodingName: "utf-8"))
		task.didReceive(data)
		task.didFinish()
	}

	func webView(_ view: WKWebView, stop task: WKURLSchemeTask) {}
}

final class Shell: NSObject, NSApplicationDelegate, WKNavigationDelegate {
	var window: NSWindow!
	var web: WKWebView!

	var root: URL { Bundle.main.resourceURL! }

	func applicationDidFinishLaunching(_ note: Notification) {
		let config = WKWebViewConfiguration()
		config.preferences.setValue(true, forKey: "developerExtrasEnabled")
		config.setURLSchemeHandler(BundleScheme(root: root), forURLScheme: "kernel")
		web = WKWebView(frame: .zero, configuration: config)
		web.navigationDelegate = self

		window = NSWindow(
			contentRect: NSRect(x: 0, y: 0, width: 1500, height: 940),
			styleMask: [.titled, .closable, .miniaturizable, .resizable],
			backing: .buffered, defer: false)
		window.title = "Matrix Canvas"
		window.contentView = web
		window.center()
		window.setFrameAutosaveName("MatrixCanvas")
		installMenu()
		window.makeKeyAndOrderFront(nil)
		NSApp.activate(ignoringOtherApps: true)

		// The studio is the application. Its chrome is three documents the canvas
		// already carries, so the shell asks for it by name and then gets out of
		// the way: the library, the demo and the editor are poses, not windows.
		web.load(URLRequest(string: "kernel://app/canvas/index.html?app=studio"))
	}

	func installMenu() {
		let app = NSMenuItem()
		app.submenu = NSMenu()
		app.submenu?.addItem(NSMenuItem(title: "Open Document…", action: #selector(pick), keyEquivalent: "o"))
		app.submenu?.addItem(NSMenuItem(title: "Reload", action: #selector(reload), keyEquivalent: "r"))
		app.submenu?.addItem(.separator())
		app.submenu?.addItem(NSMenuItem(
			title: "Quit Matrix Canvas",
			action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
		let bar = NSMenu()
		bar.addItem(app)
		NSApp.mainMenu = bar
	}

	@objc func reload() { web.reload() }

	// ── the one way in ────────────────────────────────────────────────────

	/// File access is the platform's job and the only reason this shell exists
	/// beyond the window. What comes back off disk is handed to the kernel's
	/// single entry point; the verdict is the parser's own, not this file's.
	@objc func pick() {
		let panel = NSOpenPanel()
		panel.allowedContentTypes = [.json]
		panel.allowsMultipleSelection = false
		guard panel.runModal() == .OK, let file = panel.url else { return }
		open(file)
	}

	func open(_ file: URL) {
		guard let json = try? String(contentsOf: file, encoding: .utf8) else {
			NSSound.beep()
			return
		}
		let literal = String(data: try! JSONEncoder().encode(json), encoding: .utf8)!
		web.evaluateJavaScript("window.kernel.open(\(literal))") { result, error in
			let said = (result as? String) ?? error?.localizedDescription ?? "?"
			// A document the kernel refuses says where and why, and the shell has
			// no opinion to add — it repeats the parser verbatim.
			if said != "ok" { self.window.title = "Matrix Canvas — \(said)" }
		}
	}

	func application(_ app: NSApplication, open urls: [URL]) {
		if let file = urls.first { open(file) }
	}

	func applicationShouldTerminateAfterLastWindowClosed(_ app: NSApplication) -> Bool { true }
}

extension URLRequest {
	init(string: String) { self.init(url: URL(string: string)!) }
}

let app = NSApplication.shared
let shell = Shell()
app.delegate = shell
app.setActivationPolicy(.regular)
app.run()
