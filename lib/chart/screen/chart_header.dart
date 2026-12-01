import 'package:flutter/material.dart';

import '../../screens/common/dz_theme.dart';
import '../engine/chart_controller_impl.dart';

/// Top-left: green dot + SYMBOL, TF + price / change (or OHLC when crosshair).
/// Top-right: Replay button + orientation toggle.
class ChartHeader extends StatelessWidget {
  const ChartHeader({
    super.key,
    required this.controller,
    required this.landscape,
    required this.replayOn,
    required this.onReplay,
    required this.onToggleOrientation,
    this.onPairTap,
  });

  final ChartControllerImpl controller;
  final bool landscape;
  final bool replayOn;
  final VoidCallback onReplay;
  final VoidCallback onToggleOrientation;
  final VoidCallback? onPairTap;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller;
        final cross = c.crosshairCandle;
        final change = c.dailyChange;
        final pct = c.dailyChangePercent;
        final price = c.lastPrice;
        final prec = c.mapper.pricePrecision;

        final changeColor = (change == null || change >= 0)
            ? DzColors.accent
            : DzColors.danger;

        return Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: pair + price
              Expanded(
                child: InkWell(
                  onTap: onPairTap,
                  borderRadius: BorderRadius.circular(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: DzColors.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '${c.symbol}, ${c.timeframe.label}',
                              style: DzText.pair(),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      if (cross != null)
                        Text(
                          'O ${cross.open.toStringAsFixed(prec)}  '
                          'H ${cross.high.toStringAsFixed(prec)}  '
                          'L ${cross.low.toStringAsFixed(prec)}  '
                          'C ${cross.close.toStringAsFixed(prec)}',
                          style: DzText.caption(color: DzColors.text)
                              .copyWith(fontSize: 12),
                        )
                      else if (price != null)
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: price.toStringAsFixed(prec),
                                style: DzText.body(
                                  color: changeColor,
                                  w: FontWeight.w600,
                                ).copyWith(
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                              ),
                              if (change != null && pct != null) ...[
                                const TextSpan(text: '  '),
                                TextSpan(
                                  text:
                                      '${change >= 0 ? '' : ''}${change.toStringAsFixed(prec)} '
                                      '(${pct >= 0 ? '' : ''}${pct.toStringAsFixed(2)}%)',
                                  style: DzText.caption(color: changeColor)
                                      .copyWith(fontSize: 12),
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // Right: Replay + orientation toggle
              _ReplayButton(on: replayOn, onTap: onReplay),
              const SizedBox(width: 8),
              Material(
                color: DzColors.elevated,
                shape: const CircleBorder(
                  side: BorderSide(color: DzColors.border),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: onToggleOrientation,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      landscape
                          ? Icons.stay_current_portrait_outlined
                          : Icons.crop_landscape_outlined,
                      size: 24,
                      color: DzColors.text2,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReplayButton extends StatelessWidget {
  const _ReplayButton({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = on ? DzColors.onAccent : DzColors.text;
    return Material(
      color: on ? DzColors.accent : DzColors.elevated,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.fast_rewind, size: 22, color: fg),
                const SizedBox(width: 6),
                Text(
                  'Replay',
                  style: DzText.body(color: fg, w: FontWeight.w700)
                      .copyWith(fontSize: 16),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
