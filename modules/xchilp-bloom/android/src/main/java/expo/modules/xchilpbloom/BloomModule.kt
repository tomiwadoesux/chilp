package expo.modules.xchilpbloom

import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition

class BloomModule : Module() {
  override fun definition() = ModuleDefinition {
    Name("XchilpBloom")

    // One short, firm tap in the hand: recording has begun. Phones with no vibrator skip it.
    Function("thud") {
      appContext.reactContext?.let { tap(it) }
      true
    }

    View(BloomView::class) {
      Prop("state") { view: BloomView, v: String -> view.wanted = v }
      Prop("centerX") { view: BloomView, v: Float -> view.centerX = v }
      Prop("centerY") { view: BloomView, v: Float -> view.centerY = v }
      Prop("calm") { view: BloomView, v: Boolean -> view.calm = v }
      Prop("jump") { view: BloomView, v: Boolean -> view.jump = v }
      OnViewDidUpdateProps { view: BloomView -> view.apply() }
    }
  }

  private fun tap(context: Context) {
    try {
      val v = if (Build.VERSION.SDK_INT >= 31) {
        (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
      } else {
        @Suppress("DEPRECATION")
        context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
      }
      if (!v.hasVibrator()) return
      val effect = when {
        Build.VERSION.SDK_INT >= 29 -> VibrationEffect.createPredefined(VibrationEffect.EFFECT_HEAVY_CLICK)
        Build.VERSION.SDK_INT >= 26 -> VibrationEffect.createOneShot(20, VibrationEffect.DEFAULT_AMPLITUDE)
        else -> return
      }
      v.vibrate(effect)
    } catch (_: Exception) { /* a phone that refuses simply does not tap */ }
  }
}
