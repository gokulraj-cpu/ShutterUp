import Cocoa
import WebKit
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate {

    // MARK: - Ivars

    private var statusItem:       NSStatusItem!
    private var shutterWindow:    NSWindow!
    private var webView:          WKWebView!

    private var pageLoaded  = false   // HTML + scripts are ready
    private var readyToShow = false   // prepareForNext() has completed

    private var onboardingWindow: NSWindow?
    private var settingsWindow:   NSWindow?

    // MARK: - Launch

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupMenuBar()
        setupShutterWindow()
        loadHTML()

        // Distributed notifications for lock / unlock
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(self,
                        selector: #selector(screenDidLock),
                        name:     NSNotification.Name("com.apple.screenIsLocked"),
                        object:   nil)
        dnc.addObserver(self,
                        selector: #selector(screenDidUnlock),
                        name:     NSNotification.Name("com.apple.screenIsUnlocked"),
                        object:   nil)

        if !PreferencesManager.shared.hasCompletedOnboarding {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                self.showOnboarding()
            }
        }
    }

    // MARK: - Menu Bar

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let img = NSImage(systemSymbolName: "camera.aperture",
                              accessibilityDescription: "ShutterUp")
            img?.isTemplate = true
            button.image = img
        }
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()

        // Main settings window
        menu.addItem(menuItem("Open ShutterUp…", #selector(openSettings)))

        menu.addItem(.separator())

        // Quick preview
        menu.addItem(menuItem("Preview Shutter", #selector(previewShutter)))

        menu.addItem(.separator())

        // Reset
        menu.addItem(menuItem("Reset Setup…", #selector(resetSetup)))

        menu.addItem(.separator())

        // Quit
        menu.addItem(menuItem("Quit ShutterUp", #selector(NSApplication.terminate(_:))))

        statusItem.menu = menu
    }

    private func menuItem(_ title: String, _ selector: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        return item
    }

    // MARK: - Onboarding

    private func showOnboarding() {
        let view    = OnboardingView { self.onboardingDidComplete() }
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(x: 0, y: 0, width: 840, height: 540)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 840, height: 540),
            styleMask:   [.titled, .closable, .fullSizeContentView],
            backing:     .buffered,
            defer:       false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isMovableByWindowBackground = true
        window.contentView = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindow = window
    }

    private func onboardingDidComplete() {
        onboardingWindow?.close()
        onboardingWindow = nil
        rebuildMenu()
        injectNameboard()
        injectColor()
    }

    // MARK: - Settings window (re-open after first launch)

    @objc private func openSettings() {
        // If already open, bring to front
        if let w = settingsWindow, w.isVisible {
            w.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let view    = OnboardingView(isFirstLaunch: false) { self.settingsDidSave() }
        let hosting = NSHostingView(rootView: view)
        hosting.frame = NSRect(x: 0, y: 0, width: 840, height: 540)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 840, height: 540),
            styleMask:   [.titled, .closable, .fullSizeContentView],
            backing:     .buffered,
            defer:       false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.standardWindowButton(.miniaturizeButton)?.isHidden = true
        window.standardWindowButton(.zoomButton)?.isHidden = true
        window.isMovableByWindowBackground = true
        window.contentView = hosting
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow = window
    }

    private func settingsDidSave() {
        settingsWindow?.close()
        settingsWindow = nil
        rebuildMenu()
        injectNameboard()
        injectColor()
        // Rebuild shutter slats with updated color
        webView.evaluateJavaScript("""
            if(typeof setColorPalette==='function') {
                setColorPalette('\(PreferencesManager.shared.shutterColor)');
                buildSlats();
            }
        """)
    }

    // MARK: - Shutter window + WebView

    private func setupShutterWindow() {
        guard let screen = NSScreen.main else { return }

        let window = NSWindow(
            contentRect: screen.frame,
            styleMask:   .borderless,
            backing:     .buffered,
            defer:       false
        )
        window.level             = .init(rawValue: Int(CGShieldingWindowLevel()))
        window.isOpaque          = false
        window.hasShadow         = false
        window.backgroundColor   = .clear
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.ignoresMouseEvents = true

        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(self, name: "animationDone")
        cfg.userContentController.addUserScript(
            WKUserScript(source: "window.__suppressAutoPlay = true;",
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true)
        )

        let wv = WKWebView(frame: window.contentView!.bounds, configuration: cfg)
        wv.autoresizingMask  = [.width, .height]
        wv.setValue(false, forKey: "drawsBackground")
        wv.navigationDelegate = self
        window.contentView?.addSubview(wv)

        shutterWindow = window
        webView = wv
    }

    private func loadHTML() {
        guard let url = Bundle.main.url(forResource: "shutter", withExtension: "html") else { return }
        webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        pageLoaded = true
        injectColor()
        injectNameboard()
        prepareForNext()
    }

    // MARK: - Injection helpers

    private func injectNameboard() {
        let url = PreferencesManager.shared.currentNameboardDataURL
        guard !url.isEmpty else { return }
        webView.evaluateJavaScript(
            "if(typeof setNameboard==='function') setNameboard('\(url)');"
        )
    }

    private func injectColor() {
        let color = PreferencesManager.shared.shutterColor
        webView.evaluateJavaScript(
            "if(typeof setColorPalette==='function') setColorPalette('\(color)');"
        )
    }

    // Reset shutter to fully-closed state ready for the next unlock
    private func prepareForNext() {
        webView.evaluateJavaScript("""
            buildSlats();
            var s = document.getElementById('shutter');
            var n = document.getElementById('nameboard');
            s.style.transition = 'none';
            s.style.transform  = 'translateY(0%)';
            n.style.transition = 'none';
            n.style.transform  = 'translateY(0%)';
            n.style.opacity    = '1';
            void s.offsetHeight;
        """) { [weak self] _, _ in
            self?.readyToShow = true
        }
    }

    // MARK: - Screen lock / unlock

    // On lock: make the shutter window visible (already in "down" state)
    @objc private func screenDidLock() {
        DispatchQueue.main.async { self.presentShutter() }
    }

    private func presentShutter() {
        guard pageLoaded, readyToShow else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.presentShutter() }
            return
        }
        shutterWindow.orderFrontRegardless()
    }

    // On unlock: roll the shutter up
    @objc private func screenDidUnlock() {
        DispatchQueue.main.async { self.playFullOpen() }
    }

    private func playFullOpen() {
        // Window should already be visible from screenDidLock.
        // If not (e.g. first unlock ever), show it now.
        if !shutterWindow.isVisible {
            guard pageLoaded, readyToShow else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.playFullOpen() }
                return
            }
            shutterWindow.orderFrontRegardless()
        }
        readyToShow = false
        webView.evaluateJavaScript("playShutter();")
    }

    // MARK: - WKScriptMessageHandler

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        DispatchQueue.main.async { self.hideShutter() }
    }

    private func hideShutter() {
        shutterWindow.orderOut(nil)
        injectColor()      // Refresh in case it was changed while shutter was open
        prepareForNext()
    }

    // MARK: - Menu actions

    @objc private func previewShutter() {
        guard pageLoaded, readyToShow else { return }
        readyToShow = false
        shutterWindow.orderFrontRegardless()
        webView.evaluateJavaScript("playShutter();")
    }

    @objc private func resetSetup() {
        let alert = NSAlert()
        alert.messageText     = "Reset ShutterUp?"
        alert.informativeText = "The setup window will appear on next launch."
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        alert.alertStyle = .warning
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        PreferencesManager.shared.resetOnboarding()
        LoginItemManager.unregister()
        NSApp.terminate(nil)
    }
}
