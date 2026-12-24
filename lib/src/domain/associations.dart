/// The associated minerals are one comma-separated column in the database but
/// are edited as [associationSlots] separate fields.
const associationSlots = 3;

/// Splits [text] into exactly [associationSlots] parts. Any extra entries stay
/// together in the last part so that nothing is lost.
List<String> splitAssociations(String text) {
  final parts = text
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  return [
    for (var i = 0; i < associationSlots - 1; i++)
      i < parts.length ? parts[i] : '',
    parts.skip(associationSlots - 1).join(', '),
  ];
}

String joinAssociations(Iterable<String> parts) => parts
    .map((part) => part.trim())
    .where((part) => part.isNotEmpty)
    .join(', ');
