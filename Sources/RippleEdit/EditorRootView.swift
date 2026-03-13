import AVKit
import AppKit
import SwiftUI

struct EditorRootView: View {
    @StateObject private var vm = EditorViewModel()

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()

            HStack(spacing: 0) {
                previewAndTimeline
                if vm.inspectorVisible {
                    Divider()
                    inspector
                        .frame(width: 320)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .animation(.snappy(duration: 0.22), value: vm.inspectorVisible)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Text("RippleEdit")
                .font(.system(size: 19, weight: .semibold, design: .rounded))

            Button("Import Video") {
                vm.importVideo()
            }
            .buttonStyle(.borderedProminent)

            Spacer()

            if vm.isExporting {
                ProgressView()
                    .controlSize(.small)
            }

            Button {
                vm.inspectorVisible.toggle()
            } label: {
                Image(systemName: "paintbrush")
            }
            .help("Format & Style")
            .buttonStyle(.borderless)

            Menu {
                ForEach(RippleShapeKind.allCases) { kind in
                    Button {
                        vm.addAnnotation(shape: kind)
                    } label: {
                        Label(kind.title, systemImage: kind.symbolName)
                    }
                    .disabled(vm.videoURL == nil)
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .semibold))
            }
            .menuStyle(.borderlessButton)

            Button("Export") {
                vm.exportVideo()
            }
            .buttonStyle(.bordered)
            .disabled(vm.videoURL == nil || vm.isExporting)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    private var previewAndTimeline: some View {
        VStack(spacing: 0) {
            PreviewSurfaceView(vm: vm)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            TimelineView(vm: vm)
                .frame(height: 170)
        }
    }

    private var inspector: some View {
        RippleInspectorView(vm: vm)
    }
}

private struct PreviewSurfaceView: View {
    @ObservedObject var vm: EditorViewModel

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))

            if vm.videoURL == nil {
                VStack(spacing: 14) {
                    Image(systemName: "video.badge.plus")
                        .font(.system(size: 34))
                        .foregroundStyle(.secondary)
                    Text("Import a Product Demo Clip")
                        .font(.title3.weight(.semibold))
                    Text("Place ripples on the preview, adjust them on the timeline, and export a polished intro video.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                }
            } else {
                GeometryReader { geo in
                    let frame = fittedVideoFrame(videoSize: vm.videoNaturalSize, in: geo.size)
                    ZStack {
                        PlayerContainerView(player: vm.player)
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .frame(width: frame.width, height: frame.height)
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)

                        if let overlay = RippleRenderer.overlayImage(
                            canvasSize: frame,
                            currentTime: vm.currentTime,
                            annotations: vm.annotations,
                            selectedID: vm.selectedAnnotationID
                        ) {
                            Image(nsImage: overlay)
                                .resizable()
                                .frame(width: frame.width, height: frame.height)
                                .position(x: geo.size.width / 2, y: geo.size.height / 2)
                                .allowsHitTesting(false)
                        }

                        ForEach(vm.annotations) { annotation in
                            EditableRippleOverlay(
                                annotation: annotation,
                                frameSize: frame,
                                isSelected: annotation.id == vm.selectedAnnotationID,
                                onSelect: {
                                    vm.selectAnnotation(annotation.id)
                                },
                                onChange: { updated in
                                    vm.updateSelected { current in
                                        if current.id == updated.id {
                                            current = updated
                                        }
                                    }
                                }
                            )
                            .frame(width: frame.width, height: frame.height)
                            .position(x: geo.size.width / 2, y: geo.size.height / 2)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(24)
            }
        }
        .padding(20)
        .overlay(alignment: .bottomLeading) {
            if vm.videoURL != nil {
                Text(vm.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 20)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if let error = vm.lastError {
                Text(error)
                    .font(.caption)
                    .padding(10)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(20)
            }
        }
    }

    private func fittedVideoFrame(videoSize: CGSize, in container: CGSize) -> CGSize {
        guard videoSize.width > 0, videoSize.height > 0 else { return .zero }
        let aspect = videoSize.width / videoSize.height
        let maxWidth = max(100, container.width - 40)
        let maxHeight = max(100, container.height - 40)
        if maxWidth / maxHeight > aspect {
            return CGSize(width: maxHeight * aspect, height: maxHeight)
        } else {
            return CGSize(width: maxWidth, height: maxWidth / aspect)
        }
    }
}

private struct PlayerContainerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.videoGravity = .resizeAspect
        view.showsFullScreenToggleButton = false
        view.player = player
        return view
    }

    func updateNSView(_ nsView: AVPlayerView, context: Context) {
        if nsView.player !== player {
            nsView.player = player
        }
    }
}

private struct EditableRippleOverlay: View {
    let annotation: RippleAnnotation
    let frameSize: CGSize
    let isSelected: Bool
    let onSelect: () -> Void
    let onChange: (RippleAnnotation) -> Void

    var body: some View {
        let rect = currentRect

        ZStack(alignment: .bottomTrailing) {
            Rectangle()
                .fill(Color.clear)
                .contentShape(Rectangle())
                .frame(width: rect.width + 24, height: rect.height + 24)
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Color.accentColor.opacity(0.85), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    }
                }
                .gesture(dragGesture)
                .onTapGesture {
                    onSelect()
                }

            if isSelected {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 14, height: 14)
                    .padding(3)
                    .gesture(resizeGesture)
            }
        }
        .frame(width: rect.width + 24, height: rect.height + 24)
        .position(x: rect.midX, y: rect.midY)
    }

    private var currentRect: CGRect {
        RippleRenderer.normalizedRect(annotation: annotation, canvasSize: frameSize)
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                onSelect()
                var updated = annotation
                let rect = currentRect
                let nextX = min(max(0, rect.midX + value.translation.width), frameSize.width)
                let nextY = min(max(0, rect.midY + value.translation.height), frameSize.height)
                updated.normalizedCenter = CGPoint(x: nextX / frameSize.width, y: nextY / frameSize.height)
                onChange(updated)
            }
    }

    private var resizeGesture: some Gesture {
        DragGesture()
            .onChanged { value in
                onSelect()
                var updated = annotation
                let rect = currentRect
                let nextWidth = max(36, rect.width + value.translation.width)
                let nextHeight = max(36, rect.height + value.translation.height)
                updated.normalizedSize = CGSize(width: nextWidth / frameSize.width, height: nextHeight / frameSize.height)
                onChange(updated)
            }
    }
}

private struct TimelineView: View {
    @ObservedObject var vm: EditorViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Timeline")
                    .font(.headline)
                Button {
                    vm.togglePlayback()
                } label: {
                    Image(systemName: vm.player.timeControlStatus == .playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.borderless)
                .background(
                    Circle()
                        .fill(Color(nsColor: .controlBackgroundColor))
                )
                .disabled(vm.videoURL == nil)
                Spacer()
                Text(timeText(vm.currentTime) + " / " + timeText(vm.duration))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))

                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(LinearGradient(colors: [.accentColor.opacity(0.18), .accentColor.opacity(0.02)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(4, geo.size.width * CGFloat(vm.currentTime / max(vm.duration, 0.01))))

                    ForEach(vm.annotations) { annotation in
                        RippleTimelineMarker(
                            annotation: annotation,
                            duration: vm.duration,
                            trackWidth: geo.size.width,
                            selected: annotation.id == vm.selectedAnnotationID,
                            onSelect: {
                                vm.selectAnnotation(annotation.id)
                            },
                            onMove: { newTime in
                                vm.selectAnnotation(annotation.id)
                                vm.updateSelected { current in
                                    current.time = min(max(0, newTime), vm.duration)
                                }
                            }
                        )
                    }

                    Rectangle()
                        .fill(Color.primary.opacity(0.9))
                        .frame(width: 2)
                        .offset(x: geo.size.width * CGFloat(vm.currentTime / max(vm.duration, 0.01)))
                }
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let progress = min(max(0, value.location.x / max(geo.size.width, 1)), 1)
                            vm.scrub(to: vm.duration * progress)
                        }
                )
            }
            .frame(height: 64)

            HStack(spacing: 10) {
                Button {
                    vm.addAnnotation(shape: .circle)
                } label: {
                    Label("Quick Add", systemImage: "sparkles")
                }
                .disabled(vm.videoURL == nil)

                Button(role: .destructive) {
                    vm.deleteSelected()
                } label: {
                    Label("Delete Selected", systemImage: "trash")
                }
                .disabled(vm.selectedAnnotationID == nil)

                Spacer()
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func timeText(_ value: Double) -> String {
        let total = Int(value.rounded(.down))
        let minutes = total / 60
        let seconds = total % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

private struct RippleTimelineMarker: View {
    let annotation: RippleAnnotation
    let duration: Double
    let trackWidth: CGFloat
    let selected: Bool
    let onSelect: () -> Void
    let onMove: (Double) -> Void
    @State private var dragStartTime: Double?

    var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(selected ? Color.accentColor : annotation.style.color.swiftUIColor.opacity(0.85))
            .frame(width: 18, height: selected ? 40 : 28)
            .overlay {
                Image(systemName: annotation.shape.symbolName)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
            }
            .position(x: positionX, y: 32)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if dragStartTime == nil {
                            dragStartTime = annotation.time
                        }
                        let startTime = dragStartTime ?? annotation.time
                        let start = trackWidth * CGFloat(startTime / max(duration, 0.01))
                        let nextX = min(max(0, start + value.translation.width), trackWidth)
                        onMove(duration * Double(nextX / max(trackWidth, 1)))
                    }
                    .onEnded { _ in
                        dragStartTime = nil
                    }
            )
            .onTapGesture {
                onSelect()
            }
    }

    private var positionX: CGFloat {
        trackWidth * CGFloat(annotation.time / max(duration, 0.01))
    }
}

private struct RippleInspectorView: View {
    @ObservedObject var vm: EditorViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Format & Style")
                            .font(.title3.weight(.semibold))
                        Text("Tune the selected ripple and export-ready animation.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                if let annotation = selectedAnnotation {
                    Group {
                        labeledRow("Shape") {
                            Picker("Shape", selection: binding(\.shape, fallback: annotation.shape)) {
                                ForEach(RippleShapeKind.allCases) { shape in
                                    Text(shape.title).tag(shape)
                                }
                            }
                            .labelsHidden()
                        }

                        if annotation.shape == .roundedRect {
                            slider("Corner Radius", value: styleBinding(\.cornerRadius, fallback: annotation.style.cornerRadius), range: 2...80, format: "%.0f pt")
                        }

                        stepper("Ripple Layers", value: styleBinding(\.layerCount, fallback: annotation.style.layerCount), range: 1...8)
                        slider("Layer Spacing", value: styleBinding(\.layerSpacing, fallback: annotation.style.layerSpacing), range: 0...80, format: "%.0f pt")

                        labeledRow("Ripple Color") {
                            ColorPicker("", selection: colorBinding(annotation: annotation), supportsOpacity: false)
                                .labelsHidden()
                        }

                        slider("Propagation Distance", value: styleBinding(\.propagationDistance, fallback: annotation.style.propagationDistance), range: 20...420, format: "%.0f pt")
                        slider("Ripple Width", value: styleBinding(\.lineWidth, fallback: annotation.style.lineWidth), range: 1...42, format: "%.0f pt")

                        labeledRow("Edge Fade Mode") {
                            Picker("Edge Fade Mode", selection: styleBinding(\.edgeFadeMode, fallback: annotation.style.edgeFadeMode)) {
                                ForEach(RippleEdgeFadeMode.allCases) { mode in
                                    Text(mode.title).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                        }

                        slider("Edge Fade Width", value: styleBinding(\.edgeFadeWidth, fallback: annotation.style.edgeFadeWidth), range: 0...40, format: "%.0f pt")
                        slider("Saturation Decay", value: styleBinding(\.saturationDecay, fallback: annotation.style.saturationDecay), range: 0...1, format: "%.2f")
                        slider("Spread Speed", value: styleBinding(\.speed, fallback: annotation.style.speed), range: 30...520, format: "%.0f pt/s")
                        slider("Opacity", value: styleBinding(\.opacity, fallback: annotation.style.opacity), range: 0.05...1, format: "%.2f")
                    }
                } else {
                    Text("Select a ripple in the preview or timeline to edit it.")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    private var selectedAnnotation: RippleAnnotation? {
        guard let id = vm.selectedAnnotationID else { return nil }
        return vm.annotation(for: id)
    }

    private func labeledRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            content()
        }
    }

    private func slider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        format: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: format, value.wrappedValue))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Slider(value: value, in: range)
        }
    }

    private func stepper(
        _ title: String,
        value: Binding<Int>,
        range: ClosedRange<Int>
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(value.wrappedValue)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Stepper("", value: value, in: range)
                .labelsHidden()
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<RippleAnnotation, Value>, fallback: Value) -> Binding<Value> {
        Binding(
            get: { selectedAnnotation?[keyPath: keyPath] ?? fallback },
            set: { newValue in
                vm.updateSelected { annotation in
                    annotation[keyPath: keyPath] = newValue
                }
            }
        )
    }

    private func styleBinding<Value>(_ keyPath: WritableKeyPath<RippleStyle, Value>, fallback: Value) -> Binding<Value> {
        Binding(
            get: { selectedAnnotation?.style[keyPath: keyPath] ?? fallback },
            set: { newValue in
                vm.updateSelected { annotation in
                    annotation.style[keyPath: keyPath] = newValue
                }
            }
        )
    }

    private func colorBinding(annotation: RippleAnnotation) -> Binding<Color> {
        Binding(
            get: { selectedAnnotation?.style.color.swiftUIColor ?? annotation.style.color.swiftUIColor },
            set: { color in
                let nsColor = NSColor(color)
                if let codable = CodableColor(nsColor: nsColor) {
                    vm.updateSelected { current in
                        current.style.color = codable
                    }
                }
            }
        )
    }
}
