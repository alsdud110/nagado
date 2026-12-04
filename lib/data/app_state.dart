import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  static const _kScenario = 'sample_scenario';
  static const _kLocConsent = 'location_consent';
  static const _kLocConsentAt = 'location_consent_at';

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
  Sensitivity sensitivity = const Sensitivity();
  bool morningAlert = true;
  int morningAlertMinutes = 7 * 60 + 30;
  bool rainAlert = true;

  /// 위치정보 수집·이용 동의. null 이면 아직 묻지 않음.
  bool? locationConsent;

  /// 동의·거부(철회)한 시각. 동의 기록으로 남긴다.
  DateTime? locationConsentAt;

  bool _locating = false;
  DateTime? _locatedAt;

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
    final sens = prefs.getString(_kSens);
    if (sens != null) s.sensitivity = Sensitivity.fromJson(jsonDecode(sens) as Map<String, dynamic>);
    s.morningAlert = prefs.getBool(_kMorning) ?? true;
    s.morningAlertMinutes = prefs.getInt(_kMorningAt) ?? 7 * 60 + 30;
    s.rainAlert = prefs.getBool(_kRainAlert) ?? true;
    s.locationConsent = prefs.getBool(_kLocConsent);
    s.locationConsentAt = DateTime.tryParse(prefs.getString(_kLocConsentAt) ?? '');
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

  Future<void> refresh() async {
    final p = place;
    if (p == null) return;
    loading = true;
    error = null;
    notifyListeners();
    try {
      conditions = await _source.load(p);
      _cache[p] = conditions!;
      unawaited(_loadOthers(p));
    } catch (e, st) {
      // 사용자에게는 일반 문구만 보여주고, 상세는 로그로만 남긴다.
      debugPrint('conditions load failed: $e\n$st');
      error = e;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// 선택한 곳 말고 나머지 동네도 목록 점수용으로 받아 둔다. 실패해도 조용히 넘어간다.
  Future<void> _loadOthers(Place except) async {
    for (final p in [...places]) {
      if (p == except) continue;
      try {
        _cache[p] = await _source.load(p);
        notifyListeners();
      } catch (e) {
        debugPrint('background load failed: $e');
      }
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
    return true;
  }

  Future<void> removePlace(int i) async {
    if (places.length <= 1) return;
    final wasSelected = i == selected;
    places = [...places]..removeAt(i);
    if (selected >= places.length || wasSelected) selected = 0;
    await _savePlaces();
    await _prefs.setInt(_kSelected, selected);
    notifyListeners();
    if (wasSelected) await refresh();
  }

  Future<void> setSensitivity(Sensitivity s) async {
    sensitivity = s;
    await _prefs.setString(_kSens, jsonEncode(s.toJson()));
    notifyListeners();
  }

  Future<void> setMorningAlert(bool on, [int? minutes]) async {
    morningAlert = on;
    if (minutes != null) morningAlertMinutes = minutes;
    await _prefs.setBool(_kMorning, on);
    await _prefs.setInt(_kMorningAt, morningAlertMinutes);
    notifyListeners();
  }

  Future<void> setRainAlert(bool on) async {
    rainAlert = on;
    await _prefs.setBool(_kRainAlert, on);
    notifyListeners();
  }

  /// 위치정보 동의·거부를 기록한다. 거부(철회)하면 저장해 둔 현재 위치를 지운다.
  /// 현재 위치 말고 남는 동네가 없으면 지우지 않고 false.
  Future<bool> setLocationConsent(bool on) async {
    var reload = false;
    if (!on) {
      final rest = places.where((p) => !p.isCurrent).toList();
      if (rest.isEmpty) return false;
      final cur = place;
      reload = cur != null && cur.isCurrent;
      places = rest;
      selected = reload ? 0 : rest.indexOf(cur!).clamp(0, rest.length - 1);
      _cache.removeWhere((p, _) => p.isCurrent);
      _locatedAt = null;
      await _savePlaces();
      await _prefs.setInt(_kSelected, selected);
    }
    locationConsent = on;
    locationConsentAt = DateTime.now();
    await _prefs.setBool(_kLocConsent, on);
    await _prefs.setString(_kLocConsentAt, locationConsentAt!.toIso8601String());
    notifyListeners();
    if (reload) await refresh();
    return true;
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
      final r = await currentPlace();
      if (r is LocationOk) {
        // 동네가 바뀌었을 수 있으니 이전 현재 위치 값은 버린다(같은 '현재 위치' 키를 쓴다).
        _cache.removeWhere((p, _) => p.isCurrent);
        places = [r.place, ...places.where((p) => !p.isCurrent)];
        selected = 0;
        await _savePlaces();
        await _prefs.setInt(_kSelected, 0);
        notifyListeners();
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
