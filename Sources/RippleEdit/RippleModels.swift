import SwiftUI

enum RippleShapeKind: String, CaseIterable, Identifiable, Codable {
    case roundedRect
    case capsule
    case circle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .roundedRect: "Rounded Rectangle"
        case .capsule: "Capsule"
        case .circle: "Circle"
        }
    }

    var symbolName: String {
        switch self {
        case .roundedRect: "roundedrectangle"
        case .capsule: "capsule.portrait"
        case .circle: "circle"
        }
    }
}

enum RippleEdgeFadeMode: String, CaseIterable, Identifiable, Codable {
    case outer
    case inner
    case both

    var id: String { rawValue }

    var title: String {
        switch self {
        case .outer: "Outer"
        case .inner: "Inner"
        case .both: "Both"
        }
    }
}

struct RippleStyle: Codable, Equatable {
    var layerCount: Int = 3
    var layerSpacing: Double = 14
    var colorData: Data = CodableColor.defaultAccent.encoded
    var propagationDistance: Double = 180
    var lineWidth: Double = 18
    var edgeFadeMode: RippleEdgeFadeMode = .both
    var edgeFadeWidth: Double = 10
    var saturationDecay: Double = 0.25
    var speed: Double = 220
    var opacity: Double = 0.85
    var cornerRadius: Double = 22

    var color: CodableColor {
        get { CodableColor(data: colorData) ?? .defaultAccent }
        set { colorData = newValue.encoded }
    }
}

struct RippleAnnotation: Identifiable, Equatable {
    let id: UUID
    var time: Double
    var normalizedCenter: CGPoint
    var normalizedSize: CGSize
    var shape: RippleShapeKind
    var style: RippleStyle

    init(
        id: UUID = UUID(),
        time: Double,
        normalizedCenter: CGPoint,
        normalizedSize: CGSize,
        shape: RippleShapeKind,
        style: RippleStyle = RippleStyle()
    ) {
        self.id = id
        self.time = time
        self.normalizedCenter = normalizedCenter
        self.normalizedSize = normalizedSize
        self.shape = shape
        self.style = style
    }
}

struct CodableColor: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    static let defaultAccent = CodableColor(red: 0.1, green: 0.55, blue: 1, alpha: 1)

    init(red: Double, green: Double, blue: Double, alpha: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init?(nsColor: NSColor) {
        guard let rgb = nsColor.usingColorSpace(.deviceRGB) else { return nil }
        self.red = rgb.redComponent
        self.green = rgb.greenComponent
        self.blue = rgb.blueComponent
        self.alpha = rgb.alphaComponent
    }

    init?(data: Data) {
        guard let decoded = try? JSONDecoder().decode(CodableColor.self, from: data) else { return nil }
        self = decoded
    }

    var encoded: Data {
        (try? JSONEncoder().encode(self)) ?? Data()
    }

    var swiftUIColor: Color {
        Color(red: red, green: green, blue: blue, opacity: alpha)
    }

    var nsColor: NSColor {
        NSColor(calibratedRed: red, green: green, blue: blue, alpha: alpha)
    }
}
