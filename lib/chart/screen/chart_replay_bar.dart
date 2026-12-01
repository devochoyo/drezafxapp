import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../screens/common/dz_theme.dart';
import '../../screens/common/format_utils.dart';
import '../../services/chart_replay_service.dart';
import '../contracts/chart_contracts.dart';
import '../engine/chart_controller_impl.dart';
import '../engine/time_scale.dart';

// ---------------------------------------------------------------------------
// Overlay: dashed vertical cut line + time tag
// ---------------------------------------------------------------------------

/// Paints the replay cut line. While the user is choosing the start it sits
/// at the plot centre (pan the chart to move it); while replaying it follows
/// the replay cursor.
class ReplayCutOverlay extends ChartOverlay {
  ReplayCutOverlay({required this.service, required this.controller}) {
    service.addListener(notifyListeners);
  }

  final ChartReplayService service;
  final ChartControllerImpl controller;

  @override
  int get zOrder => 60;

  /// Candle-open time currently under the selection line (selecting phase).
  int? selectionTime(ChartCoordinateMapper map) {
    final plot = map.plotRect;
    if (plot.width <= 0) return null;
    return map.candleAtX(plot.center.dx)?.time;
  }

  @override
  void paint(Canvas canvas, ChartCoordinateMapper map) {
    final plot = map.plotRect;
    if (plot.width <= 0) return;

    double? x;
    int? time;
    if (service.isSelecting || service.isLoading) {
      x = plot.center.dx;
      time = selectionTime(map);
    } else if (service.isActive) {
      final t = service.cursorTime;
      if (t == null) return;
      x = map.timeToX(t);
      time = t;
    }
    if (x == null || x < plot.left || x > plot.right) return;

    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(x, plot.top)
      ..lineTo(x, plot.bottom);
    _dash(canvas, path, paint, 4, 4);

    if (time != null) {
      final tp = TextPainter(
        text: TextSpan(
          text: TimeScale.formatLabel(time, controller.timeframe),
          style: DzText.label(color: DzColors.text),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final w = tp.width + 16;
      final h = tp.height + 8;
      var left = x - w / 2;
      left = left.clamp(plot.left, plot.right - w).toDouble();
      final r = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, plot.bottom - h - 2, w, h),
        const Radius.circular(8),
      );
      canvas.drawRRect(r, Paint()..color = DzColors.elevated);
      tp.paint(canvas, Offset(left + 8, plot.bottom - h - 2 + 4));
    }
  }

  static void _dash(Canvas c, Path p, Paint paint, double on, double off) {
    for (final m in p.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        final end = (d + on).clamp(0.0, m.length).toDouble();
        c.drawPath(m.extractPath(d, end), paint);
        d += on + off;
      }
    }
  }

  @override
  bool hitTest(Offset position, ChartCoordinateMapper map) => false;

  @override
  void dispose() {
    service.removeListener(notifyListeners);
    super.dispose();
  }
}

// ---------------------------------------------------------------------------
// Controls bar (sits directly above the timeframe bar)
// ---------------------------------------------------------------------------

class ChartReplayBar extends StatelessWidget {
  const ChartReplayBar({
    super.key,
    required this.service,
    required this.controller,
    required this.overlay,
    required this.landscape,
  });

  final ChartReplayService service;
  final ChartControllerImpl controller;
  final ReplayCutOverlay overlay;
  final bool landscape;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([service, controller.viewportChanges]),
      builder: (context, _) {
        if (!service.inReplayMode) return const SizedBox.shrink();
        return Container(
          height: 56,
          width: double.infinity,
          decoration: const BoxDecoration(
            color: DzColors.bg2,
            border: Border(top: BorderSide(color: DzColors.border)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: switch (service.phase) {
            ReplayPhase.selecting => _selecting(context),
            ReplayPhase.loading => _loading(),
            _ => _active(context),
          },
        );
      },
    );
  }

  // ---- selecting ----------------------------------------------------------

  Widget _selecting(BuildContext context) {
    final t = overlay.selectionTime(controller.mapper);
    final label = t == null
        ? 'Pan the chart to choose the start'
        : formatDateTimeShort(
            DateTime.fromMillisecondsSinceEpoch(t * 1000, isUtc: true)
                .toLocal(),
          );
    return Row(
      children: [
        _CircleBtn(
          icon: Icons.close,
          onTap: service.cancelSelecting,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                service.notice ?? 'Pan the chart to the start point',
                style: DzText.caption(
                  color: service.notice != null
                      ? DzColors.warning
                      : DzColors.text2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(label, style: DzText.body(w: FontWeight.w600)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: DzColors.accent,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: t == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    service.start(controller.symbol, t);
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                'Start here',
                style: DzText.body(color: DzColors.onAccent, w: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _loading() {
    return Row(
      children: [
        _CircleBtn(icon: Icons.close, onTap: service.stop),
        const SizedBox(width: 14),
        const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 12),
        Text('Preparing replay data…', style: DzText.body(color: DzColors.text2)),
      ],
    );
  }

  // ---- active -------------------------------------------------------------

  Widget _active(BuildContext context) {
    final from = formatDateTimeShort(
      DateTime.fromMillisecondsSinceEpoch(service.startTime * 1000, isUtc: true)
          .toLocal(),
    );
    final controls = <Widget>[
      _CircleBtn(
        icon: Icons.close,
        onTap: () {
          HapticFeedback.selectionClick();
          service.stop();
        },
      ),
      const SizedBox(width: 10),
      _CircleBtn(
        icon: service.playing ? Icons.pause : Icons.play_arrow,
        filled: true,
        size: 46,
        onTap: () {
          HapticFeedback.selectionClick();
          service.togglePlay();
        },
      ),
      const SizedBox(width: 10),
      _CircleBtn(
        icon: Icons.skip_next,
        onTap: () {
          HapticFeedback.selectionClick();
          service.stepForward(controller.timeframe);
        },
      ),
      const SizedBox(width: 12),
      if (landscape) ...[
        Text('Speed', style: DzText.body(color: DzColors.text2, w: FontWeight.w600)),
        const SizedBox(width: 8),
      ],
      for (final s in ChartReplayService.speeds)
        _SpeedChip(
          label: '${s == s.roundToDouble() ? s.toInt() : s}x',
          selected: service.speed == s,
          onTap: () => service.setSpeed(s),
        ),
    ];

    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: controls),
          ),
        ),
        if (landscape)
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Text(
              service.atEnd
                  ? 'Replay reached the latest candle'
                  : 'Replaying from $from',
              style: DzText.body(color: DzColors.text2),
            ),
          ),
      ],
    );
  }
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn({
    required this.icon,
    required this.onTap,
    this.filled = false,
    this.size = 40,
  });

  final IconData icon;
  final VoidCallback onTap;
  final bool filled;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? DzColors.accent : DzColors.elevated,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            size: 22,
            color: filled ? DzColors.onAccent : DzColors.text,
          ),
        ),
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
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
      padding: const EdgeInsets.only(right: 6),
      child: Material(
        color: selected
            ? DzColors.tint(DzColors.bg2, DzColors.accent, 0.25)
            : DzColors.elevated,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Text(
              label,
              style: DzText.body(
                color: selected ? DzColors.accent : DzColors.text2,
                w: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
