const _entities = {
  '&lt;': '<',
  '&gt;': '>',
  '&quot;': '"',
  '&#39;': "'",
  '&apos;': "'",
  '&nbsp;': ' ',
  '&amp;': '&', // Last, so that "&amp;lt;" becomes "&lt;".
};

/// Converts the HTML documents that SASKlithic stored as notes to plain text.
/// Text that is not an HTML document is returned unchanged.
String legacyHtmlToText(String source) {
  final start = source.trimLeft().toLowerCase();
  if (!start.startsWith('<!doctype html') && !start.startsWith('<html')) {
    return source;
  }
  var text = source
      .replaceAll(
        RegExp(r'<head.*?</head>', caseSensitive: false, dotAll: true),
        '',
      )
      .replaceAll(RegExp(r'>\s*\n'), '>')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|li|h\d|tr)>', caseSensitive: false), '\n')
      .replaceAll(RegExp('<[^>]*>'), '');
  _entities.forEach((entity, char) => text = text.replaceAll(entity, char));
  return text.trim();
}

const _subscripts = '₀₁₂₃₄₅₆₇₈₉';
const _superscripts = '⁰¹²³⁴⁵⁶⁷⁸⁹';

/// Shows a formula such as `CaCO<sub>3</sub>` as `CaCO₃`.
String formulaToText(String formula) {
  String convert(String source, String tag, String digits) =>
      source.replaceAllMapped(
        RegExp('<$tag>(.*?)</$tag>', caseSensitive: false),
        (match) => match[1]!.split('').map((char) {
          final digit = int.tryParse(char);
          if (digit != null) return digits[digit];
          if (tag == 'sup' && char == '+') return '⁺';
          if (tag == 'sup' && char == '-') return '⁻';
          return char;
        }).join(),
      );
  return convert(
    convert(formula, 'sub', _subscripts),
    'sup',
    _superscripts,
  ).replaceAll(RegExp('</?(sub|sup|i|b)>', caseSensitive: false), '');
}
