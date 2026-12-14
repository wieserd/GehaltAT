import AppKit
import Foundation
import UniformTypeIdentifiers
import WebKit

@main
@MainActor
final class GehaltATAppMain: NSObject, NSApplicationDelegate, WKScriptMessageHandler {
    private var window: NSWindow?
    private var webView: WKWebView?
    private var serverProcess: Process?
    private var serverBaseURL: URL?
    private var startupBuffer = Data()
    private var serverReady = false
    private var startupTimeoutWorkItem: DispatchWorkItem?

    static func main() {
        let app = NSApplication.shared
        let delegate = GehaltATAppMain()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMainMenu()
        setupWindow()
        launchBackendAndLoadUI()
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopBackend()
    }

    // MARK: - Window & WebView

    private func setupWindow() {
        let config = WKWebViewConfiguration()
        config.userContentController.add(self, name: "gehaltAT")

        let view = WKWebView(frame: .zero, configuration: config)
        view.setValue(false, forKey: "drawsBackground")
        self.webView = view

        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        win.minSize = NSSize(width: 920, height: 640)
        win.title = "GehaltAT 2026 – Österreichischer Gehaltsrechner"
        win.center()
        win.contentView = view
        win.makeKeyAndOrderFront(nil)
        self.window = win
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        // App Menu
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Über GehaltAT 2026", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "GehaltAT beenden", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        // Edit Menu (enables Cmd+C/V/X/A inside WKWebView inputs)
        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "Bearbeiten")
        editMenu.addItem(withTitle: "Widerrufen", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Wiederholen", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Ausschneiden", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Kopieren", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Einsetzen", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Alles auswählen", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        // View Menu
        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: "Darstellung")
        viewMenu.addItem(withTitle: "Neu laden", action: #selector(reloadWebView), keyEquivalent: "r")
        viewItem.submenu = viewMenu

        // Window Menu
        let winItem = NSMenuItem()
        mainMenu.addItem(winItem)
        let winMenu = NSMenu(title: "Fenster")
        winMenu.addItem(withTitle: "Minimieren", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(withTitle: "Schließen", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winItem.submenu = winMenu

        NSApplication.shared.mainMenu = mainMenu
    }

    @objc private func reloadWebView() {
        webView?.reload()
    }

    // MARK: - Python Discovery & Server Lifecycle

    private func findPackageRoot() -> URL? {
        let fm = FileManager.default
        if let resURL = Bundle.main.resourceURL {
            let bundled = resURL.appendingPathComponent("gehalt_at")
            if fm.fileExists(atPath: bundled.path) {
                return resURL
            }
        }

        var dir = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
        for _ in 0..<6 {
            if fm.fileExists(atPath: dir.appendingPathComponent("gehalt_at/__init__.py").path) {
                return dir
            }
            let parent = dir.deletingLastPathComponent()
            if parent.path == dir.path { break }
            dir = parent
        }
        return nil
    }

    private func findPythonExecutable(packageRoot: URL) -> String? {
        let fm = FileManager.default
        let env = ProcessInfo.processInfo.environment
        let home = fm.homeDirectoryForCurrentUser.path

        var candidates: [String] = []
        if let explicit = env["GEHALT_AT_PYTHON"], !explicit.isEmpty {
            candidates.append(explicit)
        }
        candidates.append(packageRoot.appendingPathComponent(".venv/bin/python3").path)

        if let pathVar = env["PATH"] {
            for entry in pathVar.split(separator: ":") {
                candidates.append(String(entry) + "/python3")
            }
        }

        candidates.append(contentsOf: [
            "\(home)/miniconda3/bin/python3",
            "\(home)/miniforge3/bin/python3",
            "\(home)/anaconda3/bin/python3",
            "/opt/homebrew/bin/python3",
            "/usr/local/bin/python3",
            "/usr/bin/python3",
        ])

        var seen = Set<String>()
        for candidate in candidates where seen.insert(candidate).inserted {
            guard fm.isExecutableFile(atPath: candidate) else { continue }
            if pythonSupportsDependencies(candidate) {
                return candidate
            }
        }
        return nil
    }

    private func pythonSupportsDependencies(_ pythonPath: String) -> Bool {
        let probe = Process()
        probe.executableURL = URL(fileURLWithPath: pythonPath)
        probe.arguments = ["-c", "import fastapi, uvicorn, pydantic, reportlab"]
        probe.standardOutput = Pipe()
        probe.standardError = Pipe()
        do {
            try probe.run()
            probe.waitUntilExit()
            return probe.terminationStatus == 0
        } catch {
            return false
        }
    }

    private func launchBackendAndLoadUI() {
        guard let packageRoot = findPackageRoot() else {
            showFatalAlert(
                title: "Python-Paket nicht gefunden",
                message: "Das Verzeichnis 'gehalt_at' wurde weder im App-Bundle noch im aktuellen Arbeitsverzeichnis gefunden."
            )
            return
        }

        guard let pythonPath = findPythonExecutable(packageRoot: packageRoot) else {
            showFatalAlert(
                title: "Passende Python-Umgebung fehlt",
                message: "Kein Python 3 mit installierten Paketen (fastapi, uvicorn, pydantic, reportlab) gefunden.\n\nInstallieren Sie diese via: pip install -r requirements.txt\noder setzen Sie GEHALT_AT_PYTHON."
            )
            return
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: pythonPath)
        proc.arguments = ["-u", "-m", "gehalt_at.server", "--host", "127.0.0.1", "--port", "0"]
        proc.currentDirectoryURL = packageRoot

        var env = ProcessInfo.processInfo.environment
        if let existing = env["PYTHONPATH"], !existing.isEmpty {
            env["PYTHONPATH"] = "\(packageRoot.path):\(existing)"
        } else {
            env["PYTHONPATH"] = packageRoot.path
        }
        proc.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        proc.standardOutput = stdoutPipe
        proc.standardError = stderrPipe

        stdoutPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let chunk = handle.availableData
            guard !chunk.isEmpty else { return }
            Task { @MainActor [weak self] in
                self?.consumeStdout(chunk)
            }
        }

        let timeout = DispatchWorkItem { [weak self] in
            guard let self, !self.serverReady else { return }
            let errData = stderrPipe.fileHandleForReading.availableData
            let errStr = String(data: errData, encoding: .utf8) ?? ""
            self.showFatalAlert(
                title: "Server-Start fehlgeschlagen",
                message: "Der lokale Python-Server hat nicht rechtzeitig geantwortet.\n\n\(errStr)"
            )
        }
        self.startupTimeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 12.0, execute: timeout)

        do {
            try proc.run()
            self.serverProcess = proc
        } catch {
            timeout.cancel()
            showFatalAlert(
                title: "Python konnte nicht gestartet werden",
                message: error.localizedDescription
            )
        }
    }

    private func consumeStdout(_ chunk: Data) {
        guard !serverReady else { return }
        startupBuffer.append(chunk)
        guard let text = String(data: startupBuffer, encoding: .utf8) else { return }

        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("GEHALT_AT_READY ") {
                let urlString = String(trimmed.dropFirst("GEHALT_AT_READY ".count))
                if let url = URL(string: urlString) {
                    serverReady = true
                    startupTimeoutWorkItem?.cancel()
                    serverBaseURL = url
                    webView?.load(URLRequest(url: url))
                    return
                }
            }
        }
    }

    private func stopBackend() {
        startupTimeoutWorkItem?.cancel()
        guard let proc = serverProcess, proc.isRunning else { return }
        proc.terminate()
        let deadline = Date().addingTimeInterval(1.5)
        while proc.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.05)
        }
        if proc.isRunning {
            kill(proc.processIdentifier, SIGKILL)
        }
        serverProcess = nil
    }

    private func showFatalAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "Beenden")
        alert.runModal()
        NSApplication.shared.terminate(nil)
    }

    // MARK: - WKScriptMessageHandler (Native Mac Bridge)

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == "gehaltAT",
              let body = message.body as? [String: Any],
              let action = body["action"] as? String
        else { return }

        if action == "copyText", let text = body["text"] as? String {
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(text, forType: .string)
            notifyJS(["type": "jsonCopied"])
            return
        }

        if (action == "savePDF" || action == "previewPDF"),
           let payloadObj = body["payload"],
           let payloadData = try? JSONSerialization.data(withJSONObject: payloadObj) {
            Task { @MainActor in
                await self.handlePDFAction(action: action, payloadData: payloadData)
            }
        }
    }

    private func handlePDFAction(action: String, payloadData: Data) async {
        guard let baseURL = serverBaseURL else {
            notifyJS(["type": "pdfError", "message": "Server-URL nicht bereit."])
            return
        }

        var request = URLRequest(url: baseURL.appendingPathComponent("api/payslip/pdf"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = payloadData

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                notifyJS(["type": "pdfError", "message": "PDF-Erzeugung fehlgeschlagen."])
                return
            }

            let filename = http.value(forHTTPHeaderField: "X-Payslip-Filename") ?? "Gehaltszettel.pdf"

            if action == "savePDF" {
                let panel = NSSavePanel()
                panel.allowedContentTypes = [.pdf]
                panel.canCreateDirectories = true
                panel.title = "Gehaltszettel als PDF speichern"
                panel.nameFieldStringValue = filename

                if panel.runModal() == .OK, let targetURL = panel.url {
                    try data.write(to: targetURL, options: .atomic)
                    notifyJS(["type": "pdfSaved", "filename": targetURL.lastPathComponent])
                }
            } else {
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
                try data.write(to: tempURL, options: .atomic)
                NSWorkspace.shared.open(tempURL)
                notifyJS(["type": "pdfOpened", "filename": filename])
            }
        } catch {
            notifyJS(["type": "pdfError", "message": error.localizedDescription])
        }
    }

    private func notifyJS(_ event: [String: String]) {
        guard let data = try? JSONSerialization.data(withJSONObject: event),
              let json = String(data: data, encoding: .utf8)
        else { return }
        webView?.evaluateJavaScript("window.__gehaltATBridgeCallback && window.__gehaltATBridgeCallback(\(json));")
    }
}
