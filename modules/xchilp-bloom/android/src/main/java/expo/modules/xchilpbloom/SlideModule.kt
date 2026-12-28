package expo.modules.xchilpbloom

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.view.animation.LinearInterpolator
import android.view.animation.PathInterpolator
import expo.modules.kotlin.AppContext
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition
import expo.modules.kotlin.views.ExpoView
import kotlin.math.roundToInt

class SlideModule : Module() {
  override fun definition() = ModuleDefinition {
    Name("XchilpSlide")
    View(SlideView::class) {
      Prop("rest") { view: SlideView, v: Int -> view.rest = v }
      Prop("calm") { view: SlideView, v: Boolean -> view.calm = v }
      OnViewDidUpdateProps { view: SlideView -> view.begin() }
    }
  }
}

/**
 * The New folder stack: 37 small drawings side by side, shown one at a time while the band slides from top to bottom
 * three times and stops where the new folder will keep it. What is written on the front page goes in as children,
 * which are drawn over the pages and under the band.
 */
class SlideView(context: Context, appContext: AppContext) : ExpoView(context, appContext) {
  var rest = 20
  var calm = false
  private var k = 0f
  private var begun = false
  private var clock: ValueAnimator? = null
  private val crisp = Paint().apply { isFilterBitmap = false; isAntiAlias = false; isDither = false }
  private val fill = Paint().apply { color = Color.rgb(251, 250, 246) }
  private val pages = BitmapFactory.decodeResource(resources, R.drawable.new_folder_slide, BitmapFactory.Options().apply { inScaled = false })
  private val band = BitmapFactory.decodeResource(resources, R.drawable.new_folder_band, BitmapFactory.Options().apply { inScaled = false })
  private val src = Rect()
  private val dst = RectF()

  private val at = floatArrayOf(0f, 0.24f, 0.38f, 0.62f, 0.76f, 1f)
  private val down = PathInterpolator(0.45f, 0.05f, 0.35f, 1f)
  private val up = PathInterpolator(0.4f, 0f, 0.6f, 1f)
  private val last = PathInterpolator(0.3f, 0.05f, 0.2f, 1f)

  init { setWillNotDraw(false) }

  fun begin() {
    if (begun) return
    begun = true
    if (calm) { k = rest.toFloat(); invalidate(); return }
    clock = ValueAnimator.ofFloat(0f, 1f).apply {
      startDelay = 420
      duration = 1900
      interpolator = LinearInterpolator()
      addUpdateListener {
        val was = k.roundToInt()
        k = place(it.animatedValue as Float)
        if (k.roundToInt() != was) invalidate()
      }
      start()
    }
  }

  private fun place(t: Float): Float {
    val i = (0 until 5).firstOrNull { t < at[it + 1] } ?: return rest.toFloat()
    val p = (t - at[i]) / (at[i + 1] - at[i])
    return when (i) {
      0, 2 -> 36f * down.getInterpolation(p)
      1, 3 -> 36f * (1 - up.getInterpolation(p))
      else -> rest * last.getInterpolation(p)
    }
  }

  override fun onDetachedFromWindow() { super.onDetachedFromWindow(); clock?.cancel() }

  override fun onDraw(canvas: Canvas) {
    super.onDraw(canvas)
    val n = k.roundToInt().coerceIn(0, 36)
    src.set(n * 160, 0, n * 160 + 160, 160)
    dst.set(0f, 0f, width.toFloat(), height.toFloat())
    canvas.drawBitmap(pages, src, dst, crisp)
  }

  override fun dispatchDraw(canvas: Canvas) {
    super.dispatchDraw(canvas)
    val u = width / 160f
    val y = (44 + 2 * k.roundToInt().coerceIn(0, 36)) * u
    dst.set(24 * u, y, 136 * u, y + 26 * u)
    canvas.drawRect(dst, fill)
    canvas.drawBitmap(band, null, dst, crisp)
  }
}
