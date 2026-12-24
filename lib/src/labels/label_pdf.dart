import 'dart:typed_data';

import 'package:pdf/pdf.dart';

import '../domain/label_content.dart';
import '../domain/label_design.dart';
import '../domain/label_sheet.dart';
import '../domain/specimen.dart';
import 'label_fonts.dart';

/// Makes a PDF with a label for each of [specimens], at actual size.
///
/// [startAt] is the first label to use on the first page, from 1, so that a
/// partly used sheet can be finished. [outline] draws the edge of each label.
Future<Uint8List> buildLabelPdf({
  required LabelDesign design,
  required LabelSheet sheet,
  required List<Specimen> specimens,
  required LabelFonts fonts,
  LabelNames names = const LabelNames(),
  int startAt = 1,
  bool outline = false,
}) {
  const mm = PdfPageFormat.mm;
  final grid = LabelGrid(sheet, design);
  if (!grid.isUsable) {
    throw ArgumentError('The design does not fit on the sheet');
  }
  final document = PdfDocument();
  final pdfFonts = <LabelFontFace, PdfFont>{};
  final pageHeight = sheet.pageHeight * mm;
  late PdfGraphics graphics;

  for (final (index, specimen) in specimens.indexed) {
    final position = (index + startAt - 1) % grid.perPage;
    if (index == 0 || position == 0) {
      graphics = PdfPage(
        document,
        pageFormat: PdfPageFormat(sheet.pageWidth * mm, pageHeight),
      ).getGraphics();
    }
    final origin = grid.origin(position);
    final cell = grid.cell(position);
    if (design.glows) {
      graphics
        ..setFillColor(PdfColors.black)
        ..drawRect(
          cell.x * mm,
          pageHeight - (cell.y + grid.cellHeight) * mm,
          grid.cellWidth * mm,
          grid.cellHeight * mm,
        )
        ..fillPath();
    }
    if (outline) {
      graphics
        // On black, dark enough not to glow much along the cut.
        ..setStrokeColor(design.glows ? PdfColors.grey700 : PdfColors.grey600)
        ..setLineWidth(0.4)
        ..drawRect(
          origin.x * mm,
          pageHeight - (origin.y + design.height) * mm,
          design.width * mm,
          design.height * mm,
        )
        ..strokePath();
    }
    for (final placed in design.elements) {
      final element = placed.within(design.width, design.height);
      final text = LabelContent.textOf(element, specimen, names: names);
      if (text.trim().isEmpty) continue;
      graphics.setFillColor(
        PdfColor.fromInt(0xFF000000 | design.colorOf(element)),
      );
      final face = fonts.faceOf(element, design);
      final font = pdfFonts[face] ??= PdfTtfFont(document, face.data);
      final fitted = fonts.fit(element, design, text);
      final size = fitted.fontSize;
      for (final (number, line) in fitted.lines.indexed) {
        if (line.isEmpty) continue;
        final spare = element.width * mm - face.measure(line) * size;
        // PDF measures up from the bottom of the page.
        graphics.drawString(
          font,
          size,
          line,
          (origin.x + element.x) * mm + spare * alignmentFactor(element.align),
          pageHeight -
              (origin.y + element.y) * mm -
              (face.ascent + number * face.lineHeight) * size,
        );
      }
    }
  }
  return document.save();
}

/// The part of the spare width that goes to the left of the text.
double alignmentFactor(LabelAlign align) => switch (align) {
  LabelAlign.left => 0,
  LabelAlign.center => 0.5,
  LabelAlign.right => 1,
};
