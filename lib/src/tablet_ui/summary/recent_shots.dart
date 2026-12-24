import 'package:flutter/material.dart';
import 'package:logging/logging.dart';
import 'package:reaprime/src/models/data/shot_record.dart' as domain;
import 'package:reaprime/src/models/data/shot_snapshot.dart';
import 'package:reaprime/src/models/data/taste_point.dart';
import 'package:reaprime/src/models/device/machine.dart';
import 'package:reaprime/src/services/storage/storage_service.dart';
import 'package:reaprime/src/tablet_ui/charts/curve_samples.dart';
import 'package:reaprime/src/tablet_ui/charts/shot_story_chart.dart';
import 'package:reaprime/src/tablet_ui/dial_widgets.dart';
import 'package:reaprime/src/tablet_ui/panels/shot_history_query.dart';
import 'package:reaprime/src/tablet_ui/summary/taste_map.dart';

const Duration recentShotsWindow = Duration(days: 10);
const int _maxRecentCurves = 20;
const int _maxPastTastes = 30;

class RecentShots extends ChangeNotifier {
  static final Logger _log = Logger('RecentShots');

  final StorageService storage;
  final String shotId;
  final String recipe;
  final DateTime now;

  List<PastTaste> _tastes = const [];
  LastShotOverlay? _last;
  bool _lastWasYesterday = false;
  RecentShotsOverlay? _recent;
  final List<CurveSamples> _owned = [];
  bool _disposed = false;

  RecentShots({
    required this.storage,
    required this.shotId,
    required this.recipe,
    required this.now,
  });

  List<PastTaste> get tastes => _tastes;

  LastShotOverlay? get last => _last;

  String get lastName => _lastWasYesterday ? 'yesterday' : 'last shot';

  RecentShotsOverlay? get recent => _recent;

  Future<void> load() async {
    try {
      final page = await loadShotPage(
        storage,
        offset: 0,
        limit: 60,
        query: (
          search: null,
          minEnjoyment: null,
          profileTitle: recipe,
          beanBatchId: null,
          coffeeName: null,
          coffeeRoaster: null,
        ),
      );
      if (_disposed) return;
      final past =
          page
              .where(
                (shot) => shot.id != shotId && !shot.timestamp.isAfter(now),
              )
              .toList()
            ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      _tastes = _tastesOf(past);
      notifyListeners();
      await _loadCurves(past);
    } catch (error, stackTrace) {
      _log.warning('Could not load earlier shots', error, stackTrace);
    }
  }

  static List<PastTaste> _tastesOf(List<domain.ShotRecord> shots) {
    final tastes = <PastTaste>[];
    for (final shot in shots) {
      final taste = TastePoint.fromExtras(shot.annotations?.extras);
      if (taste == null) continue;
      tastes.add((taste: taste, rating: shot.annotations?.enjoyment));
      if (tastes.length == _maxPastTastes) break;
    }
    return tastes;
  }

  Future<void> _loadCurves(List<domain.ShotRecord> past) async {
    final oldest = now.subtract(recentShotsWindow);
    final recent = <PastCurve>[];
    for (final (index, meta) in past.take(_maxRecentCurves).indexed) {
      final inWindow = !meta.timestamp.isBefore(oldest);
      if (index > 0 && !inWindow) break;
      if (index > 0) await WidgetsBinding.instance.endOfFrame;
      if (_disposed) return;
      final curve = await _loadCurve(meta);
      if (_disposed) return;
      if (curve == null) continue;
      if (_last == null) {
        _last = LastShotOverlay(curve);
        _lastWasYesterday = _isYesterday(meta.timestamp);
        notifyListeners();
      }
      if (inWindow) recent.add(curve);
    }
    if (recent.length < 2) return;
    _recent = RecentShotsOverlay(recent);
    notifyListeners();
  }

  bool _isYesterday(DateTime time) {
    final local = time.toLocal();
    final today = now.toLocal();
    return DateUtils.isSameDay(
      local,
      DateTime(today.year, today.month, today.day - 1),
    );
  }

  Future<PastCurve?> _loadCurve(domain.ShotRecord meta) async {
    final stored = await storage.getShot(meta.id);
    final measurements = _brewing(stored?.measurements ?? const []);
    final duration = extractionDuration(measurements);
    if (_disposed || duration == null) return null;
    final samples = CurveSamples.fromMeasurements(measurements);
    _owned.add(samples);
    if (!samples.hasPressureOrFlow) return null;
    final seconds = duration.inMilliseconds / 1000;
    return PastCurve(
      samples: samples,
      seconds: seconds,
      label:
          '${formatShortWeekday(meta.timestamp.toLocal())} '
          '${seconds.round()} s',
    );
  }

  static List<ShotSnapshot> _brewing(List<ShotSnapshot> measurements) {
    final last = measurements.lastIndexWhere(
      (sample) => sample.machine.state.state == MachineState.espresso,
    );
    return last < 0 ? measurements : measurements.sublist(0, last + 1);
  }

  @override
  void dispose() {
    _disposed = true;
    for (final samples in _owned) {
      samples.dispose();
    }
    super.dispose();
  }
}
