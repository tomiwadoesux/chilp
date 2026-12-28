package expo.modules.xchilpbloom

import android.content.Context
import android.graphics.RenderEffect
import android.graphics.RuntimeShader
import android.os.Build
import android.view.MotionEvent
import android.view.VelocityTracker
import android.view.View
import android.view.ViewConfiguration
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.widget.ScrollView
import androidx.annotation.RequiresApi
import com.facebook.react.uimanager.events.NativeGestureUtil
import expo.modules.kotlin.AppContext
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition
import expo.modules.kotlin.viewevent.EventDispatcher
import expo.modules.kotlin.views.ExpoView
import kotlin.math.abs

class SoftModule : Module() {
  override fun definition() = ModuleDefinition {
    Name("XchilpSoft")
    // True when this phone can blur what is on screen as it moves. Older ones get the pale edge alone, drawn by the app.
    Constants("live" to (Build.VERSION.SDK_INT >= 33))
    View(SoftView::class) {
      // Not "top" and "right": those are places on the page to React Native, and it would move the whole view by them.
      Prop("edgeTop") { view: SoftView, v: Float -> view.top0 = v }
      Prop("hold") { view: SoftView, v: Float -> view.hold = v }
      Prop("edgeRight") { view: SoftView, v: Float -> view.right0 = v }
      Prop("follow") { view: SoftView, v: String? -> view.follow = v ?: "" }
      Prop("pull") { view: SoftView, v: Boolean -> view.pull = v }
      Events("onPull")
      OnViewDidUpdateProps { view: SoftView -> view.changed() }
    }
  }
}

/**
 * Holds a scrolling page and softens its edges as it moves. What goes up behind the clock and the buttons gets blurry
 * and pale; at rest nothing is touched. What slides off to the right does the same. And when another page (named by
 * `follow`) comes in from the left, everything here blurs from the left, as far as that page has come.
 */
class SoftView(context: Context, appContext: AppContext) : ExpoView(context, appContext) {
  var top0 = 0f
  /** How far down the top edge stays nearly full before it lets go, as a share of its height. */
  var hold = 0.3f
  var right0 = 0f
  var follow = ""
  /** Pulling down from the very top moves the whole page, not its words. */
  var pull = false

  private val onPull by EventDispatcher()
  private val slop = ViewConfiguration.get(context).scaledTouchSlop
  private var downX = 0f
  private var downY = 0f
  private var pulling = false
  private var speed: VelocityTracker? = null

  private val dp = resources.displayMetrics.density
  private var amount = -1f
  private var side = -1f
  private var on = false
  private var broken = false
  private var shader: Any? = null
  private var other: View? = null

  private val frame = ViewTreeObserver.OnPreDrawListener { look(); true }

  fun changed() { amount = -1f; side = -1f; invalidate() }

  override fun onAttachedToWindow() {
    super.onAttachedToWindow()
    if (Build.VERSION.SDK_INT >= 33) viewTreeObserver.addOnPreDrawListener(frame)
  }

  override fun onDetachedFromWindow() {
    if (Build.VERSION.SDK_INT >= 33) viewTreeObserver.removeOnPreDrawListener(frame)
    other = null
    super.onDetachedFromWindow()
  }

  override fun onInterceptTouchEvent(e: MotionEvent): Boolean {
    if (!pull) return false
    when (e.actionMasked) {
      MotionEvent.ACTION_DOWN -> { downX = e.rawX; downY = e.rawY; pulling = false }
      MotionEvent.ACTION_MOVE -> {
        val x = e.rawX - downX
        val y = e.rawY - downY
        if (e.pointerCount == 1 && y > slop && y > abs(x) * 1.3f && (scroller(this)?.scrollY ?: 0) <= 0) {
          pulling = true
          // From here the finger carries the page, so nothing under it may be tapped.
          NativeGestureUtil.notifyNativeGestureStarted(this, e)
          parent?.requestDisallowInterceptTouchEvent(true)
          downX = e.rawX; downY = e.rawY
          speed?.recycle(); speed = VelocityTracker.obtain()
          return true
        }
      }
    }
    return false
  }

  @android.annotation.SuppressLint("ClickableViewAccessibility")
  override fun onTouchEvent(e: MotionEvent): Boolean {
    if (!pulling) return super.onTouchEvent(e)
    // The page moves under the finger, so everything is measured against the screen.
    val still = MotionEvent.obtain(e).apply { offsetLocation(e.rawX - e.x, e.rawY - e.y) }
    speed?.addMovement(still)
    still.recycle()
    val end = e.actionMasked == MotionEvent.ACTION_UP || e.actionMasked == MotionEvent.ACTION_CANCEL
    var v = 0f
    if (end) { speed?.computeCurrentVelocity(1000); v = (speed?.yVelocity ?: 0f) / dp; speed?.recycle(); speed = null; pulling = false }
    if (end || e.actionMasked == MotionEvent.ACTION_MOVE) {
      val gone = e.actionMasked == MotionEvent.ACTION_CANCEL
      onPull(mapOf("dx" to (e.rawX - downX) / dp, "dy" to (if (gone) 0f else (e.rawY - downY) / dp), "vy" to v, "end" to end))
      if (end) NativeGestureUtil.notifyNativeGestureEnded(this, e)
    }
    return true
  }

  private fun scroller(v: View): ScrollView? {
    if (v is ScrollView) return v
    if (v is ViewGroup) for (i in 0 until v.childCount) scroller(v.getChildAt(i))?.let { return it }
    return null
  }

  private fun named(v: View): View? {
    if (v.getTag(com.facebook.react.R.id.view_tag_native_id) == follow) return v
    if (v is ViewGroup) for (i in 0 until v.childCount) named(v.getChildAt(i))?.let { return it }
    return null
  }

  /** Before every frame: how far it has scrolled, and how far the other page is in. */
  private fun look() {
    if (Build.VERSION.SDK_INT < 33 || width == 0) return
    val a = if (top0 > 0f) ((scroller(this)?.scrollY ?: 0) / (26f * dp)).coerceIn(0f, 1f) else 0f
    var s = 0f
    if (follow.isNotEmpty()) {
      val o = other?.takeIf { it.isAttachedToWindow } ?: named(rootView).also { other = it }
      if (o != null && o.width > 0) s = (1f + o.translationX / o.width).coerceIn(0f, 1f)
    }
    if (a == amount && s == side) return
    amount = a; side = s
    draw33()
  }

  @RequiresApi(33)
  private fun draw33() {
    val wanted = amount > 0f || side > 0f || right0 > 0f
    if (!wanted) { if (on) { setRenderEffect(null); on = false }; return }
    if (broken) return
    val sh = (shader as? RuntimeShader) ?: try { RuntimeShader(CODE).also { shader = it } } catch (e: Exception) {
      // A phone whose graphics refuse it simply keeps its sharp edges.
      android.util.Log.e("XchilpSoft", "shader", e); broken = true; return
    }
    sh.setFloatUniform("size", width.toFloat(), height.toFloat())
    sh.setFloatUniform("dp", dp)
    sh.setFloatUniform("top", top0 * dp)
    sh.setFloatUniform("hold", hold)
    sh.setFloatUniform("right", right0 * dp)
    sh.setFloatUniform("amount", amount)
    sh.setFloatUniform("side", side)
    setRenderEffect(RenderEffect.createRuntimeShaderEffect(sh, "page"))
    on = true
  }

  companion object {
    private const val CODE = """
uniform shader page;
uniform float2 size;
uniform float dp;
uniform float top;
uniform float hold;
uniform float right;
uniform float amount;
uniform float side;

float ramp(float x, float a, float b, float from, float to) { return mix(from, to, clamp((x - a) / (b - a), 0.0, 1.0)); }

half4 main(float2 p) {
  float cover = 0.0;
  float soft = 0.0;
  if (top > 0.0 && p.y < top && amount > 0.0) {
    float y = p.y / top;
    // From the hold down to the end, 0 to 1.
    float f = clamp((y - hold) / (1.0 - hold), 0.0, 1.0);
    float c = y < hold ? ramp(y, 0.0, hold, 0.96, 0.92) : f < 0.24 ? ramp(f, 0.0, 0.24, 0.92, 0.76) : f < 0.55 ? ramp(f, 0.24, 0.55, 0.76, 0.46) : f < 0.8 ? ramp(f, 0.55, 0.8, 0.46, 0.16) : ramp(f, 0.8, 1.0, 0.16, 0.0);
    cover = c * amount;
    soft = 4.2 * dp * (1.0 - smoothstep(0.1, 1.0, f)) * amount;
  }
  if (right > 0.0) {
    float x = (p.x - (size.x - right)) / right;
    if (x > 0.0) {
      float a = x < 0.23 ? ramp(x, 0.0, 0.23, 1.0, 0.86) : x < 0.51 ? ramp(x, 0.23, 0.51, 0.86, 0.5) : x < 0.77 ? ramp(x, 0.51, 0.77, 0.5, 0.16) : ramp(x, 0.77, 1.0, 0.16, 0.0);
      cover = max(cover, 1.0 - a);
      soft = max(soft, 2.2 * dp * smoothstep(0.15, 0.85, x));
    }
  }
  if (side > 0.0) {
    float x = p.x / size.x;
    soft = max(soft, 15.0 * dp * side * (1.0 - smoothstep(0.45 * side, 1.35 * side, x)));
  }
  // Around the view itself nothing is touched. What fades goes clear, so nothing is painted over its neighbours.
  if (p.x < 0.0 || p.y < 0.0 || p.x > size.x || p.y > size.y) return page.eval(p) * half(1.0 - (p.y < 0.0 || p.y > size.y ? cover : 0.0));
  if (soft < 0.35) return page.eval(p) * half(1.0 - cover);
  half4 sum = page.eval(p);
  float all = 1.0;
  float turn = fract(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453) * 0.9;
  for (int i = 1; i < 22; i++) {
    float k = sqrt(float(i) / 21.0);
    float g = float(i) * 2.39996 + turn;
    float w = exp(-1.6 * k * k);
    float2 q = clamp(p + soft * 1.7 * k * float2(cos(g), sin(g)), float2(0.5), size - 0.5);
    sum += page.eval(q) * half(w);
    all += w;
  }
  return sum / half(all) * half(1.0 - cover);
}
"""
  }
}
