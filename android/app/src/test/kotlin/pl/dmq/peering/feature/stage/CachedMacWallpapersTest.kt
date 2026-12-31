package pl.dmq.peering.feature.stage

import android.app.Application
import android.graphics.Bitmap
import java.io.ByteArrayOutputStream
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34], application = Application::class)
class CachedMacWallpapersTest {
    @get:Rule val cache = TemporaryFolder()

    private val wallpapers by lazy { CachedMacWallpapers(WallpaperFiles(cache.root)) }

    private fun jpeg(width: Int): ByteArray = ByteArrayOutputStream().use { out ->
        Bitmap.createBitmap(width, 10, Bitmap.Config.ARGB_8888).compress(Bitmap.CompressFormat.JPEG, 80, out)
        out.toByteArray()
    }

    /** A card on screen keeps collecting while a session under it brings the picture. */
    @Test
    fun aCardOnScreenGetsThePictureWhenItArrivesAndLosesItWhenItIsForgotten() = runBlocking {
        val widths = mutableListOf<Int?>()

        wallpapers.pictures("studio").first { picture ->
            widths += picture?.width
            when (widths.size) {
                1 -> wallpapers.store("studio", jpeg(width = 40))
                2 -> wallpapers.store("studio", jpeg(width = 60))
                3 -> wallpapers.forget("studio")
            }
            widths.size == 4
        }

        assertEquals(listOf(null, 40, 60, null), widths)
        assertNull(wallpapers.cached("studio"))
    }
}
