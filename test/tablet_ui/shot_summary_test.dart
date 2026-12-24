import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reaprime/src/controllers/shot_review_session.dart';
import 'package:reaprime/src/models/data/shot_annotations.dart';
import 'package:reaprime/src/models/data/taste_point.dart';
import 'package:reaprime/src/tablet_ui/charts/shot_story_chart.dart';
import 'package:reaprime/src/tablet_ui/summary/taste_map.dart';

import '../helpers/dial_harness.dart';

String _figure(WidgetTester tester, String id) =>
    tester.widget<Text>(dialKey('chart-$id')).textSpan!.toPlainText();

ChartOverlay? _overlay(WidgetTester tester) =>
    tester.widget<ShotStoryChart>(dialKey('summary-chart')).overlay;

Future<void> _finish(WidgetTester tester, DialHarness dial) async {
  await dial.pump(tester);
  await dial.finishShot(tester, 'today');
  await dial.persistence.persistShot(dial.shot('today'));
  for (var i = 0; i < 12; i++) {
    await tester.pump();
  }
}

Future<void> _openChart(WidgetTester tester) async {
  await tapKey(tester, 'summary-page-chart');
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tapping the map logs, moves and clears the taste', (
    tester,
  ) async {
    final dial = DialHarness();
    await _finish(tester, dial);
    expect(dialKey('taste-prompt'), findsOneWidget);
    final map = tester.getRect(dialKey('taste-map'));

    await tester.tapAt(map.center);
    await tester.pump();
    expect(dialKey('taste-prompt'), findsNothing);
    expect(
      dialText(tester, 'taste-status'),
      'Logged: balanced. Keep everything the same.',
    );

    await tester.tapAt(map.center + Offset(map.width * 0.15, 0));
    await tester.pump();
    expect(dialText(tester, 'taste-status'), contains('a bit bitter'));

    await tester.tapAt(tester.getCenter(dialKey('taste-marker')));
    await tester.pump();
    expect(dialKey('taste-marker'), findsNothing);

    await tapKey(tester, 'taste-strong');
    await tester.pump(shotReviewSaveDelay);
    await dial.settle(tester);
    expect(
      TastePoint.fromExtras(dial.storage.shots['today']!.annotations?.extras),
      TastePoint(balance: 0, strength: 0.75),
    );
    await tapKey(tester, 'summary-done');
  });

  testWidgets('earlier tastes appear once this shot is logged', (tester) async {
    final dial = DialHarness();
    dial.storage.shots['before'] = dial.shot(
      'before',
      at: DateTime(2026, 12, 20, 8),
      annotations: ShotAnnotations(
        enjoyment: 6,
        extras: {'taste': TastePoint(balance: 0.4, strength: 0.1).toJson()},
      ),
    );
    await _finish(tester, dial);
    final past = tester.widget<TasteMap>(find.byType(TasteMap)).past;
    expect(past, [
      (taste: TastePoint(balance: 0.4, strength: 0.1), rating: 6.0),
    ]);
    await tapKey(tester, 'summary-done');
  });

  testWidgets('the chart compares with yesterday and the last ten days', (
    tester,
  ) async {
    final dial = DialHarness();
    dial.storage.shots['ancient'] = dial.shot(
      'ancient',
      at: DateTime(2026, 11, 2, 8),
    );
    dial.storage.shots['monday'] = dial.shot(
      'monday',
      at: DateTime(2026, 12, 14, 8),
      heatingSamples: 30,
    );
    dial.storage.shots['yesterday'] = dial.shot(
      'yesterday',
      at: DateTime(2026, 12, 20, 8),
    );
    dial.storage.shots['other recipe'] = dial.shot(
      'other recipe',
      at: DateTime(2026, 12, 20, 9),
      workflow: dial.current.copyWith(
        profile: dial.current.profile.copyWith(title: 'Something else'),
      ),
    );
    await _finish(tester, dial);
    await _openChart(tester);
    expect(_overlay(tester), isNull);
    expect(find.text('vs yesterday'), findsOneWidget);

    await tapKey(tester, 'chart-vs-last');
    await tester.pumpAndSettle();
    expect(_overlay(tester), isA<LastShotOverlay>());
    expect(_figure(tester, 'comparison'), '27 seconds');
    expect(find.text('Shorter than yesterday'), findsOneWidget);

    await tapKey(tester, 'chart-vs-recent');
    await tester.pumpAndSettle();
    expect(_overlay(tester)!.curves, hasLength(2));
    expect(_figure(tester, 'comparison'), '22 to 27 seconds');

    await tapKey(tester, 'chart-only-this');
    await tester.pumpAndSettle();
    expect(_overlay(tester), isNull);
    expect(tester.takeException(), isNull);
    await tapKey(tester, 'summary-done');
  });

  testWidgets('with no earlier shots there is nothing to compare', (
    tester,
  ) async {
    final dial = DialHarness();
    await _finish(tester, dial);
    await _openChart(tester);
    expect(dialKey('chart-only-this'), findsNothing);
    await tapKey(tester, 'summary-done');
  });

  testWidgets('dragging the chart reads a moment, swiping the page returns', (
    tester,
  ) async {
    final dial = DialHarness();
    await _finish(tester, dial);
    await _openChart(tester);
    final chart = tester.getRect(dialKey('story-scrub'));
    final gesture = await tester.startGesture(chart.center);
    await gesture.moveBy(const Offset(-40, 0));
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    expect(dialKey('chart-pressure'), findsOneWidget);
    await gesture.up();
    await tester.pump();
    expect(dialKey('chart-time'), findsOneWidget);

    await tester.dragFrom(
      tester.getCenter(dialKey('chart-time')),
      const Offset(600, 0),
    );
    await tester.pumpAndSettle();
    expect(dialKey('taste-map'), findsOneWidget);
    await tapKey(tester, 'summary-done');
  });

  test('a taste survives storage and rejects damaged values', () {
    final taste = TastePoint(balance: -0.333, strength: 2);
    expect(taste, TastePoint(balance: -0.33, strength: 1));
    expect(TastePoint.fromExtras({'taste': taste.toJson()}), taste);
    expect(taste.description, 'a bit sour and very strong');
    for (final damaged in [
      null,
      'sour',
      {'balance': 1},
      {'balance': double.nan, 'strength': 0},
    ]) {
      expect(TastePoint.fromExtras({'taste': damaged}), isNull);
    }
  });
}
