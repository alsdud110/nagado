// 홈 화면 정사각형(작은) 위젯 두 종류: 종이 · 유리. 위젯 갤러리에 따로 뜬다.
//
// 데이터: 앱이 App Group(group.com.nagado.app) UserDefaults 의 "nagado_widget" 에 저장한 JSON
//   {place, current, sample, date:"yyyy-MM-dd", items:[{h, s, g, gl, lines:[{t, tone, icon, b, a?}]}]}
//   (lib/data/home_widget_sync.dart). 서버와 직접 통신하지 않는다.
// 타임라인: 오늘 남은 시간마다 한 칸씩 → 앱을 안 열어도 정각마다 바뀐다. 자정이 지나면 '앱을 열면'.
//
// Xcode 에서 Widget Extension 타깃을 만든 뒤 이 파일로 바꾼다(ios/NagadoWidget/README.md).

import SwiftUI
import WidgetKit

private let appGroup = "group.com.nagado.app"
private let dataKey = "nagado_widget"

// MARK: - 데이터

struct WLine: Decodable {
  let t: String
  let tone: String
  let icon: String
  let b: Bool
  let a: String?
}

struct WItem: Decodable {
  let h: Int
  let s: Int
  let g: Int
  let gl: String
  let lines: [WLine]
}

struct WPayload: Decodable {
  let place: String
  let current: Bool
  let date: String
  let items: [WItem]
}

struct NagadoEntry: TimelineEntry {
  let date: Date
  let place: String?
  let current: Bool
  let item: WItem?
}

private func loadPayload() -> WPayload? {
  guard let raw = UserDefaults(suiteName: appGroup)?.string(forKey: dataKey),
        let data = raw.data(using: .utf8) else { return nil }
  return try? JSONDecoder().decode(WPayload.self, from: data)
}

private func dayString(_ d: Date) -> String {
  let f = DateFormatter()
  f.calendar = Calendar(identifier: .gregorian)
  f.locale = Locale(identifier: "en_US_POSIX")
  f.dateFormat = "yyyy-MM-dd"
  return f.string(from: d)
}

struct NagadoProvider: TimelineProvider {
  func placeholder(in context: Context) -> NagadoEntry { .sample }

  func getSnapshot(in context: Context, completion: @escaping (NagadoEntry) -> Void) {
    completion(context.isPreview ? .sample : (entries(now: Date()).first ?? .empty(Date())))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<NagadoEntry>) -> Void) {
    let now = Date()
    var list = entries(now: now)
    let cal = Calendar.current
    let midnight = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: now)!)
    list.append(.empty(midnight))
    completion(Timeline(entries: list, policy: .after(midnight)))
  }

  /// 오늘 데이터면 지금 시각 칸부터 시간마다 한 칸.
  private func entries(now: Date) -> [NagadoEntry] {
    guard let p = loadPayload(), p.date == dayString(now) else { return [.empty(now)] }
    let cal = Calendar.current
    let hour = cal.component(.hour, from: now)
    // 지금 칸 = 지금 시각 이하인 마지막 칸. 그 뒤 칸은 각자 정각에.
    guard let first = p.items.lastIndex(where: { $0.h <= hour }) else { return [.empty(now)] }
    return p.items[first...].map { item in
      let at = item.h <= hour ? now : cal.date(bySettingHour: item.h, minute: 0, second: 0, of: now)!
      return NagadoEntry(date: at, place: p.place, current: p.current, item: item)
    }
  }
}

extension NagadoEntry {
  static func empty(_ d: Date) -> NagadoEntry { NagadoEntry(date: d, place: nil, current: false, item: nil) }
  static let sample = NagadoEntry(
    date: Date(), place: "교2동", current: true,
    item: WItem(h: 10, s: 48, g: 2, gl: "애매해요", lines: [
      WLine(t: "15시부터 비 · 3mm", tone: "rain", icon: "rain", b: true, a: "15시부터 비"),
      WLine(t: "꽃가루 높음", tone: "warn", icon: "pollen", b: true, a: nil),
    ]))
}

// MARK: - 스타일 (등급색은 lib/theme/tokens.dart AppColors.grade 와 같은 값)

struct WStyle {
  let ink: Color
  let muted: Color
  let rule: Color
  let rain: Color
  let warn: Color
  let danger: Color
  let grades: [Color]
  let background: Color

  static let paper = WStyle(
    ink: Color(hex: 0x15191F), muted: Color(hex: 0x4E5662), rule: Color(hex: 0xDCD7CE),
    rain: Color(hex: 0x155867), warn: Color(hex: 0x6E4D05), danger: Color(hex: 0x8A3512),
    grades: [0x145C3A, 0x155867, 0x6E4D05, 0x8A3512, 0x8C2323].map { Color(hex: $0) },
    background: Color(hex: 0xF2EFE9))

  /// 유리: 밝은 글자 + 등급 면색. 배경은 어두운 반투명.
  /// iOS 26 '투명' 홈 화면에서는 시스템이 배경을 유리(Liquid Glass)로 바꿔 그린다.
  static let glass = WStyle(
    ink: .white, muted: .white.opacity(0.78), rule: .white.opacity(0.28),
    rain: Color(hex: 0xC3E2EA), warn: Color(hex: 0xF3DFA2), danger: Color(hex: 0xF2C7B0),
    grades: [0xBFE6CC, 0xC3E2EA, 0xF3DFA2, 0xF2C7B0, 0xEDB9B9].map { Color(hex: $0) },
    background: Color(hex: 0x15191F).opacity(0.55))

  func tone(_ t: String) -> Color {
    switch t {
    case "rain": return rain
    case "warn": return warn
    case "danger": return danger
    default: return muted
    }
  }
}

extension Color {
  init(hex: UInt32) {
    self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
  }
}

// MARK: - 화면

private let koFont = "LINESeedKR-Bd"
private let koFontRegular = "LINESeedKR-Rg"
private let numFont = "Bricolage-Bold"

struct NagadoWidgetView: View {
  let entry: NagadoEntry
  let style: WStyle

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 3) {
        if entry.current && entry.item != nil {
          Image(systemName: "location").font(.system(size: 9, weight: .semibold)).foregroundStyle(style.ink)
        }
        Text(entry.item == nil ? "나가도 돼?" : (entry.place ?? ""))
          .font(.custom(koFont, size: 12)).foregroundStyle(style.ink).lineLimit(1)
      }
      if let item = entry.item {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
          Text("\(item.s)").font(.custom(numFont, size: 46)).tracking(-2).foregroundStyle(style.ink)
            .widgetAccentable()
          Text(item.gl).font(.custom(koFont, size: 13)).foregroundStyle(style.grades[max(0, min(4, item.g))]).lineLimit(1)
        }
        .padding(.top, 6)
        Spacer(minLength: 0)
        Rectangle().fill(style.rule).frame(height: 1).padding(.bottom, 6)
        ForEach(Array(item.lines.prefix(2).enumerated()), id: \.offset) { _, l in line(l) }
      } else {
        Text("--").font(.custom(numFont, size: 46)).foregroundStyle(style.ink).padding(.top, 6)
        Spacer(minLength: 0)
        Rectangle().fill(style.rule).frame(height: 1).padding(.bottom, 6)
        Text("앱을 열면").font(.custom(koFont, size: 11)).foregroundStyle(style.ink)
        Text("오늘 점수를 받아 와요").font(.custom(koFontRegular, size: 11)).foregroundStyle(style.muted)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  @ViewBuilder
  private func line(_ l: WLine) -> some View {
    let tone = style.tone(l.tone)
    HStack(spacing: 4) {
      if let symbol = Self.symbol(l.icon) {
        Image(systemName: symbol).font(.system(size: 9, weight: .semibold)).foregroundStyle(tone)
      }
      lineText(l, tone: tone).font(.custom(l.b ? koFont : koFontRegular, size: 11)).lineLimit(1)
    }
    .padding(.top, 2)
  }

  /// accent 가 있으면 그 부분만 강조색('15시부터 비' · 3mm).
  private func lineText(_ l: WLine, tone: Color) -> Text {
    if let a = l.a, !a.isEmpty, l.t.hasPrefix(a) {
      return Text(a).foregroundColor(tone) + Text(String(l.t.dropFirst(a.count))).foregroundColor(style.ink)
    }
    return Text(l.t).foregroundColor(tone)
  }

  private static func symbol(_ icon: String) -> String? {
    switch icon {
    case "rain": return "umbrella"
    case "pollen": return "camera.macro"
    case "uv": return "sun.max"
    default: return nil
    }
  }
}

// MARK: - 위젯 두 종류

struct NagadoPaperWidget: Widget {
  let kind = "NagadoPaperWidget"
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: NagadoProvider()) { entry in
      NagadoWidgetView(entry: entry, style: .paper)
        .containerBackground(WStyle.paper.background, for: .widget)
    }
    .configurationDisplayName("나가도 돼? · 종이")
    .description("외출 점수와 비·꽃가루·자외선, 앱과 같은 종이색")
    .supportedFamilies([.systemSmall])
  }
}

struct NagadoGlassWidget: Widget {
  let kind = "NagadoGlassWidget"
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: NagadoProvider()) { entry in
      NagadoWidgetView(entry: entry, style: .glass)
        .containerBackground(WStyle.glass.background, for: .widget)
    }
    .configurationDisplayName("나가도 돼? · 유리")
    .description("외출 점수와 비·꽃가루·자외선, 어두운 반투명")
    .supportedFamilies([.systemSmall])
  }
}

@main
struct NagadoWidgets: WidgetBundle {
  var body: some Widget {
    NagadoPaperWidget()
    NagadoGlassWidget()
  }
}
