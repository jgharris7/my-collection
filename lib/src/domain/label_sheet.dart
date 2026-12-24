import 'package:flutter/foundation.dart';

import 'label_design.dart';

typedef PageSize = ({String name, double width, double height});

/// Portrait page sizes.
const List<PageSize> pageSizes = [
  (name: 'Letter (8.5 × 11 in)', width: 215.9, height: 279.4),
  (name: 'Legal (8.5 × 14 in)', width: 215.9, height: 355.6),
  (name: 'Tabloid (11 × 17 in)', width: 279.4, height: 431.8),
  (name: 'Photo (4 × 6 in)', width: 101.6, height: 152.4),
  (name: 'A3 (297 × 420 mm)', width: 297, height: 420),
  (name: 'A4 (210 × 297 mm)', width: 210, height: 297),
  (name: 'A5 (148 × 210 mm)', width: 148, height: 210),
];

/// The same margin on all four sides.
const marginChoices = {
  'Narrow (0.25 in)': 6.35,
  'Moderate (0.5 in)': 12.7,
  'Normal (1 in)': 25.4,
  'Metric (10 mm)': 10.0,
};

/// A page and where labels go on it: rows and columns from the top left margin,
/// as many as fit.
@immutable
class LabelSheet {
  const LabelSheet({
    this.pageWidth = 215.9,
    this.pageHeight = 279.4,
    this.top = 12.7,
    this.bottom = 12.7,
    this.left = 12.7,
    this.right = 12.7,
    this.gapX = 0,
    this.gapY = 0,
    this.labelWidth,
    this.labelHeight,
  });

  final double pageWidth;
  final double pageHeight;
  final double top;
  final double bottom;
  final double left;
  final double right;

  /// Space between columns and between rows.
  final double gapX;
  final double gapY;

  /// The size of the labels of a pre-cut sheet; null for plain paper, which is
  /// divided to suit the design.
  final double? labelWidth;
  final double? labelHeight;

  bool get isPreCut => labelWidth != null;
  bool get isLandscape => pageWidth > pageHeight;

  LabelSheet copyWith({
    double? pageWidth,
    double? pageHeight,
    double? top,
    double? bottom,
    double? left,
    double? right,
    double? gapX,
    double? gapY,
  }) => LabelSheet(
    pageWidth: pageWidth ?? this.pageWidth,
    pageHeight: pageHeight ?? this.pageHeight,
    top: top ?? this.top,
    bottom: bottom ?? this.bottom,
    left: left ?? this.left,
    right: right ?? this.right,
    gapX: gapX ?? this.gapX,
    gapY: gapY ?? this.gapY,
    labelWidth: labelWidth,
    labelHeight: labelHeight,
  );

  Map<String, double?> toJson() => {
    'pageWidth': pageWidth,
    'pageHeight': pageHeight,
    'top': top,
    'bottom': bottom,
    'left': left,
    'right': right,
    'gapX': gapX,
    'gapY': gapY,
    'labelWidth': labelWidth,
    'labelHeight': labelHeight,
  };

  factory LabelSheet.fromJson(Map<String, dynamic> json) {
    double number(String key) => (json[key] as num).toDouble();
    return LabelSheet(
      pageWidth: number('pageWidth'),
      pageHeight: number('pageHeight'),
      top: number('top'),
      bottom: number('bottom'),
      left: number('left'),
      right: number('right'),
      gapX: number('gapX'),
      gapY: number('gapY'),
      labelWidth: (json['labelWidth'] as num?)?.toDouble(),
      labelHeight: (json['labelHeight'] as num?)?.toDouble(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is LabelSheet && mapEquals(other.toJson(), toJson());

  @override
  int get hashCode => Object.hashAll(toJson().values);
}

/// Pre-cut sheets, with the sizes and spacing their makers publish.
final Map<String, LabelSheet> preCutSheets = {
  'Avery 5160 / 8160 – 2⅝ × 1 in, 30 per sheet': _letter(2.625, 1, 3, 0.125),
  'Avery 5163 / 8163 – 4 × 2 in, 10 per sheet': _letter(4, 2, 2, 0.1875),
  'Avery 5164 / 8164 – 4 × 3⅓ in, 6 per sheet': _letter(4, 10 / 3, 2, 0.1875),
  'Avery 5167 / 8167 – 1¾ × ½ in, 80 per sheet': _letter(1.75, 0.5, 4, 0.3125),
  'Avery 5371 / 8371 cards – 3½ × 2 in, 10 per sheet': _letter(3.5, 2, 2, 0),
  'Avery L7160 – 63.5 × 38.1 mm, 21 per sheet': _a4(63.5, 38.1, 3, 7, 2.54),
  'Avery L7163 – 99.1 × 38.1 mm, 14 per sheet': _a4(99.1, 38.1, 2, 7, 2.5),
  'Avery L7651 – 38.1 × 21.2 mm, 65 per sheet': _a4(38.1, 21.2, 5, 13, 2.5),
};

/// A Letter sheet with half-inch top and bottom margins, centred sideways.
LabelSheet _letter(double width, double height, int columns, double gap) =>
    _centred(
      215.9,
      279.4,
      width * mmPerInch,
      height * mmPerInch,
      columns,
      10 ~/ height,
      gap * mmPerInch,
    );

LabelSheet _a4(
  double width,
  double height,
  int columns,
  int rows,
  double gap,
) => _centred(210, 297, width, height, columns, rows, gap);

LabelSheet _centred(
  double pageWidth,
  double pageHeight,
  double width,
  double height,
  int columns,
  int rows,
  double gap,
) {
  final side = (pageWidth - columns * width - (columns - 1) * gap) / 2;
  final end = (pageHeight - rows * height) / 2;
  return LabelSheet(
    pageWidth: pageWidth,
    pageHeight: pageHeight,
    top: end,
    bottom: end,
    left: side,
    right: side,
    gapX: gap,
    labelWidth: width,
    labelHeight: height,
  );
}

/// Where the labels of [design] go on [sheet].
class LabelGrid {
  LabelGrid(this.sheet, this.design)
    : cellWidth = sheet.labelWidth ?? design.width,
      cellHeight = sheet.labelHeight ?? design.height;

  final LabelSheet sheet;
  final LabelDesign design;
  final double cellWidth;
  final double cellHeight;

  /// Forgives rounding, so a label that fits exactly is not left out.
  static const _tolerance = 0.1;

  static int _count(double space, double size, double gap) {
    final count = ((space + gap + _tolerance) / (size + gap)).floor();
    return count < 0 ? 0 : count;
  }

  late final int columns = _count(
    sheet.pageWidth - sheet.left - sheet.right,
    cellWidth,
    sheet.gapX,
  );
  late final int rows = _count(
    sheet.pageHeight - sheet.top - sheet.bottom,
    cellHeight,
    sheet.gapY,
  );
  int get perPage => columns * rows;

  /// Whether the design is larger than the labels of a pre-cut sheet.
  bool get designTooLarge =>
      design.width > cellWidth + _tolerance ||
      design.height > cellHeight + _tolerance;

  bool get isUsable => perPage > 0 && !designTooLarge;

  int pagesFor(int labels, {int startAt = 1}) =>
      labels == 0 ? 0 : (labels + startAt - 1 + perPage - 1) ~/ perPage;

  /// The top left corner of the label at [position] on a page, counting from 0
  /// across each row.
  ({double x, double y}) cell(int position) => (
    x: sheet.left + position % columns * (cellWidth + sheet.gapX),
    y: sheet.top + position ~/ columns * (cellHeight + sheet.gapY),
  );

  /// The same for the design, which if smaller is centred on a pre-cut label.
  ({double x, double y}) origin(int position) {
    final corner = cell(position);
    return (
      x: corner.x + (cellWidth - design.width) / 2,
      y: corner.y + (cellHeight - design.height) / 2,
    );
  }
}
