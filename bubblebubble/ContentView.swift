import SwiftUI

struct ContentView: View {
    @StateObject private var studio = Studio()

    var body: some View {
        ZStack(alignment: .bottom) {
            ARContainer(studio: studio)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                if let message = studio.message {
                    Text(message)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                panel
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
            .animation(.easeInOut(duration: 0.25), value: studio.phase)
            .animation(.easeInOut(duration: 0.25), value: studio.controlsVisible)
            .animation(.easeInOut(duration: 0.25), value: studio.message)
        }
    }

    @ViewBuilder
    private var panel: some View {
        switch studio.phase {
        case .finding:
            StepCard(
                step: "Step 1 of 2",
                title: "Find a surface",
                detail: "Point at a wall, a table, or a book cover and move the phone slowly."
            )
        case .ready:
            StepCard(
                step: "Step 2 of 2",
                title: "Tap the corner",
                detail: "Tap where the circles should start. They spread toward the middle of your view."
            )
        case .drawing:
            if studio.controlsVisible {
                DrawingControls(studio: studio)
            }
        }
    }
}

private struct StepCard: View {
    let step: String
    let title: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(step)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            Text(detail)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct DrawingControls: View {
    @ObservedObject var studio: Studio

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(studio.finished ? "All filled in" : "\(studio.count) circles")
                    .font(.subheadline.monospacedDigit())
                Spacer()
                Text("Twist to line up, pinch to resize")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            HStack(spacing: 10) {
                Image(systemName: "tortoise")
                    .foregroundStyle(.secondary)
                Slider(value: $studio.pace, in: 0...1)
                    .accessibilityLabel("Pace")
                Image(systemName: "hare")
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                Button {
                    studio.paused.toggle()
                } label: {
                    Label(studio.paused ? "Resume" : "Pause",
                          systemImage: studio.paused ? "play.fill" : "pause.fill")
                }

                Button {
                    studio.chalk.toggle()
                } label: {
                    Label(studio.chalk ? "Chalk" : "Pencil",
                          systemImage: studio.chalk ? "scribble" : "pencil")
                }

                Spacer()

                Button(role: .destructive) {
                    studio.startOver()
                } label: {
                    Label("Start over", systemImage: "arrow.counterclockwise")
                        .labelStyle(.iconOnly)
                }
                .accessibilityLabel("Start over")
            }
            .buttonStyle(.bordered)
            .font(.subheadline)

            Text("Tap anywhere to hide these controls.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct ARContainer: UIViewControllerRepresentable {
    let studio: Studio

    func makeUIViewController(context: Context) -> ARController {
        ARController(studio: studio)
    }

    func updateUIViewController(_ uiViewController: ARController, context: Context) {}
}
