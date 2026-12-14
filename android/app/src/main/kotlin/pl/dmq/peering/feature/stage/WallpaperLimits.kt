package pl.dmq.peering.feature.stage

/** What a wallpaper must look like to be kept and decoded: a real picture of a sane size, not a bad frame or a decompression bomb. */
internal object WallpaperLimits {
    private const val MAX_PIXELS = 16_000_000L
    private const val LONGEST_SIDE = 1_280
    private const val MAX_SAMPLE = 16

    fun accepts(width: Int, height: Int): Boolean = width > 0 && height > 0 && width.toLong() * height <= MAX_PIXELS

    /** The power of two to subsample by so the longest side lands near the size the stage draws. */
    fun sampleSize(longest: Int): Int = generateSequence(1) { it * 2 }.first { longest / it <= LONGEST_SIDE || it >= MAX_SAMPLE }
}
