package com.nagado.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
import android.graphics.Typeface
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject
import java.util.Calendar

/**
 * 홈 화면 정사각형 위젯 두 종류(위젯 고르는 화면에 따로 뜬다).
 * - 종이: 앱과 같은 종이색 판, 어두운 글자.
 * - 유리: 어두운 반투명 판(안드로이드는 뒤를 흐리게 못 한다), 밝은 글자.
 *
 * 내용은 앱이 `nagado_widget` 에 저장한 오늘 시간별 목록(lib/data/home_widget_sync.dart)에서
 * 지금 시각에 맞는 칸을 골라 그린다. 앱이 매시 정각 다시 그리기를 예약해 둔다.
 * 누르면(새로고침 포함) 앱이 열리고, 앱이 위치·날씨를 새로 받아 위젯을 갱신한다.
 */
class PaperWidgetProvider : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) =
    NagadoWidgets.render(context, appWidgetManager, appWidgetIds, widgetData, NagadoWidgets.PAPER)
}

class GlassWidgetProvider : HomeWidgetProvider() {
  override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) =
    NagadoWidgets.render(context, appWidgetManager, appWidgetIds, widgetData, NagadoWidgets.GLASS)
}

object NagadoWidgets {
  /** 스타일별 색. 등급색은 lib/theme/tokens.dart 의 AppColors.grade 와 같은 값(종이 = 글자색, 유리 = 면색). */
  class Style(
    val layout: Int,
    val ink: Int,
    val muted: Int,
    val rain: Int,
    val warn: Int,
    val danger: Int,
    val grades: IntArray,
  )

  val PAPER = Style(
    R.layout.widget_paper,
    ink = Color.parseColor("#15191F"),
    muted = Color.parseColor("#4E5662"),
    rain = Color.parseColor("#155867"),
    warn = Color.parseColor("#6E4D05"),
    danger = Color.parseColor("#8A3512"),
    grades = intArrayOf(0xFF145C3A.toInt(), 0xFF155867.toInt(), 0xFF6E4D05.toInt(), 0xFF8A3512.toInt(), 0xFF8C2323.toInt()),
  )

  val GLASS = Style(
    R.layout.widget_glass,
    ink = Color.WHITE,
    muted = Color.parseColor("#C7FFFFFF"),
    rain = Color.parseColor("#C3E2EA"),
    warn = Color.parseColor("#F3DFA2"),
    danger = Color.parseColor("#F2C7B0"),
    grades = intArrayOf(0xFFBFE6CC.toInt(), 0xFFC3E2EA.toInt(), 0xFFF3DFA2.toInt(), 0xFFF2C7B0.toInt(), 0xFFEDB9B9.toInt()),
  )

  private const val KEY = "nagado_widget"

  fun render(context: Context, manager: AppWidgetManager, ids: IntArray, data: SharedPreferences, style: Style) {
    val views = RemoteViews(context.packageName, style.layout)
    val open = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
    views.setOnClickPendingIntent(R.id.w_root, open)
    views.setOnClickPendingIntent(R.id.w_refresh, open)

    val item = pick(data.getString(KEY, null))
    if (item == null) {
      empty(views, style)
    } else {
      fill(views, style, item.first, item.second)
    }
    for (id in ids) manager.updateAppWidget(id, views)
  }

  /** 오늘 데이터에서 지금 시각 칸. 오늘 것이 아니거나 없으면 null. */
  private fun pick(raw: String?): Pair<JSONObject, JSONObject>? {
    if (raw.isNullOrEmpty()) return null
    return try {
      val root = JSONObject(raw)
      val now = Calendar.getInstance()
      val today = String.format("%04d-%02d-%02d", now.get(Calendar.YEAR), now.get(Calendar.MONTH) + 1, now.get(Calendar.DAY_OF_MONTH))
      if (root.optString("date") != today) return null
      val items = root.optJSONArray("items") ?: return null
      val hour = now.get(Calendar.HOUR_OF_DAY)
      var best: JSONObject? = null
      for (i in 0 until items.length()) {
        val it = items.getJSONObject(i)
        if (it.optInt("h") <= hour) best = it
      }
      best?.let { root to it }
    } catch (e: Exception) {
      null
    }
  }

  private fun fill(views: RemoteViews, s: Style, root: JSONObject, item: JSONObject) {
    views.setTextViewText(R.id.w_place, root.optString("place"))
    views.setViewVisibility(R.id.w_near, if (root.optBoolean("current")) View.VISIBLE else View.GONE)
    views.setTextViewText(R.id.w_score, item.optInt("s").toString())
    views.setTextViewText(R.id.w_grade, item.optString("gl"))
    views.setTextColor(R.id.w_grade, s.grades[item.optInt("g").coerceIn(0, 4)])

    val lines = item.optJSONArray("lines")
    line(views, s, lines?.optJSONObject(0), R.id.w_line1, R.id.w_icon1)
    line(views, s, lines?.optJSONObject(1), R.id.w_line2, R.id.w_icon2)
  }

  private fun line(views: RemoteViews, s: Style, l: JSONObject?, textId: Int, iconId: Int) {
    if (l == null) {
      views.setTextViewText(textId, "")
      views.setViewVisibility(iconId, View.GONE)
      return
    }
    val text = l.optString("t")
    val tone = when (l.optString("tone")) {
      "rain" -> s.rain
      "warn" -> s.warn
      "danger" -> s.danger
      else -> s.muted
    }
    val accent = l.optString("a", "")
    val span = SpannableString(text)
    if (l.optBoolean("b")) span.setSpan(StyleSpan(Typeface.BOLD), 0, text.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    // accent 가 있으면 그 부분만 강조색, 나머지는 기본 글자색('15시부터 비' · 3mm).
    val accentLen = if (accent.isNotEmpty() && text.startsWith(accent)) accent.length else 0
    views.setTextColor(textId, if (accentLen > 0) s.ink else tone)
    if (accentLen > 0) span.setSpan(ForegroundColorSpan(tone), 0, accentLen, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    views.setTextViewText(textId, span)

    val icon = when (l.optString("icon")) {
      "rain" -> R.drawable.ic_w_rain
      "pollen" -> R.drawable.ic_w_pollen
      "uv" -> R.drawable.ic_w_uv
      else -> 0
    }
    if (icon == 0) {
      views.setViewVisibility(iconId, View.GONE)
    } else {
      views.setViewVisibility(iconId, View.VISIBLE)
      views.setImageViewResource(iconId, icon)
      views.setInt(iconId, "setColorFilter", tone)
    }
  }

  private fun empty(views: RemoteViews, s: Style) {
    views.setTextViewText(R.id.w_place, "나가도 돼?")
    views.setViewVisibility(R.id.w_near, View.GONE)
    views.setTextViewText(R.id.w_score, "--")
    views.setTextViewText(R.id.w_grade, "")
    views.setTextColor(R.id.w_line1, s.ink)
    views.setTextViewText(R.id.w_line1, "앱을 열면")
    views.setViewVisibility(R.id.w_icon1, View.GONE)
    views.setTextColor(R.id.w_line2, s.muted)
    views.setTextViewText(R.id.w_line2, "오늘 점수를 받아 와요")
    views.setViewVisibility(R.id.w_icon2, View.GONE)
  }
}
