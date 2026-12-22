import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI

/// The cover's most vivid colour (nil for greyscale), a blurred copy for the background, and the cover itself.
func coverArt(_ address: String) async -> (tint: Color?, blurred: CGImage?, cover: CGImage?) {
    guard let url = URL(string: address), url.scheme == "https",
          let (data, _) = try? await URLSession.shared.data(from: url),
          let image = NSBitmapImageRep(data: data) else { return (nil, nil, nil) }
    var best: (score: Double, hue: Double, saturation: Double) = (0.12, 0, 0)
    for x in stride(from: 0, to: image.pixelsWide, by: max(1, image.pixelsWide / 24)) {
        for y in stride(from: 0, to: image.pixelsHigh, by: max(1, image.pixelsHigh / 24)) {
            guard let c = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            let score = c.saturationComponent * c.brightnessComponent
            if score > best.score { best = (score, c.hueComponent, c.saturationComponent) }
        }
    }
    let tint = best.saturation == 0 ? nil : Color(hue: best.hue, saturation: min(0.65, best.saturation), brightness: 1)
    var blurred: CGImage?
    if let input = CIImage(data: data) {
        let filter = CIFilter.gaussianBlur()
        filter.inputImage = input.clampedToExtent()
        filter.radius = Float(input.extent.width / 14)
        blurred = filter.outputImage.flatMap { CIContext().createCGImage($0, from: input.extent) }
    }
    return (tint, blurred, image.cgImage)
}
