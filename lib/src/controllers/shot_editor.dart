import 'package:reaprime/src/controllers/persistence_controller.dart';
import 'package:reaprime/src/models/data/shot_annotations.dart';
import 'package:reaprime/src/models/data/shot_record.dart';
import 'package:reaprime/src/models/data/taste_point.dart';
import 'package:reaprime/src/models/data/workflow_context.dart';

class ShotNotFoundException implements Exception {
  final String shotId;

  const ShotNotFoundException(this.shotId);

  @override
  String toString() => 'Shot $shotId is not stored';
}

class ShotEdit {
  final double? enjoyment;
  final bool clearEnjoyment;
  final String? espressoNotes;
  final double? actualDoseWeight;
  final String? grinderSetting;
  final TastePoint? taste;
  final bool clearTaste;

  const ShotEdit({
    this.enjoyment,
    this.clearEnjoyment = false,
    this.espressoNotes,
    this.actualDoseWeight,
    this.grinderSetting,
    this.taste,
    this.clearTaste = false,
  }) : assert(enjoyment == null || !clearEnjoyment),
       assert(taste == null || !clearTaste);

  static const none = ShotEdit();

  bool get isEmpty =>
      enjoyment == null &&
      !clearEnjoyment &&
      espressoNotes == null &&
      actualDoseWeight == null &&
      grinderSetting == null &&
      taste == null &&
      !clearTaste;

  ShotEdit followedBy(ShotEdit later) {
    final laterRates = later.clearEnjoyment || later.enjoyment != null;
    final laterTastes = later.clearTaste || later.taste != null;
    return ShotEdit(
      enjoyment: laterRates ? later.enjoyment : enjoyment,
      clearEnjoyment: laterRates ? later.clearEnjoyment : clearEnjoyment,
      espressoNotes: later.espressoNotes ?? espressoNotes,
      actualDoseWeight: later.actualDoseWeight ?? actualDoseWeight,
      grinderSetting: later.grinderSetting ?? grinderSetting,
      taste: laterTastes ? later.taste : taste,
      clearTaste: laterTastes ? later.clearTaste : clearTaste,
    );
  }

  Map<String, dynamic> toPatch() {
    final annotations = <String, dynamic>{
      if (clearEnjoyment || enjoyment != null) 'enjoyment': enjoyment,
      'espressoNotes': ?espressoNotes,
      'actualDoseWeight': ?actualDoseWeight,
      if (clearTaste || taste != null)
        'extras': {TastePoint.extrasKey: taste?.toJson()},
    };
    return {
      if (annotations.isNotEmpty) 'annotations': annotations,
      if (grinderSetting != null)
        'workflow': {
          'context': {'grinderSetting': grinderSetting},
        },
    };
  }

  Map<String, dynamic>? _extrasFor(Map<String, dynamic>? stored) {
    final taste = this.taste;
    if (taste != null) {
      return {...?stored, TastePoint.extrasKey: taste.toJson()};
    }
    if (!clearTaste || stored == null) return null;
    return {...stored}..remove(TastePoint.extrasKey);
  }

  ShotRecord applyTo(ShotRecord record) {
    final workflow = record.workflow;
    return record.copyWith(
      annotations: (record.annotations ?? const ShotAnnotations()).copyWith(
        enjoyment: enjoyment,
        clearEnjoyment: clearEnjoyment,
        espressoNotes: espressoNotes,
        actualDoseWeight: actualDoseWeight,
        extras: _extrasFor(record.annotations?.extras),
      ),
      workflow: grinderSetting == null
          ? workflow
          : workflow.copyWith(
              id: workflow.id,
              context: (workflow.context ?? const WorkflowContext()).copyWith(
                grinderSetting: grinderSetting,
              ),
            ),
    );
  }
}

class ShotEditor {
  final PersistenceController persistence;
  final DateTime Function() clock;
  final Map<String, Future<void>> _queues = {};

  ShotEditor({required this.persistence, this.clock = DateTime.now});
  Future<ShotRecord> apply(String shotId, ShotEdit edit) =>
      _serialised(shotId, () async {
        final stored = await persistence.storageService.getShot(shotId);
        if (stored == null) throw ShotNotFoundException(shotId);
        final edited = edit.applyTo(stored);
        if (edited.sameContent(stored)) return stored;
        final updated = edited.copyWith(updatedAt: clock().toUtc());
        await persistence.updateShot(updated, patch: edit.toPatch());
        return updated;
      });

  Future<void> delete(String shotId) =>
      _serialised(shotId, () => persistence.deleteShot(shotId));

  Future<T> _serialised<T>(String shotId, Future<T> Function() action) {
    final previous = _queues[shotId] ?? Future<void>.value();
    final result = previous.then((_) => action());
    final tail = result.then<void>((_) {}, onError: (_) {});
    _queues[shotId] = tail;
    tail.whenComplete(() {
      if (identical(_queues[shotId], tail)) _queues.remove(shotId);
    });
    return result;
  }
}
