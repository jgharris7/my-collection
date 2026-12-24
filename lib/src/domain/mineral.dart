import 'package:meta/meta.dart';

/// Columns of the mineral reference table, in display order.
enum MineralField {
  name('Name', 'Name'),
  formula('Formula', 'Formula'),
  composition('Composition', 'Composition'),
  crystalSystem('CrystalSystem', 'Crystal system'),
  dana('Dana', 'Dana'),
  strunz('Strunz', 'Strunz'),
  mineralClass('Class', 'Class'),
  group('Group', 'Group'),
  varieties('Varieties', 'Varieties'),
  notes('Min_Notes', 'Notes'),
  verified('Verified', 'Verified'),
  status('MinStatus', 'Status'),
  altName('AltName', 'Alt name');

  const MineralField(this.column, this.label);

  final String column;
  final String label;
}

/// An entry in the mineral reference table.
@immutable
class Mineral {
  const Mineral({this.id, this.values = const {}});

  final int? id;
  final Map<MineralField, String> values;

  String operator [](MineralField field) => values[field] ?? '';

  bool get verified => this[MineralField.verified] == '1';
}
