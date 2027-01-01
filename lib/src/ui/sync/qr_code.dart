import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:barcode/barcode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:zxing2/qrcode.dart';

/// A QR code of [text], black on white whatever the theme.
class QrCode extends StatelessWidget {
  const QrCode(this.text, {super.key, this.size = 260});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'QR code to connect another device',
    image: true,
    child: CustomPaint(
      size: Size.square(size),
      painter: _QrPainter(
        text,
        MediaQuery.maybeDevicePixelRatioOf(context) ?? 1,
      ),
    ),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.text, this.pixelRatio);

  final String text;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final black = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    final bars = Barcode.qrCode()
        .make(text, width: 1000, height: 1000)
        .whereType<BarcodeBar>()
        .where((bar) => bar.black)
        .toList();
    // Every square gets the same whole number of pixels, and the code the empty
    // border of at least four squares that scanners need.
    final count = (1000 / bars.first.height).round();
    final square =
        (size.width * pixelRatio / (count + 8)).floorToDouble() / pixelRatio;
    final border =
        ((size.width - count * square) / 2 * pixelRatio).floorToDouble() /
        pixelRatio;
    double at(double position) =>
        border + (position * count / 1000).round() * square;
    for (final bar in bars) {
      canvas.drawRect(
        Rect.fromLTRB(
          at(bar.left),
          at(bar.top),
          at(bar.left + bar.width),
          at(bar.top + bar.height),
        ),
        black,
      );
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) =>
      old.text != text || old.pixelRatio != pixelRatio;
}

/// The text of the QR code in a picture, or null if none can be read.
Future<String?> readQrCode(Uint8List picture) async {
  // A photo may be too large, too fine or too coarse: try several sizes.
  for (final width in const [900, 500, 1600]) {
    final ByteData? pixels;
    final int w, h;
    try {
      final codec = await ui.instantiateImageCodec(
        picture,
        targetWidth: width,
        allowUpscaling: false,
      );
      final image = (await codec.getNextFrame()).image;
      (w, h) = (image.width, image.height);
      pixels = await image.toByteData();
      image.dispose();
      codec.dispose();
    } on Exception {
      return null; // Not a picture.
    }
    if (pixels == null) return null;
    final argb = Int32List(w * h);
    for (var i = 0; i < argb.length; i++) {
      final rgba = pixels.getUint32(i * 4);
      argb[i] = 0xFF000000 | (rgba >> 8);
    }
    final source = RGBLuminanceSource(w, h, argb);
    for (final binarizer in [
      HybridBinarizer(source),
      GlobalHistogramBinarizer(source),
    ]) {
      try {
        return QRCodeReader()
            .decode(
              BinaryBitmap(binarizer),
              hints: DecodeHints()..put(DecodeHintType.tryHarder),
            )
            .text;
      } on Object {
        // Not found this way.
      }
    }
  }
  return null;
}
