import AppKit
import BatonKit
import SwiftUI

/// A secret is always typed hidden. "Show" reveals only its two ends, never all of it.
struct SecretEntry: View {
    var kind: AccountKind
    @Binding var secret: String
    @State private var showsEnds = false

    var body: some View {
        HStack(spacing: 8) {
            SecureField(kind == .apiKey ? "API key" : "Token", text: $secret, prompt: Text("Paste it here"))
            Button(showsEnds ? "Hide" : "Show both ends", systemImage: showsEnds ? "eye.slash" : "eye") { showsEnds.toggle() }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(secret.isEmpty)
                .help(showsEnds ? "Hide" : "Show the start and the last 3 characters")
        }
        .background(CaptureShield())
        if showsEnds, !secret.isEmpty {
            LabeledContent("Pasted") { Text(SecretText.masked(secret)).monospaced().textSelection(.disabled) }
        }
        if let problem = SecretText.problem(secret, kind: kind) {
            Label(problem, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.orange)
        }
    }
}

/// Asks macOS to leave this window out of screenshots, recordings and screen sharing.
/// Newer capture tools may ignore the request, which is why the secret itself is never drawn in full.
struct CaptureShield: NSViewRepresentable {
    final class Shield: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            #if DEBUG
            // Only debug builds can be filmed, for demos with made-up secrets.
            if ProcessInfo.processInfo.environment["BATON_ALLOW_CAPTURE"] == "1" { return }
            #endif
            window?.sharingType = .none
        }
    }

    func makeNSView(context: Context) -> Shield { Shield() }
    func updateNSView(_ view: Shield, context: Context) {}
}
