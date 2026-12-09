import AppKit
import SwiftUI

/// Small on-screen indicator shown when the brightness keys are used.
final class BrightnessHUD {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    /// Bumped on every show, so a fade-out that started earlier never hides a fresh HUD.
    private var generation = 0
    private let model = HUDModel()

    func show(level: Double) {
        // Update without implicit animation so the bar follows key repeat instantly.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { model.level = level }

        generation += 1
        let panel = panel ?? makePanel()
        self.panel = panel

        if !panel.isVisible, let screen = NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: f.midX - panel.frame.width / 2, y: f.minY + 120))
        }
        // Cancel any running fade by snapping alpha back immediately.
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0
            panel.animator().alphaValue = 1
        }
        panel.orderFrontRegardless()

        hideWork?.cancel()
        let token = generation
        let work = DispatchWorkItem { [weak self, weak panel] in
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.3
                panel?.animator().alphaValue = 0
            } completionHandler: {
                guard self?.generation == token else { return }
                panel?.orderOut(nil)
            }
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
        p.animationBehavior = .none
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
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.primary.opacity(0.15))
                    Capsule().fill(.primary)
                        .frame(width: max(6, geo.size.width * model.level / 100))
                }
            }
            .frame(height: 6)
            Text("\(Int(model.level.rounded()))")
                .monospacedDigit().frame(width: 30, alignment: .trailing)
        }
        .padding(.horizontal, 16)
        .frame(width: 220, height: 56)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .animation(nil, value: model.level)
    }
}
