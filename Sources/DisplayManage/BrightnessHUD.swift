import AppKit
import SwiftUI

/// Small on-screen indicator shown when the brightness keys are used.
final class BrightnessHUD {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private let model = HUDModel()

    func show(level: Double) {
        model.level = level
        let panel = panel ?? makePanel()
        self.panel = panel
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: f.midX - 110, y: f.minY + 120))
        }
        panel.alphaValue = 1
        panel.orderFrontRegardless()

        hideWork?.cancel()
        let work = DispatchWorkItem { [weak panel] in
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.35
                panel?.animator().alphaValue = 0
            } completionHandler: { panel?.orderOut(nil) }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    private func makePanel() -> NSPanel {
        let p = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 220, height: 56),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        p.contentView = NSHostingView(rootView: HUDView(model: model))
        return p
    }
}

@Observable
private final class HUDModel { var level: Double = 0 }

private struct HUDView: View {
    let model: HUDModel
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sun.max.fill").font(.title2)
            ProgressView(value: model.level, total: 100).progressViewStyle(.linear)
            Text("\(Int(model.level))").monospacedDigit().frame(width: 30, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .frame(width: 220, height: 56)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}
