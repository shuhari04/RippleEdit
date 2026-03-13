import AVFoundation
import AppKit
import Combine
import UniformTypeIdentifiers

@MainActor
final class EditorViewModel: ObservableObject {
    @Published var videoURL: URL?
    @Published var player: AVPlayer = AVPlayer()
    @Published var duration: Double = 1
    @Published var currentTime: Double = 0
    @Published var annotations: [RippleAnnotation] = []
    @Published var selectedAnnotationID: UUID?
    @Published var inspectorVisible: Bool = false
    @Published var isExporting: Bool = false
    @Published var statusMessage: String = "Import a video to start."
    @Published var lastError: String?
    @Published var videoNaturalSize: CGSize = CGSize(width: 1920, height: 1080)

    private var timeObserverToken: Any?

    func importVideo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.movie, .mpeg4Movie, .quickTimeMovie, .avi]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.title = "Choose a video"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await loadVideo(url: url) }
    }

    func loadVideo(url: URL) async {
        do {
            let asset = AVURLAsset(url: url)
            guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                lastError = "The selected file has no video track."
                return
            }
            let duration = try await asset.load(.duration).seconds
            let naturalSize = try await track.load(.naturalSize)
            let transform = try await track.load(.preferredTransform)
            let rect = CGRect(origin: .zero, size: naturalSize).applying(transform)
            let resolvedSize = CGSize(width: abs(rect.width), height: abs(rect.height))

            guard resolvedSize.width > 1, resolvedSize.height > 1 else {
                lastError = "Unable to resolve the video dimensions."
                return
            }

            replacePlayerItem(url: url)
            videoURL = url
            self.duration = max(duration, 0.1)
            currentTime = 0
            videoNaturalSize = resolvedSize
            annotations = []
            selectedAnnotationID = nil
            inspectorVisible = false
            lastError = nil
            statusMessage = "Loaded \(url.lastPathComponent)"
        } catch {
            lastError = error.localizedDescription
        }
    }

    func replacePlayerItem(url: URL) {
        player.pause()
        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.actionAtItemEnd = .pause
        installTimeObserver()
    }

    func installTimeObserver() {
        if let timeObserverToken {
            player.removeTimeObserver(timeObserverToken)
        }
        let interval = CMTime(value: 1, timescale: 60)
        timeObserverToken = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor [weak self] in
                self?.currentTime = max(0, time.seconds)
            }
        }
    }

    func togglePlayback() {
        if player.timeControlStatus == .playing {
            player.pause()
        } else {
            player.play()
        }
    }

    func scrub(to time: Double) {
        let clamped = min(max(0, time), duration)
        currentTime = clamped
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func addAnnotation(shape: RippleShapeKind) {
        let new = RippleAnnotation(
            time: currentTime,
            normalizedCenter: CGPoint(x: 0.5, y: 0.5),
            normalizedSize: CGSize(width: 0.12, height: 0.12),
            shape: shape
        )
        annotations.append(new)
        selectedAnnotationID = new.id
        inspectorVisible = true
        statusMessage = "Added \(shape.title) ripple."
    }

    func selectAnnotation(_ id: UUID?) {
        selectedAnnotationID = id
        inspectorVisible = id != nil || inspectorVisible
    }

    func updateSelected(_ mutate: (inout RippleAnnotation) -> Void) {
        guard let id = selectedAnnotationID, let index = annotations.firstIndex(where: { $0.id == id }) else { return }
        mutate(&annotations[index])
    }

    func annotation(for id: UUID) -> RippleAnnotation? {
        annotations.first(where: { $0.id == id })
    }

    func deleteSelected() {
        guard let selectedAnnotationID else { return }
        annotations.removeAll { $0.id == selectedAnnotationID }
        self.selectedAnnotationID = annotations.last?.id
        inspectorVisible = self.selectedAnnotationID != nil
    }

    func exportVideo() {
        guard let videoURL else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.nameFieldStringValue = videoURL.deletingPathExtension().lastPathComponent + "-ripple.mp4"
        panel.title = "Export Video"
        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        isExporting = true
        statusMessage = "Exporting..."
        lastError = nil

        Task {
            do {
                try await VideoExporter.export(sourceURL: videoURL, destinationURL: destinationURL, annotations: annotations)
                statusMessage = "Exported to \(destinationURL.lastPathComponent)"
            } catch {
                lastError = error.localizedDescription
            }
            isExporting = false
        }
    }
}
