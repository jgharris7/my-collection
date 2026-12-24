import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

/// Shows, prints and saves a PDF. Tests use another one.
abstract class LabelOutput {
  const LabelOutput();

  Widget preview(Uint8List pdf);

  /// Shows the print dialog of the system. Returns false if cancelled.
  Future<bool> print(
    Uint8List pdf, {
    required double width,
    required double height,
  });

  /// Asks for a file. Returns its path, or null if cancelled.
  Future<String?> save(Uint8List pdf);
}

class SystemLabelOutput extends LabelOutput {
  const SystemLabelOutput();

  @override
  Widget preview(Uint8List pdf) => PdfPreview(
    key: ValueKey(identityHashCode(pdf)),
    build: (_) => pdf,
    useActions: false,
    loadingWidget: const CircularProgressIndicator(),
  );

  @override
  Future<bool> print(
    Uint8List pdf, {
    required double width,
    required double height,
  }) => Printing.layoutPdf(
    name: 'Specimen labels',
    format: PdfPageFormat(width * PdfPageFormat.mm, height * PdfPageFormat.mm),
    // The pages are finished: another paper must not change the layout.
    dynamicLayout: false,
    windowsModernDialog: true,
    onLayout: (_) => pdf,
  );

  @override
  Future<String?> save(Uint8List pdf) async {
    final location = await getSaveLocation(
      suggestedName: 'Specimen labels.pdf',
      acceptedTypeGroups: const [
        XTypeGroup(
          label: 'PDF',
          extensions: ['pdf'],
          uniformTypeIdentifiers: ['com.adobe.pdf'],
        ),
      ],
    );
    if (location == null) return null;
    final path = location.path.toLowerCase().endsWith('.pdf')
        ? location.path
        : '${location.path}.pdf';
    await File(path).writeAsBytes(pdf, flush: true);
    return path;
  }
}
