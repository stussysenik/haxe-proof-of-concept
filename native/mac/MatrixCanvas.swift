// The macOS application. One window, one canvas, one way in and one way out.
//
// This is not a browser pointed at a folder of demos. It is the tool: the canvas
// runs the app, the rail on the left is the template library, and picking a
// template hands its document to the canvas through the kernel's single entry
// point — `kernel.open(json)`, which is the real parser and answers with the
// real `(path, reason)` when it refuses. Nothing is re-built and no page is
// re-loaded when you switch: the same running canvas becomes the other app.
//
// The templates are the committed fixtures, bundled as `Resources/templates`.
// A template is a document, an app is a document, and the thing you edit after
// opening one is the same document — which is the whole claim.
//
// The renderer here is still WebGL behind WKWebView; a Metal viewport is the
// expensive half of "native" and stays deferred. What this buys is the cheap
// half, and the cheap half is what the demo needed: an icon in the dock.
import AppKit
import WebKit

struct Template {
	let id: String
	let title: String
	let note: String
}

let templates: [Template] = [
	Template(id: "trello", title: "Trello", note: "kanban board — written from one sentence"),
	Template(id: "trello-tuned", title: "Trello, adjusted", note: "the same board after three property edits"),
	Template(id: "ledger", title: "Records ledger", note: "the CRUD scenario, every op in one document"),
	Template(id: "ledger-editorial", title: "Ledger, editorial", note: "same state, a different document"),
	Template(id: "todo", title: "Todo", note: "the ledger reshaped"),
	Template(id: "instagram", title: "Instagram", note: "media grid under aspect-ratio constraints"),
]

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

final class Shell: NSObject, NSApplicationDelegate, WKNavigationDelegate,
	NSTableViewDataSource, NSTableViewDelegate
{
	var window: NSWindow!
	var web: WKWebView!
	let rail = NSTableView()
	let status = NSTextField(labelWithString: "")
	var ready = false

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
		window.contentView = split()
		window.center()
		window.setFrameAutosaveName("MatrixCanvas")
		installMenu()
		window.makeKeyAndOrderFront(nil)
		NSApp.activate(ignoringOtherApps: true)

		web.load(URLRequest(string: "kernel://app/canvas/index.html"))
	}

	// ── chrome ────────────────────────────────────────────────────────────

	func split() -> NSView {
		let container = NSView()
		let sidebar = NSVisualEffectView()
		sidebar.material = .sidebar
		sidebar.blendingMode = .behindWindow

		rail.headerView = nil
		rail.rowHeight = 44
		rail.addTableColumn(NSTableColumn(identifier: .init("t")))
		rail.dataSource = self
		rail.delegate = self
		rail.selectionHighlightStyle = .regular
		let scroll = NSScrollView()
		scroll.documentView = rail
		scroll.drawsBackground = false
		scroll.hasVerticalScroller = true

		let heading = NSTextField(labelWithString: "Templates")
		heading.font = .systemFont(ofSize: 11, weight: .semibold)
		heading.textColor = .secondaryLabelColor
		status.font = .monospacedSystemFont(ofSize: 10, weight: .regular)
		status.textColor = .tertiaryLabelColor
		status.lineBreakMode = .byTruncatingTail

		for v in [sidebar, web!] { container.addSubview(v) }
		for v in [heading, scroll, status] { sidebar.addSubview(v) }
		for v in [sidebar, web!, heading, scroll, status] {
			v.translatesAutoresizingMaskIntoConstraints = false
		}
		NSLayoutConstraint.activate([
			sidebar.topAnchor.constraint(equalTo: container.topAnchor),
			sidebar.bottomAnchor.constraint(equalTo: container.bottomAnchor),
			sidebar.leadingAnchor.constraint(equalTo: container.leadingAnchor),
			sidebar.widthAnchor.constraint(equalToConstant: 250),

			web.topAnchor.constraint(equalTo: container.topAnchor),
			web.bottomAnchor.constraint(equalTo: container.bottomAnchor),
			web.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor),
			web.trailingAnchor.constraint(equalTo: container.trailingAnchor),

			heading.topAnchor.constraint(equalTo: sidebar.topAnchor, constant: 14),
			heading.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 18),

			scroll.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 8),
			scroll.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 8),
			scroll.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -8),
			scroll.bottomAnchor.constraint(equalTo: status.topAnchor, constant: -8),

			status.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor, constant: 18),
			status.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: -12),
			status.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor, constant: -12),
		])
		return container
	}

	func installMenu() {
		let app = NSMenuItem()
		app.submenu = NSMenu()
		app.submenu?.addItem(NSMenuItem(title: "Reload", action: #selector(reload), keyEquivalent: "r"))
		app.submenu?.addItem(.separator())
		app.submenu?.addItem(NSMenuItem(
			title: "Quit Matrix Canvas",
			action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
		let bar = NSMenu()
		bar.addItem(app)
		NSApp.mainMenu = bar
	}

	@objc func reload() { web.reload(); ready = false }

	// ── the one way in ────────────────────────────────────────────────────

	func webView(_ view: WKWebView, didFinish nav: WKNavigation!) {
		ready = true
		let start = ProcessInfo.processInfo.environment["MC_TEMPLATE"] ?? templates[0].id
		let row = templates.firstIndex { $0.id == start } ?? 0
		rail.selectRowIndexes([row], byExtendingSelection: false)
		open(templates[row])
	}

	/// Hands the canvas a document. The verdict comes back from the kernel's own
	/// parser, not from this shell — a template that would not load as an app is
	/// a broken template, and it says where.
	func open(_ template: Template) {
		guard ready else { return }
		let file = root.appendingPathComponent("templates/\(template.id).ir.json")
		guard let json = try? String(contentsOf: file, encoding: .utf8) else {
			status.stringValue = "missing: \(template.id).ir.json"
			return
		}
		let literal = String(data: try! JSONEncoder().encode(json), encoding: .utf8)!
		web.evaluateJavaScript("window.kernel.open(\(literal))") { [weak self] result, error in
			let said = (result as? String) ?? error?.localizedDescription ?? "?"
			self?.status.stringValue = said == "ok" ? "\(template.id) — running" : said
		}
	}

	// ── the rail ──────────────────────────────────────────────────────────

	func numberOfRows(in table: NSTableView) -> Int { templates.count }

	func tableView(_ table: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
		let t = templates[row]
		let title = NSTextField(labelWithString: t.title)
		title.font = .systemFont(ofSize: 13, weight: .medium)
		let note = NSTextField(labelWithString: t.note)
		note.font = .systemFont(ofSize: 10)
		note.textColor = .secondaryLabelColor
		note.lineBreakMode = .byTruncatingTail
		let stack = NSStackView(views: [title, note])
		stack.orientation = .vertical
		stack.alignment = .leading
		stack.spacing = 1
		stack.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
		return stack
	}

	func tableViewSelectionDidChange(_ note: Notification) {
		let row = rail.selectedRow
		if row >= 0 { open(templates[row]) }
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
