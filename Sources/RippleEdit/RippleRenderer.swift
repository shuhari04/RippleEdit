import AppKit
import CoreImage
import SwiftUI

enum RippleRenderer {
    static func overlayImage(
        canvasSize: CGSize,
        currentTime: Double,
        annotations: [RippleAnnotation],
        selectedID: UUID? = nil
    ) -> NSImage? {
        guard canvasSize.width > 0, canvasSize.height > 0 else { return nil }
        let width = Int(canvasSize.width.rounded(.up))
        let height = Int(canvasSize.height.rounded(.up))
        guard
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            return nil
        }

        context.translateBy(x: 0, y: canvasSize.height)
        context.scaleBy(x: 1, y: -1)

        for annotation in annotations {
            draw(annotation: annotation, in: context, canvasSize: canvasSize, currentTime: currentTime)
            if annotation.id == selectedID {
                drawSelectionFrame(annotation: annotation, in: context, canvasSize: canvasSize)
            }
        }

        guard let cgImage = context.makeImage() else { return nil }
        return NSImage(cgImage: cgImage, size: canvasSize)
    }

    static func ciOverlayImage(
        renderSize: CGSize,
        currentTime: Double,
        annotations: [RippleAnnotation]
    ) -> CIImage? {
        guard let image = overlayImage(canvasSize: renderSize, currentTime: currentTime, annotations: annotations) else {
            return nil
        }
        guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) else {
            return nil
        }
        return CIImage(bitmapImageRep: rep)
    }

    private static func draw(
        annotation: RippleAnnotation,
        in context: CGContext,
        canvasSize: CGSize,
        currentTime: Double
    ) {
        let rect = normalizedRect(annotation: annotation, canvasSize: canvasSize)
        let style = annotation.style
        let speed = max(style.speed, 1)
        let distance = max(style.propagationDistance, 1)
        let ringDuration = distance / speed
        let stagger = ringDuration * 0.22
        let spacing = max(style.layerSpacing, 0)
        let localTime = currentTime - annotation.time

        for ringIndex in 0..<style.layerCount {
            let start = Double(ringIndex) * stagger
            let progress = (localTime - start) / ringDuration
            guard progress >= 0, progress <= 1.15 else { continue }

            let clamped = min(max(progress, 0), 1)
            let ringSpacingOffset = spacing * Double(ringIndex)
            let expandedRect = rect.insetBy(
                dx: -(distance * clamped + ringSpacingOffset) / 2,
                dy: -(distance * clamped + ringSpacingOffset) / 2
            )
            let baseAlpha = style.opacity * (1 - clamped)
            drawFeatheredStroke(
                path: ripplePath(shape: annotation.shape, rect: expandedRect, cornerRadius: style.cornerRadius),
                style: style,
                ringIndex: ringIndex,
                alpha: baseAlpha,
                progress: clamped,
                in: context
            )
        }
    }

    private static func drawSelectionFrame(
        annotation: RippleAnnotation,
        in context: CGContext,
        canvasSize: CGSize
    ) {
        let rect = normalizedRect(annotation: annotation, canvasSize: canvasSize)
        context.saveGState()
        context.setStrokeColor(NSColor.selectedControlColor.withAlphaComponent(0.9).cgColor)
        context.setLineWidth(1.5)
        context.setLineDash(phase: 0, lengths: [6, 4])
        context.stroke(rect.insetBy(dx: -8, dy: -8))

        let handleRect = CGRect(x: rect.maxX + 2, y: rect.minY - 18, width: 16, height: 16)
        context.setFillColor(NSColor.controlAccentColor.cgColor)
        context.fillEllipse(in: handleRect)
        context.restoreGState()
    }

    private static func drawFeatheredStroke(
        path: CGPath,
        style: RippleStyle,
        ringIndex: Int,
        alpha: Double,
        progress: Double,
        in context: CGContext
    ) {
        let steps = max(8, Int(style.edgeFadeWidth.rounded()) * 2)
        let baseLineWidth = max(style.lineWidth, 1)
        let saturationScale = max(0, 1 - style.saturationDecay * progress)
        let ringColor = adjustedSaturation(color: style.color.nsColor, scale: saturationScale)

        for step in 0..<steps {
            let t = Double(step) / Double(max(steps - 1, 1))
            let widthOffset = (t - 0.5) * style.edgeFadeWidth
            let normalizedDistance = abs(t - 0.5) * 2
            let visibility = edgeVisibility(
                mode: style.edgeFadeMode,
                normalizedDistance: normalizedDistance,
                signedOffset: widthOffset
            )
            let layerAlpha = alpha * visibility * (1 - 0.18 * Double(ringIndex))
            guard layerAlpha > 0.002 else { continue }

            context.saveGState()
            context.addPath(path)
            context.setStrokeColor(ringColor.withAlphaComponent(layerAlpha).cgColor)
            context.setLineWidth(max(0.5, baseLineWidth + widthOffset))
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.strokePath()
            context.restoreGState()
        }
    }

    private static func edgeVisibility(
        mode: RippleEdgeFadeMode,
        normalizedDistance: Double,
        signedOffset: Double
    ) -> Double {
        let ease = max(0, 1 - pow(normalizedDistance, 1.8))
        switch mode {
        case .both:
            return ease
        case .inner:
            return signedOffset <= 0 ? ease : 1
        case .outer:
            return signedOffset >= 0 ? ease : 1
        }
    }

    private static func adjustedSaturation(color: NSColor, scale: Double) -> NSColor {
        guard let hsb = color.usingColorSpace(.deviceRGB)?.usingColorSpace(.extendedSRGB) else { return color }
        var hue: CGFloat = 0
        var saturation: CGFloat = 0
        var brightness: CGFloat = 0
        var alpha: CGFloat = 0
        hsb.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return NSColor(
            hue: hue,
            saturation: max(0, min(1, saturation * scale)),
            brightness: brightness,
            alpha: alpha
        )
    }

    static func normalizedRect(annotation: RippleAnnotation, canvasSize: CGSize) -> CGRect {
        let size = CGSize(
            width: max(30, annotation.normalizedSize.width * canvasSize.width),
            height: max(30, annotation.normalizedSize.height * canvasSize.height)
        )
        let center = CGPoint(
            x: annotation.normalizedCenter.x * canvasSize.width,
            y: annotation.normalizedCenter.y * canvasSize.height
        )
        return CGRect(
            x: center.x - size.width / 2,
            y: center.y - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    static func ripplePath(shape: RippleShapeKind, rect: CGRect, cornerRadius: Double) -> CGPath {
        switch shape {
        case .roundedRect:
            return CGPath(
                roundedRect: rect,
                cornerWidth: min(rect.width / 2, cornerRadius),
                cornerHeight: min(rect.height / 2, cornerRadius),
                transform: nil
            )
        case .capsule:
            return CGPath(
                roundedRect: rect,
                cornerWidth: rect.height / 2,
                cornerHeight: rect.height / 2,
                transform: nil
            )
        case .circle:
            let side = min(rect.width, rect.height)
            let circleRect = CGRect(
                x: rect.midX - side / 2,
                y: rect.midY - side / 2,
                width: side,
                height: side
            )
            return CGPath(ellipseIn: circleRect, transform: nil)
        }
    }
}
