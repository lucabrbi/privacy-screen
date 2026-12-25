import Foundation

/// The values the shader needs for one frame.
///
/// `Shaders.metal` declares the same struct. Both have the same ten 4-byte fields in the same order, and nothing checks
/// that, so always change them together.
struct OverlayUniforms {
    var ditherAlpha: Float
    var ditherCellPixels: UInt32
    var ditherPattern: UInt32
    var ditherPhase: UInt32
    var ditherGray: Float
    var noiseAlpha: Float
    var noiseGrainPixels: UInt32
    var noiseSeed: UInt32
    var frameIndex: UInt32
    var swapIntervalPairs: UInt32

    init(recipe: OverlayRecipe, showsNoise: Bool, noiseSeed: UInt32, frameIndex: UInt32) {
        ditherAlpha = recipe.ditherAlpha
        ditherCellPixels = recipe.ditherCellPixels
        ditherPattern = recipe.ditherPattern.rawValue
        ditherPhase = recipe.ditherPhase
        ditherGray = Tuning.ditherGray
        noiseAlpha = showsNoise ? recipe.noiseAlpha : 0
        noiseGrainPixels = recipe.noiseGrainPixels / recipe.enlargement
        self.noiseSeed = noiseSeed
        self.frameIndex = frameIndex
        swapIntervalPairs = Tuning.swapIntervalPairs
    }
}

extension OverlayRecipe {

    /// The size in pixels to draw at. macOS stretches the result over the whole display.
    func drawingSize(displaySize: CGSize) -> CGSize {
        // Nothing looks the same at any size, and a single pixel frees the memory that the last picture took.
        guard !isIdle else { return CGSize(width: 1, height: 1) }
        let scale = CGFloat(enlargement)
        // A display that is just being connected can have no size yet, and Metal refuses to draw a picture without one.
        return CGSize(
            width: max(1, (displaySize.width / scale).rounded(.up)),
            height: max(1, (displaySize.height / scale).rounded(.up))
        )
    }

    /// How many display pixels one drawn pixel covers in each direction.
    ///
    /// Noise alone has the same value all over a cell, so one pixel per cell is enough. That takes a fraction of the
    /// memory and fewer refreshes are missed. Dither has finer cells, so it needs every pixel of the display.
    fileprivate var enlargement: UInt32 {
        ditherAlpha > 0 ? 1 : max(1, noiseGrainPixels)
    }
}
