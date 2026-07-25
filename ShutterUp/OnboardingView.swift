import SwiftUI
import WebKit
import UniformTypeIdentifiers

// MARK: - Palette definitions

struct ShutterPalette: Identifiable, Equatable {
    let id:        String
    let label:     String
    let topHex:    String
    let botHex:    String
    let accentHex: String
}

let SHUTTER_PALETTES: [ShutterPalette] = [
    ShutterPalette(id: "red",   label: "Crimson", topHex: "7a1c1c", botHex: "3d0b0b", accentHex: "c8501a"),
    ShutterPalette(id: "blue",  label: "Navy",    topHex: "0e2444", botHex: "07111f", accentHex: "2878dc"),
    ShutterPalette(id: "green", label: "Forest",  topHex: "0d2e1c", botHex: "06160d", accentHex: "22963c"),
    ShutterPalette(id: "grey",  label: "Carbon",  topHex: "1c1c1c", botHex: "090909", accentHex: "aaaaaa"),
]

// MARK: - Live preview (looping WKWebView)

struct ShutterPreviewView: NSViewRepresentable {
    var nameboardDataURL: String
    var colorName:        String

    // ─── Coordinator ────────────────────────────────────────────────────────
    class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent:       ShutterPreviewView
        var webView:      WKWebView?
        var pending:      DispatchWorkItem?
        // Tracks last-applied values so updateNSView can diff them
        var trackedColor: String
        var trackedURL:   String

        init(_ p: ShutterPreviewView) {
            parent       = p
            trackedColor = p.colorName
            trackedURL   = p.nameboardDataURL
        }

        // HTML fully loaded → start first cycle
        func webView(_ wv: WKWebView, didFinish navigation: WKNavigation!) {
            resetAndPlay(wv)
        }

        // animationDone message → schedule next loop
        func userContentController(_ ucc: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            scheduleLoop()
        }

        // ── helpers ────────────────────────────────────────────────────────

        func scheduleLoop(delay: Double = 1.0) {
            pending?.cancel()
            let item = DispatchWorkItem { [weak self] in
                guard let self, let wv = self.webView else { return }
                self.resetAndPlay(wv)
            }
            pending = item
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        }

        func resetAndPlay(_ wv: WKWebView) {
            let color = parent.colorName
            let nb    = parent.nameboardDataURL
            // Update tracked values so future diffs are accurate
            trackedColor = color
            trackedURL   = nb
            let js = """
                setColorPalette('\(color)');
                buildSlats();
                var s=document.getElementById('shutter');
                var n=document.getElementById('nameboard');
                s.style.transition='none'; s.style.transform='translateY(0%)';
                n.style.transition='none'; n.style.transform='translateY(0%)';
                n.style.opacity='1';
                setNameboard('\(nb)');
                void s.offsetHeight;
            """
            wv.evaluateJavaScript(js) { [weak wv] _, _ in
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                    wv?.evaluateJavaScript("playShutter();")
                }
            }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(context.coordinator, name: "animationDone")
        cfg.userContentController.addUserScript(
            WKUserScript(source: "window.__suppressAutoPlay = true;",
                         injectionTime: .atDocumentStart,
                         forMainFrameOnly: true)
        )
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.setValue(false, forKey: "drawsBackground")
        wv.navigationDelegate = context.coordinator
        context.coordinator.webView = wv
        if let url = Bundle.main.url(forResource: "shutter", withExtension: "html") {
            wv.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return wv
    }

    // Called every time parent view re-renders — THIS is where props update.
    func updateNSView(_ wv: WKWebView, context: Context) {
        let coord        = context.coordinator
        let colorChanged = coord.trackedColor != colorName
        let urlChanged   = coord.trackedURL   != nameboardDataURL

        // Always keep parent reference current so resetAndPlay uses latest values
        coord.parent = self

        if colorChanged {
            // Color change: cancel loop and restart immediately for instant feedback
            coord.pending?.cancel()
            coord.resetAndPlay(wv)
        } else if urlChanged {
            // Nameboard-only change: inject immediately (no need to restart animation)
            coord.trackedURL = nameboardDataURL
            wv.evaluateJavaScript(
                "if(typeof setNameboard==='function') setNameboard('\(nameboardDataURL)');"
            )
        }
    }
}

// MARK: - Drop delegate

struct PNGDropDelegate: DropDelegate {
    @Binding var isTargeted: Bool
    var onDrop: (URL) -> Void

    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.fileURL]) }
    func dropEntered(info: DropInfo)  { isTargeted = true  }
    func dropExited(info: DropInfo)   { isTargeted = false }
    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        guard let provider = info.itemProviders(for: [.fileURL]).first else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier) { item, _ in
            guard let data = item as? Data,
                  let url  = URL(dataRepresentation: data, relativeTo: nil),
                  url.pathExtension.lowercased() == "png" else { return }
            DispatchQueue.main.async { onDrop(url) }
        }
        return true
    }
}

// MARK: - Nameboard upload slot

struct NameboardUploadSlot: View {
    let image:        NSImage?
    let isTargeted:   Bool
    let onTap:        () -> Void
    let dropDelegate: PNGDropDelegate

    @State private var hovered = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(hex: "0E0E0E"))

            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(
                    isTargeted ? Color.white.opacity(0.5) :
                    (hovered   ? Color(hex: "3C3C3C") : Color(hex: "222222")),
                    style: StrokeStyle(lineWidth: 1.5, dash: image == nil ? [5, 4] : [])
                )
                .animation(.easeOut(duration: 0.15), value: hovered)
                .animation(.easeOut(duration: 0.15), value: isTargeted)

            if let img = image {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFit()
                    .padding(10)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "photo.badge.plus")
                        .font(.system(size: 20, weight: .light))
                        .foregroundColor(Color(hex: "323232"))
                    Text("Drop PNG or click to browse")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: "404040"))
                }
            }
        }
        .frame(height: 108)
        .contentShape(Rectangle())
        .onTapGesture { onTap() }
        .onDrop(of: [.fileURL], delegate: dropDelegate)
        .onHover { hovered = $0 }
        .overlay(alignment: .bottomTrailing) {
            if image != nil {
                Button(action: onTap) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Color(hex: "5A5A5A"))
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color(hex: "181818")))
                }
                .buttonStyle(.plain)
                .padding(8)
            }
        }
    }
}

// MARK: - Palette swatch (2 × 2 grid tile)

struct PaletteSwatch: View {
    let palette:    ShutterPalette
    let isSelected: Bool
    let onTap:      () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 7) {
                // Slat-texture tile
                ZStack {
                    VStack(spacing: 2) {
                        ForEach(0..<6, id: \.self) { i in
                            LinearGradient(
                                colors: [
                                    Color(hex: palette.topHex).opacity(i == 0 ? 0.7 : 1),
                                    Color(hex: palette.botHex),
                                ],
                                startPoint: .top, endPoint: .bottom
                            )
                            .frame(maxWidth: .infinity)
                            .frame(height: 9)
                            .overlay(alignment: .top) {
                                Color(hex: palette.accentHex)
                                    .opacity(0.12)
                                    .frame(height: 2)
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    // Selection or hover border
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(
                            isSelected ? Color.white.opacity(0.85) :
                            (hovered   ? Color.white.opacity(0.18) : Color.clear),
                            lineWidth: isSelected ? 1.5 : 1
                        )

                    // Checkmark overlay
                    if isSelected {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.black.opacity(0.25))
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.4), radius: 3)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 62)
                .shadow(
                    color: isSelected
                        ? Color(hex: palette.accentHex).opacity(0.35)
                        : Color.black.opacity(0.2),
                    radius: isSelected ? 10 : 4,
                    y: isSelected ? 4 : 2
                )

                // Label
                Text(palette.label)
                    .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                    .foregroundColor(isSelected ? .white : Color(hex: "5A5A5A"))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .scaleEffect((hovered && !isSelected) ? 1.03 : 1.0)
        .animation(.spring(response: 0.2, dampingFraction: 0.7), value: hovered)
        .animation(.spring(response: 0.2, dampingFraction: 0.7), value: isSelected)
    }
}

// MARK: - MacBook-style screen bezel

struct ScreenBezel<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            // Outer shell
            RoundedRectangle(cornerRadius: 16)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "282828"), Color(hex: "141414")],
                        startPoint: .top, endPoint: .bottom
                    )
                )
                .shadow(color: .black.opacity(0.65), radius: 40, y: 18)

            // Rim light
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.11), Color.white.opacity(0.02)],
                        startPoint: .top, endPoint: .bottom
                    ),
                    lineWidth: 1
                )

            VStack(spacing: 0) {
                // Top bezel — camera dot
                ZStack {
                    Circle()
                        .fill(Color(hex: "111111"))
                        .frame(width: 7, height: 7)
                        .overlay(
                            Circle().fill(Color(hex: "0A0A0A")).padding(2)
                        )
                }
                .frame(maxWidth: .infinity)
                .frame(height: 20)

                // Screen
                content()
                    .clipShape(RoundedRectangle(cornerRadius: 3))
                    .padding(.horizontal, 14)

                // Chin
                Spacer().frame(height: 14)
            }
        }
    }
}

// MARK: - Main onboarding / settings view

struct OnboardingView: View {

    /// `true`  → first-launch setup  ("Start" button, requires a nameboard pick)
    /// `false` → settings re-open    ("Save" button, pre-filled, always enabled)
    var isFirstLaunch: Bool
    var onComplete: () -> Void

    @State private var selectedURL:    URL?
    @State private var nameboardImage: NSImage?
    @State private var dataURL:        String
    @State private var selectedColor:  String
    @State private var isDropTarget:   Bool = false

    // Designated init so we can pre-fill state in settings mode
    init(isFirstLaunch: Bool = true, onComplete: @escaping () -> Void) {
        self.isFirstLaunch = isFirstLaunch
        self.onComplete    = onComplete
        let prefs = PreferencesManager.shared
        _dataURL       = State(initialValue: prefs.currentNameboardDataURL)
        _selectedColor = State(initialValue: prefs.shutterColor)
        _selectedURL   = State(initialValue: nil)
        // In settings mode pre-load the saved nameboard thumbnail
        _nameboardImage = State(
            initialValue: isFirstLaunch ? nil : NSImage(contentsOf: prefs.currentNameboardURL)
        )
    }

    var body: some View {
        HStack(spacing: 0) {
            // ── Left control panel ─────────────────────────────────────────
            leftPanel
                .frame(width: 292)

            // ── Hairline divider ───────────────────────────────────────────
            Rectangle()
                .fill(Color(hex: "1C1C1C"))
                .frame(width: 1)

            // ── Right preview panel ────────────────────────────────────────
            rightPanel
        }
        .frame(width: 840, height: 540)
        .background(Color(hex: "0A0A0A"))
    }

    // ── Left panel ──────────────────────────────────────────────────────────

    private var leftPanel: some View {
        VStack(alignment: .leading, spacing: 0) {

            // Brand
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 9) {
                    Image(systemName: "camera.aperture")
                        .font(.system(size: 17, weight: .light))
                        .foregroundColor(Color(hex: "CCCCCC"))
                    Text("ShutterUp")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                }
                Text(isFirstLaunch ? "Your screen unlock, branded." : "Customize your shutter.")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: "434343"))
                    .padding(.leading, 26)
            }
            .padding(.top, 30)
            .padding(.horizontal, 26)

            // ── Nameboard section ──────────────────────────────────────────
            VStack(alignment: .leading, spacing: 9) {
                sectionLabel("NAMEBOARD")

                NameboardUploadSlot(
                    image:       nameboardImage,
                    isTargeted:  isDropTarget,
                    onTap:       openPicker,
                    dropDelegate: PNGDropDelegate(isTargeted: $isDropTarget,
                                                  onDrop: loadNameboard)
                )
            }
            .padding(.top, 24)
            .padding(.horizontal, 26)

            // ── Color section ──────────────────────────────────────────────
            VStack(alignment: .leading, spacing: 10) {
                sectionLabel("SHUTTER COLOR")

                // 2 × 2 grid
                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 10),
                              GridItem(.flexible(), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(SHUTTER_PALETTES) { palette in
                        PaletteSwatch(
                            palette:    palette,
                            isSelected: selectedColor == palette.id,
                            onTap: {
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.75)) {
                                    selectedColor = palette.id
                                }
                            }
                        )
                    }
                }
            }
            .padding(.top, 22)
            .padding(.horizontal, 26)

            Spacer()

            // ── Start button ───────────────────────────────────────────────
            startButton
                .padding(.horizontal, 26)
                .padding(.bottom, 26)
        }
        .background(Color(hex: "0A0A0A"))
    }

    // ── Right panel ─────────────────────────────────────────────────────────

    private var rightPanel: some View {
        ZStack {
            Color(hex: "080808")

            // Subtle palette glow
            RadialGradient(
                colors: [Color(hex: accentHex).opacity(0.10), Color.clear],
                center: .center,
                startRadius: 20,
                endRadius: 280
            )
            .animation(.easeInOut(duration: 0.45), value: selectedColor)

            ScreenBezel {
                if !dataURL.isEmpty {
                    ShutterPreviewView(
                        nameboardDataURL: dataURL,
                        colorName:        selectedColor
                    )
                    .aspectRatio(16/10, contentMode: .fit)
                } else {
                    Color.black
                        .aspectRatio(16/10, contentMode: .fit)
                        .overlay(
                            VStack(spacing: 8) {
                                Image(systemName: "play.fill")
                                    .font(.system(size: 16, weight: .thin))
                                    .foregroundColor(Color(hex: "252525"))
                                Text("Live preview")
                                    .font(.system(size: 11))
                                    .foregroundColor(Color(hex: "303030"))
                            }
                        )
                }
            }
            .frame(width: 460, height: 316)
        }
    }

    // ── Sub-components ───────────────────────────────────────────────────────

    private var accentHex: String {
        SHUTTER_PALETTES.first { $0.id == selectedColor }?.accentHex ?? "888888"
    }

    @ViewBuilder
    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold))
            .tracking(1.6)
            .foregroundColor(Color(hex: "363636"))
    }

    private var startButton: some View {
        // First-launch: requires a nameboard to be picked
        // Settings mode: always enabled (saves current nameboard + color)
        let ready = !isFirstLaunch || selectedURL != nil
        let label = isFirstLaunch ? "Start" : "Save"
        let icon  = isFirstLaunch ? "arrow.right" : "checkmark"
        return Button(action: handleStart) {
            HStack(spacing: 6) {
                Text(label)
                    .font(.system(size: 13, weight: .semibold))
                Image(systemName: icon)
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundColor(ready ? Color(hex: "0A0A0A") : Color(hex: "2A2A2A"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(ready ? Color.white : Color(hex: "151515"))
            )
        }
        .buttonStyle(.plain)
        .disabled(!ready)
        .animation(.easeInOut(duration: 0.15), value: ready)
    }

    // ── Actions ──────────────────────────────────────────────────────────────

    private func openPicker() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png]
        panel.allowsMultipleSelection = false
        panel.title  = "Choose your nameboard PNG"
        panel.prompt = "Use This"
        if panel.runModal() == .OK, let url = panel.url { loadNameboard(from: url) }
    }

    private func loadNameboard(from url: URL) {
        guard let img = NSImage(contentsOf: url) else { return }
        selectedURL    = url
        nameboardImage = img
        dataURL        = PreferencesManager.shared.dataURL(for: url)
    }

    private func handleStart() {
        let prefs = PreferencesManager.shared
        // Save nameboard only if a new one was picked
        if let url = selectedURL {
            do {
                try prefs.saveNameboard(from: url)
            } catch {
                NSLog("ShutterUp: failed to save nameboard — %@", error.localizedDescription)
                return
            }
        }
        // Always persist color and completion flag
        prefs.shutterColor = selectedColor
        prefs.hasCompletedOnboarding = true
        if isFirstLaunch { LoginItemManager.register() }
        onComplete()
    }
}

// MARK: - Color hex init

extension Color {
    init(hex: String) {
        let h = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: h).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch h.count {
        case 3:  (a,r,g,b) = (255,(int>>8)*17,(int>>4 & 0xF)*17,(int & 0xF)*17)
        case 6:  (a,r,g,b) = (255,int>>16,int>>8 & 0xFF,int & 0xFF)
        case 8:  (a,r,g,b) = (int>>24,int>>16 & 0xFF,int>>8 & 0xFF,int & 0xFF)
        default: (a,r,g,b) = (255,0,0,0)
        }
        self.init(.sRGB,
                  red:     Double(r)/255,
                  green:   Double(g)/255,
                  blue:    Double(b)/255,
                  opacity: Double(a)/255)
    }
}
