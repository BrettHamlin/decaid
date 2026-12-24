import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;
import 'package:reaprime/src/controllers/shot_review_session.dart';
import 'package:reaprime/src/tablet_ui/charts/curve_samples.dart';
import 'package:reaprime/src/tablet_ui/dial_theme.dart';
import 'package:reaprime/src/tablet_ui/dial_widgets.dart';
import 'package:reaprime/src/tablet_ui/machine_readiness.dart';
import 'package:reaprime/src/tablet_ui/panels/shot_review.dart';
import 'package:reaprime/src/tablet_ui/summary/recent_shots.dart';
import 'package:reaprime/src/tablet_ui/summary/segmented_pills.dart';
import 'package:reaprime/src/tablet_ui/summary/shot_chart_page.dart';
import 'package:reaprime/src/tablet_ui/summary/taste_map.dart';

const Duration _pageSlide = Duration(milliseconds: 280);

class LiveSummary {
  final LiveMode mode;
  final String title;
  final bool stopped;
  final Duration duration;
  final String amountLabel;
  final double? amount;
  final String amountCaption;
  final double temperature;

  const LiveSummary({
    required this.mode,
    required this.title,
    required this.stopped,
    required this.duration,
    required this.amountLabel,
    this.amount,
    required this.amountCaption,
    required this.temperature,
  });

  String get headline {
    if (stopped) return 'Stopped';
    return mode == LiveMode.espresso
        ? 'Enjoy your coffee'
        : '${mode.label} complete';
  }
}

class ShotSummaryView extends StatelessWidget {
  final LiveSummary summary;
  final VoidCallback onDone;
  final VoidCallback? onStopFlush;
  final VoidCallback onPhotoFrame;
  final VoidCallback? onOpenHistory;
  final String recipe;
  final DateTime now;
  final ShotReviewSession? review;
  final CurveSamples? samples;
  final ValueChanged<String>? onUseGrind;

  const ShotSummaryView({
    super.key,
    required this.summary,
    required this.onDone,
    this.onStopFlush,
    required this.onPhotoFrame,
    this.onOpenHistory,
    required this.recipe,
    required this.now,
    this.review,
    this.samples,
    this.onUseGrind,
  });

  @override
  Widget build(BuildContext context) {
    final session = review;
    final curves = samples;
    if (session != null && curves != null) {
      return _ReviewedSummary(view: this, session: session, samples: curves);
    }
    final theme = DialThemeScope.of(context);
    final seconds = summary.duration.inMilliseconds / 1000;
    return DialPanelScaffold(
      key: const Key('shot-summary-view'),
      title: 'Decaid',
      onBack: onDone,
      trailing: onStopFlush == null
          ? null
          : _StopFlushButton(onPressed: onStopFlush!),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 18),
            DialCaption(summary.title),
            const SizedBox(height: 10),
            Text(
              summary.headline,
              key: const Key('summary-headline'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: theme.foreground,
                fontSize: 44,
                fontWeight: FontWeight.w600,
                letterSpacing: -1.4,
              ),
            ),
            const SizedBox(height: 34),
            Row(
              children: [
                _Stat(
                  value: '${seconds.toStringAsFixed(1)} s',
                  caption: 'Duration',
                ),
                _Stat(
                  value: summary.amountLabel,
                  caption: summary.amountCaption,
                ),
                _Stat(
                  value: '${summary.temperature.round()}°C',
                  caption: 'Temperature',
                ),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                DialPillButton(
                  key: const Key('summary-photo-frame'),
                  label: 'Photo frame',
                  icon: LucideIcons.image,
                  onPressed: onPhotoFrame,
                ),
                const SizedBox(width: 14),
                if (onOpenHistory != null) ...[
                  DialPillButton(
                    label: 'Shot history',
                    icon: LucideIcons.history,
                    onPressed: onOpenHistory,
                  ),
                  const SizedBox(width: 14),
                ],
                const Spacer(),
                DialPillButton(
                  key: const Key('summary-done'),
                  label: 'Done',
                  gradient: [theme.accent, theme.accent],
                  ink: theme.accentInk,
                  onPressed: onDone,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StopFlushButton extends StatelessWidget {
  final VoidCallback onPressed;

  const _StopFlushButton({required this.onPressed});

  @override
  Widget build(BuildContext context) => DialPillButton(
    key: const Key('summary-stop-flush'),
    label: 'Stop flush',
    icon: LucideIcons.droplets,
    onPressed: onPressed,
  );
}

class _Stat extends StatelessWidget {
  final String value;
  final String caption;

  const _Stat({required this.value, required this.caption});

  @override
  Widget build(BuildContext context) {
    final theme = DialThemeScope.of(context);
    return Expanded(
      child: Container(
        margin: const EdgeInsets.only(right: 14),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: theme.soft,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: theme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: theme.foreground,
                fontSize: 30,
                fontWeight: FontWeight.w600,
                fontFeatures: tabularFigures,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: theme.muted, fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }
}

enum _SummaryPage { taste, chart }

class _ReviewedSummary extends StatefulWidget {
  final ShotSummaryView view;
  final ShotReviewSession session;
  final CurveSamples samples;

  const _ReviewedSummary({
    required this.view,
    required this.session,
    required this.samples,
  });

  @override
  State<_ReviewedSummary> createState() => _ReviewedSummaryState();
}

class _ReviewedSummaryState extends State<_ReviewedSummary> {
  late PageController _pages = PageController(initialPage: _page.index);
  late final RecentShots _recent = RecentShots(
    storage: widget.session.editor.persistence.storageService,
    shotId: widget.session.shotId,
    recipe: widget.view.recipe,
    now: widget.view.now,
  );
  _SummaryPage _page = _SummaryPage.taste;
  ReviewTextField? _editing;

  @override
  void initState() {
    super.initState();
    unawaited(_recent.load());
  }

  @override
  void dispose() {
    _pages.dispose();
    _recent.dispose();
    super.dispose();
  }

  void _show(_SummaryPage page) {
    if (page == _page) return;
    unawaited(
      _pages.animateToPage(
        page.index,
        duration: _pageSlide,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _closeEditor() {
    final previous = _pages;
    setState(() {
      _editing = null;
      _pages = PageController(initialPage: _page.index);
    });
    previous.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = DialThemeScope.of(context);
    final view = widget.view;
    final editing = _editing;
    if (editing != null) {
      return ReviewTextEditor(
        field: editing,
        session: widget.session,
        onClose: _closeEditor,
      );
    }
    return DialPanelScaffold(
      key: const Key('shot-summary-view'),
      title: view.summary.headline,
      titleKey: const Key('summary-headline'),
      onBack: view.onDone,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (view.onStopFlush case final onStopFlush?) ...[
            _StopFlushButton(onPressed: onStopFlush),
            const SizedBox(width: 12),
          ],
          SegmentedPills<_SummaryPage>(
            selected: _page,
            onSelected: _show,
            options: const [
              (_SummaryPage.taste, 'Taste', 'summary-page-taste'),
              (_SummaryPage.chart, 'Chart', 'summary-page-chart'),
            ],
          ),
          const SizedBox(width: 12),
          DialPillButton(
            key: const Key('summary-done'),
            label: 'Done',
            gradient: [theme.accent, theme.accent],
            ink: theme.accentInk,
            onPressed: view.onDone,
          ),
        ],
      ),
      child: PageView(
        controller: _pages,
        onPageChanged: (index) =>
            setState(() => _page = _SummaryPage.values[index]),
        children: [_buildTaste(), _buildChart()],
      ),
    );
  }

  Widget _buildTaste() => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        flex: 11,
        child: ListenableBuilder(
          listenable: _recent,
          builder: (context, _) =>
              TastePanel(session: widget.session, past: _recent.tastes),
        ),
      ),
      const SizedBox(width: 28),
      Expanded(
        flex: 9,
        child: ShotReviewPanel(
          session: widget.session,
          afterShot: true,
          onEditText: (field) => setState(() => _editing = field),
          onUseGrind: widget.view.onUseGrind,
        ),
      ),
    ],
  );

  Widget _buildChart() {
    final summary = widget.view.summary;
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) => ShotChartPage(
        samples: widget.samples,
        seconds: summary.duration.inMilliseconds / 1000,
        yieldGrams:
            widget.session.record?.annotations?.actualYield ?? summary.amount,
        recent: _recent,
        visible: _page == _SummaryPage.chart,
      ),
    );
  }
}
