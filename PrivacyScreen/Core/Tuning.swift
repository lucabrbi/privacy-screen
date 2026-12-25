import Foundation

/// Every default number in the app, each with the reason for it.
///
/// Settings start from these values on every launch and are never saved.
enum Tuning {

    // MARK: Viewing

    /// A usual eye-to-screen distance at a desk. Pattern sizes are worked out for a user sitting here.
    static let viewingDistanceCM = 50.0

    // MARK: Dither

    /// Text stays readable head-on on first use, with room left to go stronger.
    static let ditherStrength = 0.7

    /// At full strength the masked cells are solid, which is the most this pattern can do.
    static let ditherAmplitude = 1.0

    /// Close to the 30 cycles per degree that 20/20 vision resolves, so the cells blur together at about 50 cm and beyond.
    /// Cells are whole pixels. On a MacBook Pro that makes them 2 pixels wide, which is 31 cycles per degree.
    static let ditherCyclesPerDegree = 26.0

    /// Coarser than 8, the cells hide whole letter strokes. Finer than 60, no eye can see between them, the user's included.
    static let ditherCyclesPerDegreeRange = 8.0...60.0

    /// The sRGB value that emits half the light of white, so it veils dark and bright content about equally.
    static let ditherGray: Float = 0.735

    /// The masked and clear cells trade places this often, in seconds, so that all pixels age alike. Doing it more often
    /// would only be more noticeable.
    static let ditherPhaseInterval: TimeInterval = 120

    // MARK: Flicker

    /// Weaker noise costs contrast too but hides less, so the mode starts at full strength.
    static let flickerStrength = 1.0

    /// Makes a single frame hard to read while leaving a little under half of the picture's contrast. It covers the picture
    /// and does not destroy it: simple arithmetic can take the noise out of a screenshot again.
    static let noiseAmplitude = 0.55

    /// The most noise there can be, whatever the settings and the panel say. At 1, nothing would be left of the picture for
    /// anyone, not even the panel that turns flicker off.
    static let noiseAlphaLimit = 0.8

    /// Between the stroke width and the height of small letters, in points, which is the size that hides text best.
    static let noiseGrainPoints = 2.5

    /// The web accessibility standard (WCAG) does not count balanced noise as flashing if its cells are smaller than
    /// this, in degrees of sight. It only makes a difference on large displays with few pixels.
    static let noiseGrainLimitDegrees = 0.1

    /// Each noise cell swaps its frame order after this many pairs, 4 seconds at 120 Hz: too often for an LCD cell
    /// to hold a charge, too rarely for the swaps to be noticed.
    static let swapIntervalPairs: UInt32 = 240

    /// Just below 119.88 Hz, the true rate of many displays sold as 120 Hz.
    static let minimumFlickerHz = 119.0

    /// The rate at which Low Power Mode holds the 120 Hz display of a MacBook Pro.
    static let lowPowerModeHz = 60

    /// MacBook Pro LCDs are still changing when the next refresh arrives, which washes most of the noise out of a photo.
    /// Adding more makes up for only a part of that, and any more would cost too much contrast.
    static let noiseGainSlowLCD = 1.25

    /// The reference that `noiseAmplitude` is chosen for.
    static let noiseGainFastLCD = 1.0

    /// OLED pixels switch completely within a refresh, so a little less noise does the same job.
    static let noiseGainOLED = 0.9

    // MARK: Watching for missed refreshes

    /// How often to look, in seconds: often enough to catch trouble quickly, long enough to average over 100 frames.
    static let cadenceCheckInterval: TimeInterval = 1

    /// A check sooner than this after the last one, in seconds, covers too few frames to judge.
    static let cadenceShortestCheck: TimeInterval = 0.5

    /// Seconds to ignore after flicker starts, while the window appears and the display settles at its full rate.
    static let cadenceGracePeriod: TimeInterval = 1.5

    /// The share of missed refreshes that makes a check a bad one. The same as `noiseMissedShare`, so flicker is never paused
    /// while its noise is still considered safe. An ordinary busy Mac misses about 10%, and that has to be tolerated.
    static let cadenceMissedShare = noiseMissedShare

    /// So many bad checks in a row, about as many seconds, pause flicker. There is no hurry: `FrameTally` has left out the
    /// noise long before, and brings it back sooner than a pause would. This is for trouble that lasts, so that the panel does
    /// not go on claiming an effect that is not there.
    static let cadenceBadChecks = 5

    /// Seconds without a new frame that count as a stall: one noise frame is frozen on screen.
    static let cadenceStall: TimeInterval = 0.5

    /// Seconds to wait after a first pause. A retry goes unnoticed if it fails, because noise only comes back once frames have
    /// been steady for `noiseRecoveryTime`.
    static let cadenceRetryDelay: TimeInterval = 3

    /// Each further pause doubles the wait up to this many seconds. It has to be shorter than `slownessMemory`, or a retry
    /// would start with noise on a display that is still too slow.
    static let cadenceLongestRetryDelay: TimeInterval = 24

    /// Pauses longer ago than this, in seconds, no longer make the wait longer.
    static let cadencePauseWindow: TimeInterval = 120

    /// The share of frames without noise that makes a check a bad one, if refreshes are still being missed as well.
    static let cadenceNoiselessShare = 0.5

    // MARK: Leaving out noise at once

    /// A frame counts as late when it comes this many refreshes after the last one. That is halfway between a frame that is
    /// on time and one that missed a refresh.
    static let lateFrameRefreshes = 1.5

    /// One or two late frames in a row are an ordinary hiccup.
    static let lateFramesBeforeNoiseStops = 3

    /// Noise also stops when more than this share of the refreshes was missed over about a second, even if no three late
    /// frames came in a row. A display that says 120 Hz and runs at 100 Hz misses 17%.
    static let noiseMissedShare = 0.15

    /// Seconds for which a display is remembered as slow after flicker stops there.
    static let slownessMemory: TimeInterval = 60

    /// Seconds of steady frames before noise comes back. If it came and went faster, that would be a slow flicker of its own.
    static let noiseRecoveryTime: TimeInterval = 1

    /// The share of refreshes that may be missed in that time. Lower than `noiseMissedShare`, so that noise does not come and
    /// go on a display that is right at the limit.
    static let noiseRecoveryMissedShare = 0.125

    // MARK: Breaks

    /// Seconds between break reminders, after the common advice to rest your eyes every 20 minutes.
    static let eyeBreakInterval: TimeInterval = 20 * 60

    /// A one-second tick is never this late, in seconds. A longer gap means the Mac was asleep, which was a rest.
    static let eyeBreakLongestGap: TimeInterval = 10
}
