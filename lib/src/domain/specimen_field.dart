/// The table in which a [SpecimenField] is stored.
enum FieldTable { specimens, geology, fossil }

/// Every editable attribute of a specimen, with its database column and label.
///
/// `Cust1`..`Cust10` are the custom columns of the original SASKlithic
/// database; their default labels come from its `SpecLbl` configuration. The
/// user can change every label: show the one from `Configuration.labelOf`.
enum SpecimenField {
  specId('SpecId', 'Specimen number'),
  name('Name', 'Name'),
  variety('Variety', 'Variety'),
  associations('Assoc', 'Associations'),
  genus('Genus', 'Genus', table: FieldTable.fossil),
  species('Species', 'Species', table: FieldTable.fossil),
  rock('Rock', 'Rock', table: FieldTable.fossil),
  formation('Formation', 'Formation', table: FieldTable.geology),
  period('TimeIndex', 'Period', table: FieldTable.geology),
  nation('Nation', 'Nation'),
  state('State', 'State / Province'),
  city('City', 'City'),
  county('County', 'County'),
  place('Mine', 'Place'),
  details('MineLoc', 'Details'),
  sizeClass('SizeClass', 'Size class'),
  condition('Condition', 'Condition'),
  mass('Dimension', 'Mass', numeric: true),
  crystalSize('XtlSize', 'Xtl size'),
  color('Color', 'Color'),
  form('Form', 'Form'),
  locationCode('Cust1', 'Location code'),
  numberAtLocation('Cust2', 'No. at location'),
  miscIdNotes('Cust3', 'Misc id notes'),
  hardness('Cust4', 'Hardness'),
  fluorescence('Cust5', 'Fluorescence'),
  chemTest('Cust6', 'Chem test'),
  properties('Cust7', 'Properties'),
  dimensions('Cust8', 'Dimensions'),
  c9('Cust9', 'C9'),
  mindatId('Cust10', 'Mindat ID'),
  acquiredBy('AcqMethod', 'Acquired by'),
  status('Status', 'Status'),
  from('AcqLoc', 'From'),
  cost('Cost', 'Cost', numeric: true),
  value('Value', 'Value', numeric: true),
  acquired('AcqDate', 'Acquired'),
  valued('ValueDate', 'Valued'),
  placement('Placement', 'Placement'),
  notes('Notes', 'Notes');

  const SpecimenField(
    this.column,
    this.label, {
    this.table = FieldTable.specimens,
    this.numeric = false,
  });

  final String column;
  final String label;
  final FieldTable table;

  /// Whether the text in this column should be sorted as a number.
  final bool numeric;

  static Iterable<SpecimenField> inTable(FieldTable table) =>
      values.where((field) => field.table == table);
}
