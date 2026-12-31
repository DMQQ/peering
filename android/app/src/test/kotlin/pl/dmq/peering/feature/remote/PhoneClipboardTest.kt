package pl.dmq.peering.feature.remote

import android.app.Application
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import pl.dmq.peering.session.clipboard.ClipboardContent

@RunWith(RobolectricTestRunner::class)
@Config(application = Application::class)
class PhoneClipboardTest {
    private val context: Context = RuntimeEnvironment.getApplication()
    private val manager = context.getSystemService(ClipboardManager::class.java)

    @Test
    fun aSecretIsCopiedWithTheSystemsMarkAndItsTextIsNotShown() = runTest {
        manager.copyContent(context, "Mac", ClipboardContent.Text("hunter2", isConcealed = true))

        assertEquals("hunter2", manager.primaryClip!!.getItemAt(0).text)
        assertEquals(true, manager.primaryClipDescription!!.extras.getBoolean(ClipDescription.EXTRA_IS_SENSITIVE))
        val clip = manager.describeClip() as PhoneClip.Text
        assertEquals(true, clip.isConcealed)
        assertNull(clip.known)
    }

    @Test
    fun anOrdinaryTextIsNotMarkedAndIsShown() = runTest {
        manager.copyContent(context, "Mac", ClipboardContent.Text("hello"))

        val clip = manager.describeClip() as PhoneClip.Text
        assertEquals(false, clip.isConcealed)
        assertEquals("hello", clip.known)
    }
}
