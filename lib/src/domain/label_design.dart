import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'label_content.dart';
import 'specimen_field.dart';

/// Millimetres in an inch. All label and sheet measurements are millimetres.
const mmPerInch = 25.4;

enum LabelAlign { left, center, right }

enum LabelFont {
  roboto('Roboto'),
  condensed('Roboto Condensed'),
  serif('Traditional serif');

  const LabelFont(this.label);

  final String label;
}

/// A field that follows another on the same line, after a separator.
typedef JoinedField = ({String separator, String content});

/// A box of text on a label.
@immutable
class LabelElement {
  const LabelElement({
    required this.content,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.text = '',
    this.joined = const [],
    this.font,
    this.color,
    this.fontSize = 9,
    this.bold = false,
    this.italic = false,
    this.align = LabelAlign.left,
  });

  /// Smallest side of a box.
  static const minSide = 2.0;

  static const smallestType = 3.0;
  static const largestType = 144.0;

  /// A key of [LabelContent].
  final String content;

  /// The text itself for [LabelContent.text]; otherwise text to put before the
  /// value, when there is one.
  final String text;

  /// More fields on the same line. A missing one is left out with its separator.
  final List<JoinedField> joined;
  final double x;
  final double y;
  final double width;
  final double height;

  /// Null for the font of the whole label.
  final LabelFont? font;

  /// As 0xRRGGBB. Null for the color of the whole label.
  final int? color;

  /// In points. Text that does not fit the box is printed smaller.
  final double fontSize;
  final bool bold;
  final bool italic;
  final LabelAlign align;

  LabelElement copyWith({
    String? text,
    List<JoinedField>? joined,
    double? x,
    double? y,
    double? width,
    double? height,
    LabelFont? Function()? font,
    int? Function()? color,
    double? fontSize,
    bool? bold,
    bool? italic,
    LabelAlign? align,
  }) => LabelElement(
    content: content,
    text: text ?? this.text,
    joined: joined ?? this.joined,
    x: x ?? this.x,
    y: y ?? this.y,
    width: width ?? this.width,
    height: height ?? this.height,
    font: font == null ? this.font : font(),
    color: color == null ? this.color : color(),
    fontSize: fontSize ?? this.fontSize,
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    align: align ?? this.align,
  );

  /// This box, moved and if need be shrunk to lie within a label.
  LabelElement within(double labelWidth, double labelHeight) {
    final w = width.clamp(minSide, labelWidth);
    final h = height.clamp(minSide, labelHeight);
    return copyWith(
      width: w,
      height: h,
      x: x.clamp(0.0, labelWidth - w),
      y: y.clamp(0.0, labelHeight - h),
    );
  }

  Map<String, Object?> toJson() => {
    'content': content,
    'text': text,
    'joined': [
      for (final field in joined)
        {'separator': field.separator, 'content': field.content},
    ],
    'x': x,
    'y': y,
    'width': width,
    'height': height,
    'font': font?.name,
    'color': color,
    'fontSize': fontSize,
    'bold': bold,
    'italic': italic,
    'align': align.name,
  };

  factory LabelElement.fromJson(Map<String, dynamic> json) => LabelElement(
    content: json['content'] as String,
    text: json['text'] as String,
    joined: [
      for (final field in json['joined'] as List? ?? const [])
        (
          separator: (field as Map)['separator'] as String,
          content: field['content'] as String,
        ),
    ],
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    width: (json['width'] as num).toDouble(),
    height: (json['height'] as num).toDouble(),
    font: switch (json['font']) {
      final String name => LabelFont.values.byName(name),
      _ => null,
    },
    color: json['color'] as int?,
    fontSize: (json['fontSize'] as num).toDouble(),
    bold: json['bold'] as bool,
    italic: json['italic'] as bool,
    align: LabelAlign.values.byName(json['align'] as String),
  );

  @override
  bool operator ==(Object other) =>
      other is LabelElement && jsonEncode(other) == jsonEncode(this);

  @override
  int get hashCode => Object.hash(content, text, x, y, width, height);
}

/// The size of a label and what is printed where on it.
@immutable
class LabelDesign {
  const LabelDesign({
    required this.name,
    required this.width,
    required this.height,
    this.font = LabelFont.roboto,
    this.color = 0,
    this.glows = false,
    this.elements = const [],
  });

  /// What a new collection starts with: 3 by 2 inches.
  static final standard = LabelDesign(
    name: 'Standard',
    width: 3 * mmPerInch,
    height: 2 * mmPerInch,
    elements: [
      LabelElement(
        content: SpecimenField.name.column,
        x: 3,
        y: 3,
        width: 70,
        height: 8,
        fontSize: 16,
        bold: true,
        align: LabelAlign.center,
      ),
      LabelElement(
        content: SpecimenField.variety.column,
        x: 3,
        y: 11.5,
        width: 70,
        height: 5,
        fontSize: 10,
        italic: true,
        align: LabelAlign.center,
      ),
      LabelElement(
        content: SpecimenField.associations.column,
        text: 'with ',
        x: 3,
        y: 17,
        width: 70,
        height: 5,
        align: LabelAlign.center,
      ),
      const LabelElement(
        content: LabelContent.locality,
        x: 3,
        y: 23.5,
        width: 70,
        height: 14,
        fontSize: 10,
        align: LabelAlign.center,
      ),
      LabelElement(
        content: SpecimenField.specId.column,
        x: 3,
        y: 43,
        width: 34,
        height: 5,
        bold: true,
      ),
      LabelElement(
        content: SpecimenField.acquired.column,
        x: 39,
        y: 43,
        width: 34,
        height: 5,
        align: LabelAlign.right,
      ),
    ],
  );

  final String name;
  final double width;
  final double height;

  /// For every element that has none of its own.
  final LabelFont font;

  /// As 0xRRGGBB, for every element that has none of its own.
  final int color;

  /// For fluorescent paper: the whole label is printed black except the text,
  /// which is left unprinted so that the paper glows through. Colors are not
  /// used then.
  final bool glows;
  final List<LabelElement> elements;

  LabelDesign copyWith({
    String? name,
    LabelFont? font,
    int? color,
    bool? glows,
    List<LabelElement>? elements,
  }) => LabelDesign(
    name: name ?? this.name,
    font: font ?? this.font,
    color: color ?? this.color,
    glows: glows ?? this.glows,
    width: width,
    height: height,
    elements: elements ?? this.elements,
  );

  /// This design on a label of another size, with everything in proportion.
  LabelDesign resized(double newWidth, double newHeight) => LabelDesign(
    name: name,
    font: font,
    color: color,
    glows: glows,
    width: newWidth,
    height: newHeight,
    elements: [
      for (final element in elements)
        element
            .copyWith(
              x: element.x * newWidth / width,
              y: element.y * newHeight / height,
              width: element.width * newWidth / width,
              height: element.height * newHeight / height,
            )
            .within(newWidth, newHeight),
    ],
  );

  /// The color [element] is printed in; white is where nothing is printed.
  int colorOf(LabelElement element) =>
      glows ? 0xFFFFFF : element.color ?? color;

  Map<String, Object> toJson() => {
    'width': width,
    'height': height,
    'font': font.name,
    'color': color,
    'glows': glows,
    'elements': [for (final element in elements) element.toJson()],
  };

  factory LabelDesign.fromJson(String name, Map<String, dynamic> json) =>
      LabelDesign(
        name: name,
        width: (json['width'] as num).toDouble(),
        height: (json['height'] as num).toDouble(),
        font: LabelFont.values.byName(json['font'] as String),
        // Designs saved by the first version have neither.
        color: json['color'] as int? ?? 0,
        glows: json['glows'] as bool? ?? false,
        elements: [
          for (final element in json['elements'] as List)
            LabelElement.fromJson(element as Map<String, dynamic>),
        ],
      );

  @override
  bool operator ==(Object other) =>
      other is LabelDesign &&
      other.name == name &&
      other.width == width &&
      other.height == height &&
      other.font == font &&
      other.color == color &&
      other.glows == glows &&
      listEquals(other.elements, elements);

  @override
  int get hashCode =>
      Object.hash(name, width, height, font, Object.hashAll(elements));
}
