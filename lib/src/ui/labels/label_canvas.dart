import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;

import '../../domain/label_design.dart';
import '../../labels/label_fonts.dart';
import '../../labels/label_pdf.dart' show alignmentFactor;

/// A label at the largest scale that fits, on which fields can be dropped,
/// dragged and resized. All positions it reports are in millimetres.
class LabelCanvas extends StatefulWidget {
  const LabelCanvas({
    super.key,
    required this.design,
    required this.fonts,
    required this.textOf,
    required this.nameOf,
    required this.selected,
    required this.onSelect,
    required this.onChanged,
    required this.onDropped,
  });

  final LabelDesign design;
  final LabelFonts fonts;

  /// The text of an element for the sample specimen.
  final String Function(LabelElement) textOf;

  /// What an element is called; shown in place of missing text.
  final String Function(LabelElement) nameOf;
  final int? selected;
  final ValueChanged<int?> onSelect;
  final void Function(int index, LabelElement element) onChanged;

  /// Called when the content with a key is dropped at a point.
  final void Function(String content, double x, double y) onDropped;

  @override
  State<LabelCanvas> createState() => _LabelCanvasState();
}

class _LabelCanvasState extends State<LabelCanvas> {
  static const _padding = 24.0;
  static const _handle = 12.0;

  /// Dragged boxes snap to this many millimetres.
  static const _grid = 0.5;

  final _labelKey = GlobalKey();
  var _scale = 1.0;

  /// The element as it was when a drag started, and how far it has gone.
  LabelElement? _start;
  var _moved = Offset.zero;

  double _snap(double value) => (value / _grid).round() * _grid;

  void _startDrag(int index) {
    widget.onSelect(index);
    _start = widget.design.elements[index];
    _moved = Offset.zero;
  }

  void _drag(int index, Offset delta, {required bool resize}) {
    final start = _start;
    if (start == null) return;
    _moved += delta / _scale;
    final design = widget.design;
    final changed = resize
        ? start.copyWith(
            width: _snap(start.width + _moved.dx).clamp(
              LabelElement.minSide,
              math.max(LabelElement.minSide, design.width - start.x),
            ),
            height: _snap(start.height + _moved.dy).clamp(
              LabelElement.minSide,
              math.max(LabelElement.minSide, design.height - start.y),
            ),
          )
        : start.copyWith(
            x: _snap(start.x + _moved.dx),
            y: _snap(start.y + _moved.dy),
          );
    widget.onChanged(index, changed.within(design.width, design.height));
  }

  void _drop(DragTargetDetails<String> details) {
    final box = _labelKey.currentContext!.findRenderObject()! as RenderBox;
    final point = box.globalToLocal(details.offset) / _scale;
    widget.onDropped(details.data, _snap(point.dx), _snap(point.dy));
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final design = widget.design;
      _scale = math.max(
        0.5,
        math.min(
          (constraints.maxWidth - 2 * _padding) / design.width,
          (constraints.maxHeight - 2 * _padding) / design.height,
        ),
      );
      final colors = Theme.of(context).colorScheme;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onSelect(null),
        child: DragTarget<String>(
          onAcceptWithDetails: _drop,
          builder: (context, candidates, _) => Center(
            child: Container(
              key: _labelKey,
              width: design.width * _scale,
              height: design.height * _scale,
              decoration: BoxDecoration(
                color: design.glows ? Colors.black : Colors.white,
                boxShadow: kElevationToShadow[3],
              ),
              foregroundDecoration: candidates.isEmpty
                  ? null
                  : BoxDecoration(
                      border: Border.all(color: colors.primary, width: 2),
                    ),
              child: Stack(
                children: [
                  for (final (index, element) in design.elements.indexed)
                    if (index != widget.selected) _box(index, element, colors),
                  // On top, so that it can be dragged where boxes overlap.
                  if (widget.selected case final index?) ...[
                    _box(index, design.elements[index], colors),
                    _resizeHandle(index, design.elements[index], colors),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _box(int index, LabelElement element, ColorScheme colors) {
    final text = widget.textOf(element);
    final selected = index == widget.selected;
    return Positioned(
      // Keeps a drag going when selecting the box moves it to the top.
      key: ValueKey(index),
      left: element.x * _scale,
      top: element.y * _scale,
      width: element.width * _scale,
      height: element.height * _scale,
      child: MouseRegion(
        cursor: SystemMouseCursors.move,
        child: GestureDetector(
          key: ValueKey('label element $index'),
          behavior: HitTestBehavior.opaque,
          onTap: () => widget.onSelect(index),
          onPanStart: (_) => _startDrag(index),
          onPanUpdate: (details) => _drag(index, details.delta, resize: false),
          child: Semantics(
            label: widget.nameOf(element),
            selected: selected,
            child: CustomPaint(
              foregroundPainter: _BoxPainter(
                selected ? colors.primary : Colors.grey.shade400,
                selected ? 1.5 : 0.5,
              ),
              painter: LabelTextPainter(
                element: element,
                design: widget.design,
                fonts: widget.fonts,
                text: text.trim().isEmpty ? widget.nameOf(element) : text,
                color: text.trim().isEmpty
                    ? Colors.grey
                    : Color(0xFF000000 | widget.design.colorOf(element)),
                scale: _scale,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _resizeHandle(int index, LabelElement element, ColorScheme colors) =>
      Positioned(
        left: (element.x + element.width) * _scale - _handle,
        top: (element.y + element.height) * _scale - _handle,
        width: _handle,
        height: _handle,
        child: MouseRegion(
          cursor: SystemMouseCursors.resizeUpLeftDownRight,
          child: GestureDetector(
            key: const ValueKey('resize handle'),
            behavior: HitTestBehavior.opaque,
            onPanStart: (_) => _startDrag(index),
            onPanUpdate: (details) => _drag(index, details.delta, resize: true),
            child: ColoredBox(color: colors.primary.withValues(alpha: 0.7)),
          ),
        ),
      );
}

class _BoxPainter extends CustomPainter {
  _BoxPainter(this.color, this.width);

  final Color color;
  final double width;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(
    Offset.zero & size,
    Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke,
  );

  @override
  bool shouldRepaint(_BoxPainter old) =>
      old.color != color || old.width != width;
}

/// Draws the text of an element with the same line breaks, size and position
/// as in the PDF.
class LabelTextPainter extends CustomPainter {
  LabelTextPainter({
    required this.element,
    required this.design,
    required this.fonts,
    required this.text,
    required this.color,
    required this.scale,
  });

  final LabelElement element;
  final LabelDesign design;
  final LabelFonts fonts;
  final String text;
  final Color color;

  /// Pixels per millimetre.
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final face = fonts.faceOf(element, design);
    final fitted = fonts.fit(element, design, text);
    final fontSize = fitted.fontSize / PdfPageFormat.mm * scale;
    for (final (number, line) in fitted.lines.indexed) {
      final painter = TextPainter(
        textDirection: TextDirection.ltr,
        text: TextSpan(
          text: line,
          style: TextStyle(
            fontFamily: LabelFonts.familyOf(element.font ?? design.font),
            fontSize: fontSize,
            fontWeight: element.bold ? FontWeight.bold : FontWeight.normal,
            fontStyle: element.italic ? FontStyle.italic : FontStyle.normal,
            color: color,
          ),
        ),
      )..layout();
      final baseline = (face.ascent + number * face.lineHeight) * fontSize;
      painter
        ..paint(
          canvas,
          Offset(
            (size.width - painter.width) * alignmentFactor(element.align),
            baseline -
                painter.computeDistanceToActualBaseline(
                  TextBaseline.alphabetic,
                ),
          ),
        )
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(LabelTextPainter old) =>
      old.element != element ||
      old.design.font != design.font ||
      old.text != text ||
      old.color != color ||
      old.scale != scale;
}
