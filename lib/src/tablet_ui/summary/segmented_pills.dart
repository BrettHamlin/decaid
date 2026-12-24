import 'package:flutter/material.dart';
import 'package:reaprime/src/tablet_ui/dial_theme.dart';

class SegmentedPills<T> extends StatelessWidget {
  final T selected;
  final ValueChanged<T> onSelected;
  final List<(T value, String label, String key)> options;

  const SegmentedPills({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.options,
  });

  @override
  Widget build(BuildContext context) {
    final theme = DialThemeScope.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: theme.soft,
        shape: StadiumBorder(side: BorderSide(color: theme.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, label, key) in options)
              _buildOption(theme, value, label, key),
          ],
        ),
      ),
    );
  }

  Widget _buildOption(DialTheme theme, T value, String label, String key) {
    final active = value == selected;
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? theme.accent : Colors.transparent,
        shape: const StadiumBorder(),
        child: InkWell(
          key: Key(key),
          customBorder: const StadiumBorder(),
          onTap: () => onSelected(value),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                color: active ? theme.accentInk : theme.foreground,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
