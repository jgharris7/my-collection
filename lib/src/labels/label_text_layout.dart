/// Text broken into lines at the size at which it fits.
typedef FittedText = ({List<String> lines, double fontSize});

/// Text is never made smaller than this many points to fit.
const minFontSize = 4.0;

/// Fits [text] into a box, all sizes in points.
///
/// Wraps between words, and uses a smaller size than [fontSize] if needed. What
/// does not fit even at [minFontSize] ends in "…". [measure] gives the width of
/// a text at size 1, and [lineHeight] is the height of a line at size 1.
FittedText fitText(
  String text, {
  required double width,
  required double height,
  required double fontSize,
  required double lineHeight,
  required double Function(String) measure,
}) {
  const tolerance = 0.01;
  final paragraphs = text.trim().split(RegExp(r'\r?\n'));

  List<String> wrap(double size, {bool breakWords = false}) {
    final limit = (width + tolerance) / size;
    final lines = <String>[];
    for (final paragraph in paragraphs) {
      var line = '';
      for (var word in paragraph.split(RegExp(r'\s+'))) {
        final joined = line.isEmpty ? word : '$line $word';
        if (measure(joined) <= limit) {
          line = joined;
          continue;
        }
        if (line.isNotEmpty) lines.add(line);
        while (breakWords && word.length > 1 && measure(word) > limit) {
          var end = word.length - 1;
          while (end > 1 && measure(word.substring(0, end)) > limit) {
            end--;
          }
          lines.add(word.substring(0, end));
          word = word.substring(end);
        }
        line = word;
      }
      lines.add(line);
    }
    return lines;
  }

  final smallest = fontSize < minFontSize ? fontSize : minFontSize;
  for (var size = fontSize; size >= smallest; size -= 0.25) {
    if (lineHeight * size > height + tolerance && size > smallest) continue;
    final lines = wrap(size);
    if (lines.length * lineHeight * size <= height + tolerance &&
        lines.every((line) => measure(line) * size <= width + tolerance)) {
      return (lines: lines, fontSize: size);
    }
  }

  final lines = wrap(smallest, breakWords: true);
  final room = ((height + tolerance) / (lineHeight * smallest)).floor();
  final kept = room < 1 ? 1 : room;
  if (lines.length <= kept) return (lines: lines, fontSize: smallest);
  var last = lines[kept - 1];
  while (last.isNotEmpty && measure('$last…') * smallest > width) {
    last = last.substring(0, last.length - 1);
  }
  return (
    lines: [...lines.take(kept - 1), '${last.trimRight()}…'],
    fontSize: smallest,
  );
}
