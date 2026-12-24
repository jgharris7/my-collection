import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';

import '../domain/label_design.dart';
import 'label_text_layout.dart';

/// One style of one of the bundled fonts.
class LabelFontFace {
  LabelFontFace._(
    this.data,
    this._metrics, {
    double? ascent,
    double? lineHeight,
  }) : ascent = ascent ?? _metrics.ascent,
       lineHeight = lineHeight ?? _metrics.ascent - _metrics.descent;

  final ByteData data;
  final PdfFont _metrics;
  final _widths = <String, double>{};

  /// As parts of the font size.
  final double ascent;
  final double lineHeight;

  /// [text] with only characters the font has: "₂" becomes "2", and anything
  /// else that is missing "?", rather than being left out unnoticed.
  String printable(String text) => String.fromCharCodes([
    for (final rune in text.runes)
      if (rune == 0x0A || _metrics.isRuneSupported(rune))
        rune
      else if (rune >= 0x2080 && rune <= 0x2089)
        rune - 0x2080 + 0x30
      else if (rune == 0x0D || rune == 0x09)
        0x20
      else
        0x3F,
  ]);

  double measure(String text) =>
      _widths[text] ??= _metrics.stringMetrics(text).advanceWidth;
}

/// The bundled fonts. The same measurements lay out the designer and the PDF,
/// so lines break in the same places in both.
class LabelFonts {
  LabelFonts._(this._faces);

  final Map<String, LabelFontFace> _faces;

  static LabelFonts? _loaded;

  static Future<LabelFonts> load() async => _loaded ??= await _load();

  static Future<LabelFonts> _load() async {
    final document = PdfDocument(); // Fonts need one, though nothing is drawn.
    final faces = <String, LabelFontFace>{};
    for (final font in LabelFont.values) {
      final loader = FontLoader(familyOf(font));
      for (final bold in [false, true]) {
        for (final italic in [false, true]) {
          final data = await rootBundle.load(_asset(font, bold, italic));
          loader.addFont(Future.value(data));
          faces[_asset(font, bold, italic)] = LabelFontFace._(
            data,
            PdfTtfFont(document, data),
            // This font leaves room for tall mathematics: half a line extra.
            ascent: font == LabelFont.serif ? 0.89 : null,
            lineHeight: font == LabelFont.serif ? 1.15 : null,
          );
        }
      }
      await loader.load();
    }
    return LabelFonts._(faces);
  }

  /// The name of the font for Flutter text.
  static String familyOf(LabelFont font) => 'label-${font.name}';

  static String _asset(LabelFont font, bool bold, bool italic) {
    final family = switch (font) {
      LabelFont.roboto => 'roboto',
      LabelFont.condensed => 'robotocondensed',
      LabelFont.serif => 'serif',
    };
    final style = '${bold ? 'bold' : ''}${italic ? 'italic' : ''}';
    return 'assets/fonts/$family-${style.isEmpty ? 'regular' : style}.ttf';
  }

  LabelFontFace faceOf(LabelElement element, LabelDesign design) =>
      _faces[_asset(
        element.font ?? design.font,
        element.bold,
        element.italic,
      )]!;

  /// [text] as it is printed in the box of [element].
  FittedText fit(LabelElement element, LabelDesign design, String text) {
    final face = faceOf(element, design);
    return fitText(
      face.printable(text),
      width: element.width * PdfPageFormat.mm,
      height: element.height * PdfPageFormat.mm,
      fontSize: element.fontSize,
      lineHeight: face.lineHeight,
      measure: face.measure,
    );
  }
}
