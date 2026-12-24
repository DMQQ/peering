package pl.dmq.peering.feature.onboarding

import android.content.Context
import android.content.res.AssetFileDescriptor
import android.graphics.Matrix
import android.graphics.SurfaceTexture
import android.media.MediaPlayer
import android.util.Log
import android.view.Surface
import android.view.TextureView
import java.io.IOException

/**
 * The platform player on a texture, cropped to fill and clear until it has a frame, so the picture under it shows and
 * there is no black flash. Muted and never asking for audio focus, so whatever is playing on the phone goes on.
 * A clip that will not load leaves the picture, which is its own first frame.
 */
internal class ClipSurface(private val source: AssetFileDescriptor) : TextureView.SurfaceTextureListener {
    private var player: MediaPlayer? = null
    private var surface: Surface? = null
    private var texture: TextureView? = null
    private var prepared = false
    private var wanted = false

    var completed = false
        private set

    val durationMillis: Int get() = player?.takeIf { prepared }?.duration ?: 0
    val positionMillis: Int get() = player?.takeIf { prepared }?.currentPosition ?: 0

    fun view(context: Context): TextureView = TextureView(context).also {
        it.isOpaque = false
        it.alpha = 0f
        it.surfaceTextureListener = this
        texture = it
    }

    fun play() {
        wanted = true
        if (player == null) load() else if (prepared) player?.start()
    }

    fun pause() {
        wanted = false
        if (prepared) player?.pause()
    }

    fun rewind() {
        completed = false
        if (prepared) player?.seekTo(0)
    }

    fun release() {
        drop()
        source.close()
    }

    private fun drop() {
        player?.release()
        player = null
        surface?.release()
        surface = null
        prepared = false
    }

    private fun load() {
        val target = texture?.surfaceTexture ?: return
        val drawn = Surface(target).also { surface = it }
        val created = MediaPlayer()
        player = created
        try {
            created.setDataSource(source.fileDescriptor, source.startOffset, source.length)
        } catch (unreadable: IOException) {
            Log.w("PeeringClip", "clip not readable: ${unreadable.javaClass.simpleName}")
            return
        }
        created.setSurface(drawn)
        created.setVolume(0f, 0f)
        created.setOnPreparedListener {
            prepared = true
            crop(it.videoWidth, it.videoHeight)
            if (wanted) it.start()
        }
        created.setOnInfoListener { _, what, _ ->
            if (what == MediaPlayer.MEDIA_INFO_VIDEO_RENDERING_START) texture?.alpha = 1f
            false
        }
        created.setOnCompletionListener { completed = true }
        created.prepareAsync()
    }

    private fun crop(videoWidth: Int, videoHeight: Int) {
        val view = texture ?: return
        if (videoWidth == 0 || videoHeight == 0 || view.width == 0 || view.height == 0) return
        val widthScale = view.width.toFloat() / videoWidth
        val heightScale = view.height.toFloat() / videoHeight
        val scale = maxOf(widthScale, heightScale)
        view.setTransform(Matrix().apply { setScale(scale / widthScale, scale / heightScale, view.width / 2f, view.height / 2f) })
    }

    override fun onSurfaceTextureAvailable(surfaceTexture: SurfaceTexture, width: Int, height: Int) {
        if (wanted) load()
    }

    override fun onSurfaceTextureSizeChanged(surfaceTexture: SurfaceTexture, width: Int, height: Int) {
        player?.takeIf { prepared }?.let { crop(it.videoWidth, it.videoHeight) }
    }

    override fun onSurfaceTextureDestroyed(surfaceTexture: SurfaceTexture): Boolean {
        drop()
        texture?.alpha = 0f
        return true
    }

    override fun onSurfaceTextureUpdated(surfaceTexture: SurfaceTexture) = Unit
}
