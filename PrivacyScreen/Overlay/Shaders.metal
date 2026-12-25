//
//  Draws the overlay for one display. It can combine two effects, each of which may be off:
//
//  Dither    A fixed, very fine checkerboard (or stripes) of neutral gray. From close up you can
//            see between the gray cells. From too far away to tell the cells apart, you see the
//            content mixed with gray, so its contrast is lower.
//
//  Flicker   Every pixel is pushed toward white on one refresh and toward black on the next.
//            Which comes first differs at random from one small cell to the next. An eye averages
//            the two refreshes and the pattern cancels. A single refresh keeps the noise.
//
//  What this cannot do:
//
//  * It cannot narrow the viewing angle. Each pixel still sends its light in the same directions,
//    whatever color it shows. Narrowing that cone takes hardware, such as a louver film.
//  * Dither is a marginal effect. It takes a little reading distance away from someone further
//    back, and does nothing against someone close enough to read over your shoulder. It costs the
//    person at the keyboard the same loss of average contrast.
//  * Flicker does not hide the screen from a person looking at it, not even at a glance. Eyes
//    average over roughly 50 to 100 ms, which is several refreshes. A camera exposure that covers
//    two refreshes (1/60 s at 120 Hz) also averages the noise away, and so does merging several
//    photos or video frames. A slow LCD blurs the two refreshes together by itself, so there even
//    short exposures keep only an estimated 20 to 40% of the noise. And noise only covers the
//    picture: simple arithmetic can remove it from a single screenshot.
//
//  This only paints a transparent layer. It never reads what is on the screen.
//

#include <metal_stdlib>
using namespace metal;

// Must match OverlayUniforms in OverlayUniforms.swift field for field: ten 4-byte values.
struct OverlayUniforms {
    float ditherAlpha;        // Opacity of the gray cells, 0 to 1. 0 turns dither off.
    uint  ditherCellPixels;   // Edge of one dither cell, in pixels.
    uint  ditherPattern;      // 0 checkerboard, 1 columns, 2 rows.
    uint  ditherPhase;        // 0 or 1: which half of the cells is gray.
    float ditherGray;         // The gray itself, as an encoded value. 0.735 is half of white's light.
    float noiseAlpha;         // How far flicker pushes each pixel, 0 to 1. 0 turns flicker off.
    uint  noiseGrainPixels;   // Edge of one noise cell, in pixels.
    uint  noiseSeed;          // Any number. Must stay the same while flicker is running.
    uint  frameIndex;         // Counts frames actually drawn. Must never be worked out from a clock.
    uint  swapIntervalPairs;  // How many frame pairs a noise cell waits between two order swaps.
};

// A single triangle that covers the whole display, so no vertex buffer is needed.
// Its corners are (-1, -1), (3, -1) and (-1, 3).
vertex float4 overlayVertex(uint vertexID [[vertex_id]]) {
    float2 corner = float2((vertexID << 1) & 2, vertexID & 2);
    return float4(corner * 2.0 - 1.0, 0.0, 1.0);
}

// The column and row of the cell that a pixel belongs to.
//
// Integer division is slow on a GPU, so this divides as floats. That is still exact: `position` is
// the pixel's center, which is at least half a pixel away from every cell edge, and the rounding
// error is far smaller than that.
static uint2 cellAt(float2 position, uint cellPixels) {
    return uint2(position / float(max(cellPixels, 1u)));
}

// Scrambles a cell's position into 32 bits that look random but are the same every time.
// Any good integer hash would do. Nothing depends on these particular constants.
static uint hashOf(uint2 cell, uint seed) {
    uint h = cell.x * 0x9E3779B1u + cell.y * 0x85EBCA77u + seed;
    h = (h ^ (h >> 15)) * 0x2C1B3C6Du;
    h = (h ^ (h >> 12)) * 0x297A2D39u;
    return h ^ (h >> 15);
}

// Whether dither paints this pixel gray. Exactly half of all cells are gray.
static bool isGray(float2 position, constant OverlayUniforms &uniforms) {
    uint2 cell = cellAt(position, uniforms.ditherCellPixels);
    uint index = cell.x + cell.y;
    if (uniforms.ditherPattern == 1u) {
        index = cell.x;
    } else if (uniforms.ditherPattern == 2u) {
        index = cell.y;
    }
    return ((index + uniforms.ditherPhase) & 1u) != 0u;
}

// Whether flicker pushes this pixel toward white in this frame. Otherwise it pushes toward black.
//
// Frames are used in pairs (0 and 1, 2 and 3, ...) and the second frame of a pair is always the
// exact opposite of the first. So over a pair every pixel shows the same two values and only the
// order differs, which is why the average has no pattern in it, whatever the display's gamma. That
// works only with two noise levels. Noise with more levels would leave a visible pattern behind.
//
// An LCD reverses its drive voltage on every refresh. If a cell were always white on even
// refreshes, the voltages would not cancel, and that can leave a temporary ghost image. So each
// cell swaps its order after every `swapIntervalPairs` pairs and is balanced again after two
// intervals. A swap shows the same state twice in a row, which is a tiny twinkle, so every cell
// has its own offset. Only a sprinkling of cells swap at any moment and the screen never blinks.
//
// Counting drawn frames matters. If a refresh is missed, one state stays up a little longer and the
// alternation carries on. Working out the frame from the time could show the same state three
// times in a row.
static bool isPushedToWhite(float2 position, constant OverlayUniforms &uniforms) {
    uint hash = hashOf(cellAt(position, uniforms.noiseGrainPixels), uniforms.noiseSeed);
    uint startsWhite = hash >> 31;

    uint pair = uniforms.frameIndex / 2u;
    uint isSecondOfPair = uniforms.frameIndex & 1u;

    // Scales 16 random bits to an offset from 0 to interval - 1 without a slow division per pixel.
    // The two divisions by `interval` are the same for every pixel, so the compiler can do them once.
    uint interval = clamp(uniforms.swapIntervalPairs, 1u, 65535u);
    uint offset = ((hash & 0xFFFFu) * interval) >> 16;
    uint swaps = pair / interval + ((pair % interval + offset >= interval) ? 1u : 0u);

    return ((startsWhite + isSecondOfPair + swaps) & 1u) != 0u;
}

// Returns premultiplied color: the red, green and blue values already include the alpha.
//
// macOS blends the layer over the content in the display's encoded values:
//     result = color + (1 - alpha) * content
// Dither is `alpha` of gray on half of the cells. Flicker is `alpha` of white or black everywhere,
// laid over the dither. The same push is used for red, green and blue: with separate signs for
// each color, averaging the three channels would remove part of the noise.
fragment float4 overlayFragment(float4 position [[position]],
                                constant OverlayUniforms &uniforms [[buffer(0)]]) {
    float ditherAlpha = isGray(position.xy, uniforms) ? saturate(uniforms.ditherAlpha) : 0.0;
    float noiseAlpha = saturate(uniforms.noiseAlpha);
    float noiseLight = isPushedToWhite(position.xy, uniforms) ? 1.0 : 0.0;

    float color = noiseAlpha * noiseLight + (1.0 - noiseAlpha) * ditherAlpha * saturate(uniforms.ditherGray);
    float alpha = noiseAlpha + (1.0 - noiseAlpha) * ditherAlpha;
    return float4(float3(color), alpha);
}
