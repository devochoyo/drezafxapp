import 'package:flutter/material.dart';

import '../../screens/common/dz_theme.dart';
import 'drawing_models.dart';

/// Compact style bar shown when a shape is selected (top-centre).
class DrawingStyleBar extends StatelessWidget {
  const DrawingStyleBar({
    super.key,
    required this.shape,
    required this.onStyleChanged,
    required this.onDelete,
  });

  final DrawingShape shape;
  final ValueChanged<DrawingStyle> onStyleChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final style = shape.style;

    // Position tools use TradingView colours; only deletion is offered.
    if (shape.type == DrawingType.longPosition ||
        shape.type == DrawingType.shortPosition) {
      return Material(
        color: DzColors.elevated,
        borderRadius: BorderRadius.circular(24),
        elevation: 4,
        child: IconButton(
          icon: const Icon(Icons.delete_outline, size: 24),
          color: DzColors.danger,
          onPressed: onDelete,
          tooltip: 'Delete',
        ),
      );
    }

    final colors = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in DrawingStyle.presetColors)
          GestureDetector(
            onTap: () => onStyleChanged(style.copyWith(colorValue: c)),
            child: Container(
              width: 26,
              height: 26,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: Color(c),
                shape: BoxShape.circle,
                border: Border.all(
                  color: style.colorValue == c
                      ? DzColors.text
                      : Colors.transparent,
                  width: 2,
                ),
              ),
            ),
          ),
      ],
    );

    final widths = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!landscape) Text('Width', style: DzText.label()),
        if (!landscape) const SizedBox(width: 6),
        for (final w in [1.0, 2.0, 3.0])
          _MiniChip(
            label: '${w.toInt()}',
            selected: style.width == w,
            onTap: () => onStyleChanged(style.copyWith(width: w)),
          ),
      ],
    );

    final fills = shape.type == DrawingType.rectangle
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!landscape) Text('Fill', style: DzText.label()),
              if (!landscape) const SizedBox(width: 6),
              for (final a in [0x15, 0x33, 0x66])
                _MiniChip(
                  label: a == 0x15 ? 'L' : (a == 0x33 ? 'M' : 'H'),
                  selected: style.fillAlpha.round() == a,
                  onTap: () =>
                      onStyleChanged(style.copyWith(fillAlpha: a.toDouble())),
                ),
            ],
          )
        : null;

    final extend = shape.type == DrawingType.trendline
        ? _MiniChip(
            label: '→',
            selected: style.extendRight,
            onTap: () => onStyleChanged(
              style.copyWith(extendRight: !style.extendRight),
            ),
          )
        : null;

    final delete = IconButton(
      icon: const Icon(Icons.delete_outline, size: 24),
      color: DzColors.danger,
      onPressed: onDelete,
      tooltip: 'Delete',
    );

    return Material(
      color: DzColors.elevated,
      borderRadius: BorderRadius.circular(landscape ? 22 : 24),
      elevation: 4,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: landscape ? 12 : 14,
          vertical: landscape ? 6 : 12,
        ),
        child: landscape
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  colors,
                  const SizedBox(width: 12),
                  widths,
                  if (fills != null) ...[const SizedBox(width: 8), fills],
                  if (extend != null) ...[const SizedBox(width: 8), extend],
                  const SizedBox(width: 4),
                  delete,
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      colors,
                      const SizedBox(height: 10),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          widths,
                          if (fills != null) ...[
                            const SizedBox(width: 16),
                            fills,
                          ],
                          if (extend != null) ...[
                            const SizedBox(width: 12),
                            extend,
                          ],
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(width: 10),
                  delete,
                ],
              ),
      ),
    );
  }
}

class _MiniChip extends StatelessWidget {
  const _MiniChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? DzColors.accent : DzColors.bg2,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? DzColors.onAccent : DzColors.text2,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
