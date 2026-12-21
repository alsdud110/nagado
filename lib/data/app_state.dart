import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'alerts.dart';
import 'home_widget_sync.dart';
import 'location.dart';
import 'models.dart';
import 'places.dart';
import 'repository.dart';
import 'sample_data.dart';

/// 앱 전체 상태(설정·장소·현재 조건). [AppScope]로 하위 위젯에 내려준다.
class AppState extends ChangeNotifier {
  AppState._(this._prefs);

  static const _kOnboarded = 'onboarded';
  static const _kPlaces = 'places';
  static const _kSelected = 'selected';
  static const _kSens = 'sensitivity';
  static const _kMorning = 'morning_alert';
  static const _kMorningAt = 'morning_alert_at';
  static const _kRainAlert = 'rain_alert';
  static const _kRainNotified = 'rain_alert_for';
  static const _kScenario = 'sample_scenario';
  static const _kLocConsent = 'location_consent';
  static const _kLocConsentAt = 'location_consent_at';
  static const _kHome = 'home_place';

  /// 다른 앱에 갔다 돌아올 때마다 위치를 다시 잡지 않도록 하는 최소 간격.
  /// (안드로이드는 권한 팝업이 닫힐 때도 앱이 다시 열린 것으로 친다.)
  static const _relocateGap = Duration(minutes: 2);

  final SharedPreferences _prefs;
  late final SampleRepository _repo;

  /// 빌드할 때 Supabase 주소·키를 넣었으면 실제 데이터, 아니면 예시 데이터.
  final SupabaseRepository? _live = SupabaseRepository.fromEnvironment();
  bool get isLive => _live != null;
  ConditionsRepository get _source => _live ?? _repo;

  /// 동네 목록 화면용, 장소별 마지막으로 받은 조건.
  final Map<Place, DayConditions> _cache = {};
  DayConditions? cached(Place p) => _cache[p];

  bool onboarded = false;
  List<Place> places = [];
  int selected = 0;

  /// '내 집'으로 고정한 동네. 목록 맨 위에 둔다.
  Place? home;
  Sensitivity sensitivity = const Sensitivity();
  bool morningAlert = false; // 알림은 아직 동작하지 않아 기본은 끔
  int morningAlertMinutes = 7 * 60 + 30;
  bool rainAlert = false;

  /// 위치정보 수집·이용 동의. null 이면 아직 묻지 않음.
  bool? locationConsent;

  /// 동의·거부(철회)한 시각. 동의 기록으로 남긴다.
  DateTime? locationConsentAt;

  bool _locating = false;
  DateTime? _locatedAt;

  /// 지금 있는 동(위치를 잡은 결과). 내 집 동에 있어서 목록에 따로 줄이 없어도 남는다. 모르면 null.
  Place? _here;

  DayConditions? conditions;
  bool loading = false;
  Object? error;

  SampleScenario get scenario => _repo.scenario;
  Place? get place => places.isEmpty ? null : places[selected.clamp(0, places.length - 1)];

  static Future<AppState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = AppState._(prefs);
    s.onboarded = prefs.getBool(_kOnboarded) ?? false;
    s.places = _decodePlaces(prefs.getString(_kPlaces));
    s.selected = prefs.getInt(_kSelected) ?? 0;
    final home = prefs.getString(_kHome);
    if (home != null) s.home = Place.fromJson(jsonDecode(home) as Map<String, dynamic>);
    final sens = prefs.getString(_kSens);
    if (sens != null) s.sensitivity = Sensitivity.fromJson(jsonDecode(sens) as Map<String, dynamic>);
    s.morningAlert = prefs.getBool(_kMorning) ?? false;
    s.morningAlertMinutes = prefs.getInt(_kMorningAt) ?? 7 * 60 + 30;
    s.rainAlert = prefs.getBool(_kRainAlert) ?? false;
    s.locationConsent = prefs.getBool(_kLocConsent);
    s.locationConsentAt = DateTime.tryParse(prefs.getString(_kLocConsentAt) ?? '');
    s._here = s.places.where((p) => p.isCurrent).firstOrNull;
    // 지금 위치를 모르면 내 집부터 보여 준다(위치를 잡으면 locateAndShow 가 바꾼다).
    if (s._here == null && s.places.contains(s.home)) s.selected = s.places.indexOf(s.home!);
    final sc = prefs.getInt(_kScenario) ?? 0;
    s._repo = SampleRepository(SampleScenario.values[sc.clamp(0, SampleScenario.values.length - 1)]);
    return s;
  }

  static List<Place> _decodePlaces(String? raw) {
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => Place.fromJson(e as Map<String, dynamic>)).toList();
    } on FormatException {
      return [];
    }
  }

  Future<void> _savePlaces() => _prefs.setString(_kPlaces, jsonEncode(places.map((p) => p.toJson()).toList()));

  Future<void> completeOnboarding({required List<Place> picked, required Sensitivity sens}) async {
    places = [...picked];
    selected = 0;
    _here = places.where((p) => p.isCurrent).firstOrNull;
    sensitivity = sens;
    onboarded = true;
    await _savePlaces();
    await _prefs.setInt(_kSelected, 0);
    await _prefs.setString(_kSens, jsonEncode(sens.toJson()));
    await _prefs.setBool(_kOnboarded, true);
    notifyListeners();
    await refresh();
  }

  Future<void> resetOnboarding() async {
    onboarded = false;
    await _prefs.setBool(_kOnboarded, false);
    notifyListeners();
  }

  /// 마지막으로 시작한 [refresh] 번호. 앞선 요청이 늦게 끝나도 화면을 덮어쓰지 않게 한다.
  /// (앱을 켜면 저장된 동네 날씨를 받는 중에 위치를 잡아 새 동네를 또 받는다. 저장된 동네 쪽이
  /// 즉시 수집 대기로 더 오래 걸리면, 늦게 온 그 결과가 지금 위치 날씨를 덮어써서 새로고침해야 고쳐졌다.)
  int _refreshSeq = 0;

  Future<void> refresh() async {
    final p = place;
    if (p == null) return;
    final seq = ++_refreshSeq;
    loading = true;
    error = null;
    notifyListeners();
    try {
      final c = await _source.load(p);
      _cache[p] = c;
      _syncWidget(p, c);
      if (seq != _refreshSeq) return; // 더 새 요청이 있다 — 목록 점수용으로 받아 두기만 한다.
      conditions = c;
      unawaited(_loadOthers(p));
      if (rainAlert) unawaited(_scheduleRain(c));
    } catch (e, st) {
      // 사용자에게는 일반 문구만 보여주고, 상세는 로그로만 남긴다.
      debugPrint('conditions load failed: $e\n$st');
      if (seq == _refreshSeq) error = e;
    } finally {
      if (seq == _refreshSeq) loading = false;
      notifyListeners();
    }
  }

  /// 홈 화면 위젯이 보여 줄 곳: 늘 지금 위치. 모르면 내 집, 그것도 없으면 목록 맨 앞.
  /// (보여 줄 이름, 날씨를 가져올 목록 줄) — 내 집 동에 있으면 현재 위치 줄이 내 집 줄과 합쳐져 있다.
  (Place, Place)? get _widgetTarget {
    final h = _here;
    if (h != null) {
      final row = places.contains(h) ? h : places.where((p) => _sameDong(p, h)).firstOrNull;
      if (row != null) return (h, row);
    }
    if (places.contains(home)) return (home!, home!);
    return places.isEmpty ? null : (places.first, places.first);
  }

  void _syncWidget(Place p, DayConditions c) {
    final t = _widgetTarget;
    if (t != null && t.$2 == p) unawaited(HomeWidgetSync.push(t.$1, c, sensitivity));
  }

  /// 위치·위치 동의·목록·민감 항목이 바뀌면 위젯도 바로 맞춘다(날씨를 새로 받을 때만 바뀌면
  /// 동의를 철회해도 위젯에 현재 동네가 남는다). 그 곳 날씨가 아직 없으면 받아 온다.
  void _syncWidgetNow() {
    final row = _widgetTarget?.$2;
    if (row == null) return;
    final c = _cache[row];
    if (c != null) {
      _syncWidget(row, c);
    } else {
      unawaited(_loadQuietly(row));
    }
  }

  /// 선택한 곳 말고 나머지 동네도 목록 점수용으로 받아 둔다. 실패해도 조용히 넘어간다.
  Future<void> _loadOthers(Place except) async {
    for (final p in [...places]) {
      if (p != except) await _loadQuietly(p);
    }
  }

  Future<void> _loadQuietly(Place p) async {
    try {
      final c = _cache[p] = await _source.load(p);
      _syncWidget(p, c);
      notifyListeners();
    } catch (e) {
      debugPrint('background load failed: $e');
    }
  }

  Future<void> selectPlace(int i) async {
    if (i < 0 || i >= places.length || i == selected) return;
    selected = i;
    await _prefs.setInt(_kSelected, i);
    notifyListeners();
    await refresh();
  }

  /// 이미 있으면 false.
  Future<bool> addPlace(Place p) async {
    if (places.contains(p)) return false;
    places = [...places, p];
    await _savePlaces();
    notifyListeners();
    // 목록에 바로 점수가 보이게 새 동네 날씨를 받아 둔다(안 그러면 다음 새로고침까지 '불러오는 중').
    unawaited(_loadQuietly(p));
    return true;
  }

  /// [p]를 '내 집'으로 고정해 목록 맨 위로 올린다(첫 화면은 그대로). 이미 내 집이면 고정만 푼다.
  /// 현재 위치는 움직이면 바뀌므로, 지금 그 동을 일반 동네로 떼어 내 고정한다(현재 위치 칸은 그대로 남는다).
  /// 동을 못 찾은 현재 위치는 고정할 수 없다(false).
  Future<bool> toggleHome(Place p) async {
    final fromCurrent = p.isCurrent;
    if (fromCurrent) {
      if (p.code == null) return false;
      p = Place(p.name, p.lat, p.lon, code: p.code, area: p.area);
    }
    // 현재 위치 칸에서 누르면 늘 고정(이미 그 동이 내 집이어도 풀지 않는다).
    if (home == p && !fromCurrent) {
      home = null;
      await _prefs.remove(_kHome);
      notifyListeners();
      return true;
    }
    final shown = place;
    home = p;
    // 현재 위치가 내 집과 같은 동이면 한 줄만 둔다.
    places = [p, ...places.where((x) => x != p && !_sameDong(x, p))];
    // 첫 화면은 바꾸지 않는다. 보던 현재 위치 줄이 합쳐졌으면 같은 동인 내 집 줄을 가리킨다.
    final i = shown == null ? -1 : places.indexOf(shown);
    selected = i < 0 ? 0 : i;
    await _savePlaces();
    await _prefs.setInt(_kSelected, selected);
    await _prefs.setString(_kHome, jsonEncode(p.toJson()));
    notifyListeners();
    _syncWidgetNow();
    return true;
  }

  static bool _sameDong(Place a, Place b) => a.code != null && a.code == b.code;

  Future<void> removePlace(int i) async {
    if (places.length <= 1) return;
    if (places[i] == home) {
      home = null;
      await _prefs.remove(_kHome);
    }
    final wasSelected = i == selected;
    if (places[i].isCurrent) _here = null;
    places = [...places]..removeAt(i);
    if (wasSelected) {
      selected = 0;
    } else if (i < selected) {
      selected--; // 앞쪽을 지우면 별표한 동네가 한 칸 당겨진다.
    }
    await _savePlaces();
    await _prefs.setInt(_kSelected, selected);
    notifyListeners();
    _syncWidgetNow();
    if (wasSelected) await refresh();
  }

  Future<void> setSensitivity(Sensitivity s) async {
    sensitivity = s;
    await _prefs.setString(_kSens, jsonEncode(s.toJson()));
    notifyListeners();
    _syncWidgetNow();
  }

  /// 켤 때 알림 권한을 묻는다. 거절하면 바꾸지 않고 false.
  Future<bool> setMorningAlert(bool on, [int? minutes]) async {
    if (on && !await Alerts.requestPermission()) return false;
    morningAlert = on;
    if (minutes != null) morningAlertMinutes = minutes;
    await _prefs.setBool(_kMorning, on);
    await _prefs.setInt(_kMorningAt, morningAlertMinutes);
    notifyListeners();
    await Alerts.morning(on ? morningAlertMinutes : null);
    return true;
  }

  /// 켤 때 알림 권한을 묻는다. 거절하면 바꾸지 않고 false.
  Future<bool> setRainAlert(bool on) async {
    if (on && !await Alerts.requestPermission()) return false;
    rainAlert = on;
    await _prefs.setBool(_kRainAlert, on);
    notifyListeners();
    if (on) {
      if (conditions != null) await _scheduleRain(conditions!);
    } else {
      await Alerts.rain(null, '');
    }
    return true;
  }

  /// 3시간 안 비 소식이면 한 시간 전 알림을 예약한다. 같은 비 소식은 한 번만(새로고침마다 다시 울리지 않게).
  Future<void> _scheduleRain(DayConditions c) async {
    final at = upcomingRain(c, DateTime.now());
    if (at == null) return;
    final key = '${c.placeName} ${at.toIso8601String()}';
    if (_prefs.getString(_kRainNotified) == key) return;
    await _prefs.setString(_kRainNotified, key);
    await Alerts.rain(at, c.placeName);
  }

  /// 위치정보 동의·거부를 기록한다. 거부(철회)하면 저장해 둔 현재 위치를 지운다.
  /// 현재 위치 말고 남는 동네가 없으면 지우지 않고 false.
  Future<bool> setLocationConsent(bool on) async {
    var reload = false;
    // 온보딩에서 거절하면 지울 현재 위치가 없다. 거절만 기록한다.
    if (!on && places.any((p) => p.isCurrent)) {
      final rest = places.where((p) => !p.isCurrent).toList();
      if (rest.isEmpty) return false;
      final cur = place;
      reload = cur != null && cur.isCurrent;
      places = rest;
      selected = reload ? 0 : rest.indexOf(cur!).clamp(0, rest.length - 1);
      _cache.removeWhere((p, _) => p.isCurrent);
      _locatedAt = null;
      _here = null;
      await _savePlaces();
      await _prefs.setInt(_kSelected, selected);
    }
    locationConsent = on;
    locationConsentAt = DateTime.now();
    await _prefs.setBool(_kLocConsent, on);
    await _prefs.setString(_kLocConsentAt, locationConsentAt!.toIso8601String());
    notifyListeners();
    _syncWidgetNow();
    if (reload) await refresh();
    return true;
  }

  /// 위치를 잡는 함수. 테스트에서 바꿔 끼운다.
  @visibleForTesting
  Future<LocationResult> Function() locate = currentPlace;

  /// 앱을 켰을 때. 막 켠 기기는 GPS 가 아직 위치를 못 잡아 제한 시간(15초) 안에 실패하곤 한다 —
  /// 그대로 두면 지난번 동네가 남아 새로고침을 눌러야 고쳐졌다. 제때 못 잡은 경우만 [retryAfter] 뒤에 한 번 더 찾는다
  /// (권한·위치 서비스 문제는 다시 찾아도 같고, 권한 팝업이 또 뜨므로 다시 찾지 않는다).
  Future<LocationResult?> locateOnLaunch({Duration retryAfter = const Duration(seconds: 5)}) async {
    final r = await locateAndShow();
    if (r is! LocationFail || !r.retryable) return r;
    final tried = _locatedAt;
    await Future<void>.delayed(retryAfter);
    // 그새 다른 곳(앱 복귀·새로고침)에서 다시 찾았으면 그 결과를 둔다.
    if (_locatedAt != tried) return null;
    return locateAndShow(force: true);
  }

  /// 동의했으면 위치를 다시 잡아 '현재 위치'를 맨 앞에 두고 첫 화면에 보여 준다.
  /// 동의 전·이미 찾는 중·[_relocateGap] 안에 다시 부르면(force 아니면) 아무것도 안 하고 null.
  Future<LocationResult?> locateAndShow({bool force = false}) async {
    if (locationConsent != true || _locating) return null;
    final last = _locatedAt;
    if (!force && last != null && DateTime.now().difference(last) < _relocateGap) return null;
    _locating = true;
    // 성공이 아니라 '시도'로 간격을 센다. 시스템 위치 팝업이 닫힐 때도 앱이 다시 열린 것으로 쳐서,
    // 실패 뒤 곧바로 다시 찾으면 팝업 → 닫힘 → 다시 찾기가 끝없이 되풀이된다.
    _locatedAt = DateTime.now();
    try {
      final r = await locate();
      if (r is LocationOk) {
        // 동네가 바뀌었을 수 있으니 이전 현재 위치 값은 버린다(같은 '현재 위치' 키를 쓴다).
        _cache.removeWhere((p, _) => p.isCurrent);
        // 내 집은 늘 맨 위, 현재 위치는 그다음. 지금 내 집 동에 있으면 현재 위치 줄은 따로 두지 않는다.
        final h = places.contains(home) ? home : null;
        final atHome = h != null && _sameDong(r.place, h);
        places = [?h, if (!atHome) r.place, ...places.where((p) => !p.isCurrent && p != h)];
        selected = atHome ? 0 : places.indexOf(r.place);
        _here = r.place;
        await _savePlaces();
        await _prefs.setInt(_kSelected, selected);
        notifyListeners();
        _syncWidgetNow();
        await refresh();
      } else if (places.contains(home)) {
        // 지금 위치를 모르면 내 집을 보여 준다(홈 화면·위젯 모두).
        _here = null;
        selected = places.indexOf(home!);
        await _prefs.setInt(_kSelected, selected);
        notifyListeners();
        _syncWidgetNow();
        await refresh();
      }
      return r;
    } finally {
      _locating = false;
    }
  }

  Future<void> setScenario(SampleScenario s) async {
    _repo.scenario = s;
    await _prefs.setInt(_kScenario, s.index);
    await refresh();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
