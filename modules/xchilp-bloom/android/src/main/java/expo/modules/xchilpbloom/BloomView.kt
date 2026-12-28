package expo.modules.xchilpbloom

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.TimeInterpolator
import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ComposeShader
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.RadialGradient
import android.graphics.Shader
import android.os.Build
import android.view.View
import android.view.ViewGroup
import android.view.animation.LinearInterpolator
import android.view.animation.PathInterpolator
import expo.modules.kotlin.AppContext
import expo.modules.kotlin.views.ExpoView
import kotlin.concurrent.thread
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * The circle of blur and white that grows out of the New note button and runs back into it.
 *
 * Everything is drawn from one radius, which starts at the button's own edge. Five blurred pictures of the screen sit on
 * top of each other, each one softer and each cut to a smaller share of the radius, so the blur is strongest at the button
 * and fades to nothing at the leading edge. The white wash follows the same radius. Listening is a second circle that
 * grows the same way. The blurring is done once, on a small picture, off the main thread, so every frame is only drawing.
 * If a picture cannot be taken, the white wash alone does the job.
 */
class BloomView(context: Context, appContext: AppContext) : ExpoView(context, appContext) {
  var wanted = "idle"
  var centerX = 0f
  var centerY = 0f
  var calm = false
  var jump = false

  private var state = "idle"
  private val dp = resources.displayMetrics.density
  private val start = 28f * dp
  private var reach = 1450f * dp
  private var r = start
  private var h = start
  private var shrink = 1f
  private var disc = 0f
  private var paper = 0f
  private var showing = false

  private val shares = arrayOf(0.8f to 1f, 0.56f to 0.82f, 0.36f to 0.6f, 0.18f to 0.4f, 0.08f to 0.25f)
  private val sigma = floatArrayOf(2f, 3.6f, 6.2f, 10.1f, 15f)
  private val pictures = arrayOfNulls<Bitmap>(5)
  @Volatile private var shot = 0
  private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
  private val placeImage = Matrix()

  private var rAnim: ValueAnimator? = null
  private var hAnim: ValueAnimator? = null
  private var sAnim: ValueAnimator? = null
  private var dAnim: ValueAnimator? = null
  private var pAnim: ValueAnimator? = null

  private val out = PathInterpolator(0.4f, 0.05f, 0.25f, 1f)
  private val back = PathInterpolator(0.4f, 0f, 0.2f, 1f)
  private val stage = PathInterpolator(0.22f, 0.9f, 0.24f, 1f)

  init { setWillNotDraw(false) }

  fun apply() {
    if (wanted == state) return
    val was = state
    state = wanted
    if (jump || width == 0) { if (state == "idle") reset(); return }
    if (was == "idle") {
      if (!showing) {
        val cx = centerX * dp
        val cy = centerY * dp
        reach = maxOf(hypot(cx, cy), hypot(width - cx, cy), maxOf(hypot(cx, height - cy), hypot(width - cx, height - cy))) * 1.69f
        r = start; h = start; shrink = 1f; paper = 0f
        takePicture()
      }
      showing = true
    }
    val white = state == "hear" || state == "solid"
    if (state == "open" || state == "hear") { pAnim?.cancel(); paper = 0f }
    if (calm) {
      if (state == "idle") {
        animate().alpha(0f).setDuration(220).withEndAction { if (state == "idle") reset() }.start()
      } else {
        r = reach; h = if (white) reach else start; disc = 0f
        if (state == "solid") paper = 1f
        if (was == "idle") alpha = 0f
        animate().alpha(1f).setDuration(220).start()
      }
    } else if (state == "idle") {
      dAnim?.cancel(); disc = 0f
      hAnim = run(hAnim, h, start, 302, back) { h = it }
      sAnim = run(sAnim, shrink, 1f, 360, stage) { shrink = it }
      rAnim = run(rAnim, r, start, 360, back) { r = it }
      rAnim?.addListener(object : AnimatorListenerAdapter() {
        private var stopped = false
        override fun onAnimationCancel(a: Animator) { stopped = true }
        override fun onAnimationEnd(a: Animator) { if (!stopped && state == "idle") reset() }
      })
    } else {
      if (was == "idle") {
        rAnim = run(rAnim, r, reach, 650, out) { r = it }
        sAnim = run(sAnim, shrink, 0.97f, 500, stage) { shrink = it }
        // The near-solid white disc that is seen leaving the button; it thins out as it grows.
        dAnim = run(dAnim, 0f, 1f, 650, null) { t ->
          val k = if (t < 0.3f) 0f else (t - 0.3f) / 0.7f
          disc = 0.92f * (1 - k) * (1 - k)
        }
      }
      if (white != (was == "hear" || was == "solid")) hAnim = run(hAnim, h, if (white) reach else start, 585, out) { h = it }
      if (state == "solid") pAnim = run(pAnim, paper, 1f, 300, null) { paper = it }
    }
    invalidate()
  }

  /** From wherever it is right now, so a change of mind half way never jumps. */
  private fun run(old: ValueAnimator?, from: Float, to: Float, ms: Long, curve: TimeInterpolator?, step: (Float) -> Unit): ValueAnimator {
    old?.cancel()
    return ValueAnimator.ofFloat(from, to).apply {
      duration = ms
      interpolator = curve ?: LinearInterpolator()
      addUpdateListener { step(it.animatedValue as Float); invalidate() }
      start()
    }
  }

  private fun reset() {
    shot++
    showing = false
    for (a in listOf(rAnim, hAnim, sAnim, dAnim, pAnim)) a?.cancel()
    pictures.fill(null)
    r = start; h = start; shrink = 1f; disc = 0f; paper = 0f; alpha = 1f
    invalidate()
  }

  override fun onAttachedToWindow() {
    super.onAttachedToWindow()
    // The paper runs to the very bottom, under the phone's own buttons, with no pale strip behind them.
    if (Build.VERSION.SDK_INT >= 29) appContext.currentActivity?.window?.isNavigationBarContrastEnforced = false
  }

  override fun onDetachedFromWindow() { super.onDetachedFromWindow(); reset() }

  override fun onDraw(canvas: Canvas) {
    super.onDraw(canvas)
    if (!showing) return
    val cx = centerX * dp
    val cy = centerY * dp
    paint.alpha = 255
    for (i in 0 until 5) {
      val b = pictures[i] ?: continue
      val (a, z) = shares[i]
      val edge = r * z
      placeImage.setScale(width / b.width.toFloat(), height / b.height.toFloat())
      placeImage.postScale(shrink, shrink, cx, cy)
      val image = BitmapShader(b, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply { setLocalMatrix(placeImage) }
      val cut = RadialGradient(cx, cy, edge, intArrayOf(Color.BLACK, Color.BLACK, Color.TRANSPARENT), floatArrayOf(0f, a / z, 1f), Shader.TileMode.CLAMP)
      paint.shader = ComposeShader(image, cut, PorterDuff.Mode.DST_IN)
      canvas.drawCircle(cx, cy, edge, paint)
    }
    ring(canvas, cx, cy, r * 0.86f, intArrayOf(white(0.95f), white(0.95f), white(0.74f), white(0.3f), white(0f)), floatArrayOf(0f, 0.07f, 0.3256f, 0.6512f, 1f))
    if (disc > 0f) {
      paint.alpha = (disc * 255).roundToInt()
      ring(canvas, cx, cy, r, intArrayOf(white(1f), white(1f), white(0.55f), white(0f)), floatArrayOf(0f, 0.7f, 0.86f, 1f))
      paint.alpha = 255
    }
    if (h > start) {
      val full = mix(white(0.76f), Color.rgb(244, 241, 234), paper)
      ring(canvas, cx, cy, h, intArrayOf(full, full, full and 0x00FFFFFF), floatArrayOf(0f, 0.74f, 1f))
    }
  }

  private fun ring(canvas: Canvas, cx: Float, cy: Float, radius: Float, colors: IntArray, stops: FloatArray) {
    paint.shader = RadialGradient(cx, cy, radius, colors, stops, Shader.TileMode.CLAMP)
    canvas.drawCircle(cx, cy, radius, paint)
  }

  private fun white(a: Float) = Color.argb((a * 255).roundToInt(), 255, 255, 255)

  private fun mix(a: Int, b: Int, t: Float): Int {
    fun one(x: Int, y: Int) = (x + (y - x) * t).roundToInt()
    return Color.argb(one(Color.alpha(a), Color.alpha(b)), one(Color.red(a), Color.red(b)), one(Color.green(a), Color.green(b)), one(Color.blue(a), Color.blue(b)))
  }

  /** The screen this lies over: the first view in the nearest parent that holds more than this one. */
  private fun beneath(): View? {
    var child: View = this
    var p = child.parent
    while (p is ViewGroup) {
      if (p.childCount > 1 && p.getChildAt(0) !== child) return p.getChildAt(0)
      child = p
      p = child.parent
    }
    return null
  }

  /** A small picture of the screen beneath, blurred five ways. */
  private fun takePicture() {
    val mine = ++shot
    val under = beneath() ?: return
    if (under.width == 0) return
    val k = 0.66f / dp   // two thirds of a pixel per point: plenty under a blur
    val w = maxOf(1, (width * k).roundToInt())
    val tall = maxOf(1, (height * k).roundToInt())
    val small = try {
      // Drawn at twice the size and halved, so thin text does not break up.
      val big = Bitmap.createBitmap(w * 2, tall * 2, Bitmap.Config.ARGB_8888)
      val c = Canvas(big)
      c.drawColor(Color.rgb(244, 241, 234))
      c.scale(w * 2f / width, tall * 2f / height)
      under.draw(c)
      Bitmap.createScaledBitmap(big, w, tall, true)
    } catch (_: Throwable) { return }
    val px = IntArray(w * tall)
    small.getPixels(px, 0, w, 0, 0, w, tall)
    thread(name = "bloom") {
      for (i in 0 until 5) {
        if (shot != mine) return@thread
        val b = Bitmap.createBitmap(blur(px, w, tall, sigma[i] * 0.66f), w, tall, Bitmap.Config.ARGB_8888)
        post { if (shot == mine && showing) { pictures[i] = b; invalidate() } }
      }
    }
  }

  /** Three box passes, which come out as a Gaussian. */
  private fun blur(src: IntArray, w: Int, tall: Int, s: Float): IntArray {
    val radius = maxOf(1, ((sqrt(4 * s * s + 1) - 1) / 2).roundToInt())
    val a = src.copyOf()
    val b = IntArray(src.size)
    repeat(3) {
      pass(a, b, w, tall, radius)   // writes turned on its side, so two passes do both directions
      pass(b, a, tall, w, radius)
    }
    return a
  }

  private fun pass(src: IntArray, dst: IntArray, w: Int, tall: Int, rad: Int) {
    val n = rad * 2 + 1
    for (y in 0 until tall) {
      val row = y * w
      var rr = 0
      var gg = 0
      var bb = 0
      for (i in -rad..rad) {
        val p = src[row + i.coerceIn(0, w - 1)]
        rr += (p shr 16) and 255; gg += (p shr 8) and 255; bb += p and 255
      }
      for (x in 0 until w) {
        dst[x * tall + y] = (255 shl 24) or ((rr / n) shl 16) or ((gg / n) shl 8) or (bb / n)
        val add = src[row + minOf(w - 1, x + rad + 1)]
        val sub = src[row + maxOf(0, x - rad)]
        rr += ((add shr 16) and 255) - ((sub shr 16) and 255)
        gg += ((add shr 8) and 255) - ((sub shr 8) and 255)
        bb += (add and 255) - (sub and 255)
      }
    }
  }
}
