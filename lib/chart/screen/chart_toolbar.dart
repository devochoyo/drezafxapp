import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../screens/common/dz_theme.dart';
import '../contracts/chart_contracts.dart';
import '../drawing/drawing_models.dart';

/// Row of timeframes: 1m 5m 15m 1H 2H 4H 1D 1M.
class ChartTimeframeBar extends StatelessWidget {
  const ChartTimeframeBar({
    super.key,
    required this.current,
    required this.onSelected,
    this.height = 56,
  });

  final ChartTimeframe current;
  final ValueChanged<ChartTimeframe> onSelected;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Row(
        children: [
          for (final tf in ChartTimeframe.barItems)
            Expanded(
              child: _TfItem(
                label: tf.label,
                selected: tf == current,
                onTap: () {
                  HapticFeedback.selectionClick();
                  onSelected(tf);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _TfItem extends StatelessWidget {
  const _TfItem({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
      child: Material(
        color: selected
            ? DzColors.tint(DzColors.bg2, DzColors.accent, 0.22)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Center(
            child: Text(
              label,
              style: DzText.body(
                color: selected ? DzColors.accent : DzColors.text2,
                w: FontWeight.w700,
              ).copyWith(fontSize: 15),
            ),
          ),
        ),
      ),
    );
  }
}

/// Portrait bottom area: timeframe row, then pair chip + feature icons.
class ChartToolbar extends StatelessWidget {
  const ChartToolbar({
    super.key,
    required this.symbol,
    required this.timeframe,
    required this.items,
    required this.onPairTap,
    required this.onTimeframe,
  });

  final String symbol;
  final ChartTimeframe timeframe;
  final List<ChartToolbarItem> items;
  final VoidCallback onPairTap;
  final ValueChanged<ChartTimeframe> onTimeframe;

  @override
  Widget build(BuildContext context) {
    final bottomItems = items
        .where((i) => i.placement == ChartToolbarPlacement.bottomBar)
        .toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    return Container(
      decoration: const BoxDecoration(
        color: DzColors.bg2,
        border: Border(top: BorderSide(color: DzColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ChartTimeframeBar(current: timeframe, onSelected: onTimeframe),
          SizedBox(
            height: 60,
            child: Row(
              children: [
                const SizedBox(width: 12),
                PairChip(label: symbol, onTap: onPairTap),
                const Spacer(),
                for (final item in bottomItems) _FeatureIcon(item: item),
                const SizedBox(width: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Landscape bottom bar: pair chip + timeframe row.
class ChartLandscapeBottomBar extends StatelessWidget {
  const ChartLandscapeBottomBar({
    super.key,
    required this.symbol,
    required this.timeframe,
    required this.onPairTap,
    required this.onTimeframe,
  });

  final String symbol;
  final ChartTimeframe timeframe;
  final VoidCallback onPairTap;
  final ValueChanged<ChartTimeframe> onTimeframe;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: const BoxDecoration(
        color: DzColors.bg2,
        border: Border(top: BorderSide(color: DzColors.border)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          PairChip(label: symbol, onTap: onPairTap),
          const SizedBox(width: 12),
          Expanded(
            child: ChartTimeframeBar(
              current: timeframe,
              onSelected: onTimeframe,
              height: 64,
            ),
          ),
        ],
      ),
    );
  }
}

/// Landscape left sidebar (TradingView style): free move, pointer,
/// trendline, horizontal line, rectangle | alarm.
class ChartToolsSidebar extends StatelessWidget {
  const ChartToolsSidebar({
    super.key,
    required this.freeMove,
    required this.onFreeMove,
    required this.armed,
    required this.onTool,
    required this.alarmActive,
    required this.onAlarm,
  });

  final ValueListenable<bool> freeMove;
  final VoidCallback onFreeMove;
  final ValueListenable<DrawingType?> armed;
  final ValueChanged<DrawingType?> onTool;
  final ValueListenable<bool> alarmActive;
  final VoidCallback onAlarm;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 56,
      decoration: const BoxDecoration(
        color: DzColors.bg2,
        border: Border(right: BorderSide(color: DzColors.border)),
      ),
      child: SafeArea(
        right: false,
        child: SingleChildScrollView(
          child: Column(
            children: [
              const SizedBox(height: 4),
              ValueListenableBuilder<bool>(
                valueListenable: freeMove,
                builder: (_, on, __) => _SideBtn(
                  icon: Icons.open_with,
                  tooltip: 'Free move',
                  active: on,
                  onTap: onFreeMove,
                ),
              ),
              const _SideDivider(),
              ValueListenableBuilder<DrawingType?>(
                valueListenable: armed,
                builder: (_, tool, __) => Column(
                  children: [
                    _SideBtn(
                      icon: Icons.near_me_outlined,
                      tooltip: 'Pointer',
                      active: tool == null,
                      onTap: () => onTool(null),
                    ),
                    _SideBtn(
                      icon: Icons.show_chart,
                      tooltip: 'Trendline',
                      active: tool == DrawingType.trendline,
                      onTap: () => onTool(
                        tool == DrawingType.trendline
                            ? null
                            : DrawingType.trendline,
                      ),
                    ),
                    _SideBtn(
                      icon: Icons.trending_up,
                      tooltip: 'Long position',
                      active: tool == DrawingType.longPosition,
                      activeColor: const Color(0xFF089981),
                      onTap: () => onTool(
                        tool == DrawingType.longPosition
                            ? null
                            : DrawingType.longPosition,
                      ),
                    ),
                    _SideBtn(
                      icon: Icons.trending_down,
                      tooltip: 'Short position',
                      active: tool == DrawingType.shortPosition,
                      activeColor: const Color(0xFFF23645),
                      onTap: () => onTool(
                        tool == DrawingType.shortPosition
                            ? null
                            : DrawingType.shortPosition,
                      ),
                    ),
                    _SideBtn(
                      icon: Icons.horizontal_rule,
                      tooltip: 'Horizontal line',
                      active: tool == DrawingType.horizontalLine,
                      onTap: () => onTool(
                        tool == DrawingType.horizontalLine
                            ? null
                            : DrawingType.horizontalLine,
                      ),
                    ),
                    _SideBtn(
                      icon: Icons.crop_square,
                      tooltip: 'Rectangle',
                      active: tool == DrawingType.rectangle,
                      onTap: () => onTool(
                        tool == DrawingType.rectangle
                            ? null
                            : DrawingType.rectangle,
                      ),
                    ),
                  ],
                ),
              ),
              const _SideDivider(),
              ValueListenableBuilder<bool>(
                valueListenable: alarmActive,
                builder: (_, on, __) => _SideBtn(
                  icon: Icons.alarm_outlined,
                  tooltip: 'Set alarm',
                  active: on,
                  onTap: onAlarm,
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

class _SideDivider extends StatelessWidget {
  const _SideDivider();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 4, horizontal: 10),
        child: Divider(height: 1, color: DzColors.border),
      );
}

class _SideBtn extends StatelessWidget {
  const _SideBtn({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
    this.activeColor = DzColors.accent,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: active
              ? DzColors.tint(DzColors.bg2, activeColor, 0.22)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: SizedBox(
              width: 42,
              height: 38,
              child: Icon(
                icon,
                size: 23,
                color: active ? activeColor : DzColors.text2,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PairChip extends StatelessWidget {
  const PairChip({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DzColors.elevated,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Center(
              child: Text(
                label,
                style: DzText.body(w: FontWeight.w700).copyWith(fontSize: 16),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FeatureIcon extends StatelessWidget {
  const _FeatureIcon({required this.item});
  final ChartToolbarItem item;

  @override
  Widget build(BuildContext context) {
    Widget btn = IconButton(
      icon: Icon(item.icon, size: 26),
      tooltip: item.tooltip,
      color: DzColors.text2,
      onPressed: () {
        HapticFeedback.selectionClick();
        item.onTap();
      },
    );

    if (item.active != null) {
      btn = ValueListenableBuilder<bool>(
        valueListenable: item.active!,
        builder: (_, active, child) => IconTheme(
          data: IconThemeData(
            color: active ? DzColors.accent : DzColors.text2,
          ),
          child: child!,
        ),
        child: btn,
      );
    }
    if (item.enabled != null) {
      btn = ValueListenableBuilder<bool>(
        valueListenable: item.enabled!,
        builder: (_, enabled, child) => Opacity(
          opacity: enabled ? 1 : 0.35,
          child: IgnorePointer(ignoring: !enabled, child: child),
        ),
        child: btn,
      );
    }
    return btn;
  }
}
