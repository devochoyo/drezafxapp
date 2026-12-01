import 'package:flutter/material.dart';

import '../contracts/chart_contracts.dart';
import 'drawing_models.dart';
import 'drawing_overlay.dart';
import 'drawing_sheet.dart';
import 'drawing_store.dart';
import 'drawing_style_bar.dart';

/// Chart feature: Trendline, Rectangle, Horizontal Line.
class DrawingChartFeature extends ChartFeature {
  ChartController? _controller;
  DrawingOverlay? _overlay;
  final DrawingStore _store = DrawingStore();
  final ValueNotifier<bool> _armed = ValueNotifier(false);

  /// True while a tool is armed OR a shape is selected (pencil highlight).
  final ValueNotifier<bool> _engaged = ValueNotifier(false);

  /// Currently armed tool (landscape sidebar highlights it).
  final ValueNotifier<DrawingType?> armedType = ValueNotifier(null);
  String? _symbol;
  bool _stayInMode = false;
  bool _magnet = false;

  @override
  String get id => 'drawing';

  @override
  void attach(ChartController controller, BuildContext context) {
    _controller = controller;
    _symbol = controller.symbol;

    _overlay = DrawingOverlay(
      onShapesChanged: _onShapesCommitted,
    );
    controller.addOverlay(_overlay!);
    _overlay!.addListener(_onOverlayChanged);
    controller.addListener(_onControllerChanged);

    _loadForSymbol(controller.symbol);
  }

  void _onControllerChanged() {
    final c = _controller;
    if (c == null) return;
    if (c.symbol != _symbol) {
      // Flush old, load new.
      if (_symbol != null && _overlay != null) {
        _store.flush(_symbol!, _overlay!.shapes);
      }
      _symbol = c.symbol;
      _loadForSymbol(c.symbol);
    }
  }

  Future<void> _loadForSymbol(String symbol) async {
    final list = await _store.load(symbol);
    _overlay?.setShapes(list);
    notifyListeners();
  }

  void _onShapesCommitted() {
    final overlay = _overlay;
    final symbol = _symbol;
    if (overlay == null || symbol == null) return;

    _store.saveDebounced(symbol, overlay.shapes);
    _syncArmed();
    notifyListeners();
  }

  String? _lastSel;
  DrawingType? _lastArmed;

  /// Rebuild the screen only when selection / armed tool changes (not on
  /// every drag frame).
  void _onOverlayChanged() {
    final o = _overlay;
    if (o == null) return;
    if (o.selectedId == _lastSel && o.armedTool == _lastArmed) return;
    _lastSel = o.selectedId;
    _lastArmed = o.armedTool;
    _syncArmed();
    notifyListeners();
  }

  void _syncArmed() {
    final o = _overlay;
    _armed.value = o?.armedTool != null;
    armedType.value = o?.armedTool;
    _engaged.value = o != null && (o.armedTool != null || o.selectedId != null);
  }

  /// Arms [tool] directly (landscape sidebar). Null = back to pointer.
  void armTool(DrawingType? tool) {
    final o = _overlay;
    if (o == null) return;
    o.stayInMode = _stayInMode;
    o.magnet = _magnet;
    if (tool == null) o.select(null);
    o.arm(tool);
    _syncArmed();
    notifyListeners();
  }

  @override
  void detach() {
    final c = _controller;
    final o = _overlay;
    final sym = _symbol;
    if (c != null && o != null) {
      if (sym != null) {
        _store.flush(sym, o.shapes);
      }
      o.removeListener(_onOverlayChanged);
      c.removeOverlay(o);
      c.removeListener(_onControllerChanged);
    }
    _store.dispose();
    _overlay = null;
    _controller = null;
    _armed.value = false;
    armedType.value = null;
    _engaged.value = false;
  }

  Future<void> _openSheet(BuildContext context) async {
    final tool = await showDrawingSheet(
      context,
      stayInMode: _stayInMode,
      magnet: _magnet,
      onStayInMode: (v) {
        _stayInMode = v;
        _overlay?.stayInMode = v;
      },
      onMagnet: (v) {
        _magnet = v;
        _overlay?.magnet = v;
      },
      onClearAll: () {
        final o = _overlay;
        if (o == null) return;
        o.setShapes([]);
        o.select(null);
        _onShapesCommitted();
      },
    );
    if (tool != null) {
      _overlay?.stayInMode = _stayInMode;
      _overlay?.magnet = _magnet;
      _overlay?.arm(tool);
      _syncArmed();
      notifyListeners();
    } else {
      // Closed without choosing — disarm if was armed.
      // Keep current arm state.
    }
  }

  @override
  List<ChartToolbarItem> toolbarItems(BuildContext context) {
    return [
      ChartToolbarItem(
        id: 'drawing',
        icon: Icons.edit_outlined,
        tooltip: 'Drawing tools',
        onTap: () {
          if (_overlay?.armedTool != null) {
            // Toggle off.
            _overlay?.arm(null);
            _syncArmed();
            notifyListeners();
          } else {
            _openSheet(context);
          }
        },
        placement: ChartToolbarPlacement.bottomBar,
        order: 40,
        active: _engaged,
      ),
    ];
  }

  @override
  List<Widget> buildFloating(BuildContext context) {
    final o = _overlay;
    if (o == null) return const [];

    final widgets = <Widget>[];

    // Hint while a tool is armed and no point placed yet.
    if (o.armedTool != null && o.selectedId == null) {
      widgets.add(
        const Positioned(
          top: 8,
          left: 0,
          right: 0,
          child: Center(
            child: _HintPill(
              text: 'Tap or drag to place the first point',
            ),
          ),
        ),
      );
    }

    // Style bar for selected shape.
    final selId = o.selectedId;
    if (selId != null) {
      DrawingShape? shape;
      for (final s in o.shapes) {
        if (s.id == selId) {
          shape = s;
          break;
        }
      }
      if (shape != null) {
        final s = shape;
        widgets.add(
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: Center(
              child: DrawingStyleBar(
                shape: s,
                onStyleChanged: (style) {
                  o.updateSelectedStyle(style);
                  _onShapesCommitted();
                },
                onDelete: () {
                  o.deleteSelected();
                  _onShapesCommitted();
                },
              ),
            ),
          ),
        );
      }
    }

    return widgets;
  }
}

class _HintPill extends StatelessWidget {
  const _HintPill({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xCC1A1A1A),
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Text(
          text,
          style: const TextStyle(color: Color(0xFFCCCCCC), fontSize: 12),
        ),
      ),
    );
  }
}
