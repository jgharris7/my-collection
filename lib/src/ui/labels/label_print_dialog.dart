import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../data/collection_store.dart';
import '../../data/label_repository.dart';
import '../../domain/label_design.dart';
import '../../domain/label_sheet.dart';
import '../../domain/specimen.dart';
import '../../labels/label_fonts.dart';
import '../../labels/label_pdf.dart';
import '../common/dialogs.dart';
import '../common/form_inputs.dart';
import 'label_designer.dart';
import 'label_output.dart';
import 'length_field.dart';

/// Lays out labels for [specimens], in that order, on sheets to print.
Future<void> showLabelPrintDialog(
  BuildContext context, {
  required CollectionStore store,
  required LabelFonts fonts,
  required List<Specimen> specimens,
  LabelOutput output = const SystemLabelOutput(),
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => Dialog.fullscreen(
    child: LabelPrintDialog(
      store: store,
      fonts: fonts,
      specimens: specimens,
      output: output,
    ),
  ),
);

class LabelPrintDialog extends StatefulWidget {
  const LabelPrintDialog({
    super.key,
    required this.store,
    required this.fonts,
    required this.specimens,
    required this.output,
  });

  final CollectionStore store;
  final LabelFonts fonts;
  final List<Specimen> specimens;
  final LabelOutput output;

  @override
  State<LabelPrintDialog> createState() => _LabelPrintDialogState();
}

class _LabelPrintDialogState extends State<LabelPrintDialog> {
  static const _plain = 'Plain paper';
  static const _custom = 'Custom';
  static const _previewPages = 5;

  LabelRepository get _repository => widget.store.labels;

  late var _settings = _repository.settings;
  late var _designs = _repository.designs();
  late var _design = _designNamed(_settings.design);
  late final _periods = widget.store.lookups.periodNames();
  var _startAt = 1;
  var _busy = false;
  Uint8List? _preview;
  var _previewNumber = 0;

  LabelSheet get _sheet => _settings.sheet;
  LengthUnit get _unit => _settings.unit;
  LabelGrid get _grid => LabelGrid(_sheet, _design);

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  LabelDesign _designNamed(String? name) =>
      _designs.where((design) => design.name == name).firstOrNull ??
      _designs.first;

  Future<Uint8List> _build(List<Specimen> specimens) => buildLabelPdf(
    design: _design,
    sheet: _sheet,
    specimens: specimens,
    fonts: widget.fonts,
    periods: _periods,
    startAt: _startAt,
    outline: _settings.outline,
  );

  /// Rebuilds the preview, unless settings changed again in the meantime.
  Future<void> _refresh() async {
    final number = ++_previewNumber;
    final grid = _grid;
    final pdf = grid.isUsable
        ? await _build(
            widget.specimens
                .take(grid.perPage * _previewPages - _startAt + 1)
                .toList(),
          )
        : null;
    if (mounted && number == _previewNumber) setState(() => _preview = pdf);
  }

  void _update(LabelSettings settings) {
    setState(() {
      _settings = settings.copyWith(design: _design.name);
      final perPage = _grid.perPage;
      if (_startAt > perPage) _startAt = 1;
    });
    _repository.settings = _settings;
    unawaited(_refresh());
  }

  void _setSheet(LabelSheet sheet) => _update(_settings.copyWith(sheet: sheet));

  void _setDesign(LabelDesign design) {
    _design = design;
    _update(_settings);
  }

  String get _sheetName =>
      preCutSheets.entries
          .where((entry) => entry.value == _sheet)
          .firstOrNull
          ?.key ??
      (_sheet.isPreCut ? _custom : _plain);

  void _chooseSheet(String name) {
    if (preCutSheets[name] case final sheet?) {
      // Outlines would show beside the cuts.
      _update(_settings.copyWith(sheet: sheet, outline: false));
    } else if (name == _plain && _sheet.isPreCut) {
      _update(_settings.copyWith(sheet: const LabelSheet(), outline: true));
    }
  }

  static bool _same(double a, double b) => (a - b).abs() < 0.05;

  String get _pageName {
    final (short, long) = _sheet.isLandscape
        ? (_sheet.pageHeight, _sheet.pageWidth)
        : (_sheet.pageWidth, _sheet.pageHeight);
    return pageSizes
            .where(
              (size) => _same(size.width, short) && _same(size.height, long),
            )
            .firstOrNull
            ?.name ??
        _custom;
  }

  void _choosePage(String name) {
    final size = pageSizes.where((size) => size.name == name).firstOrNull;
    if (size == null) return;
    _setSheet(
      _sheet.isLandscape
          ? _sheet.copyWith(pageWidth: size.height, pageHeight: size.width)
          : _sheet.copyWith(pageWidth: size.width, pageHeight: size.height),
    );
  }

  String get _marginName =>
      marginChoices.entries
          .where(
            (choice) => [
              _sheet.top,
              _sheet.bottom,
              _sheet.left,
              _sheet.right,
            ].every((margin) => _same(margin, choice.value)),
          )
          .firstOrNull
          ?.key ??
      _custom;

  void _chooseMargins(String name) {
    if (marginChoices[name] case final margin?) {
      _setSheet(
        _sheet.copyWith(
          top: margin,
          bottom: margin,
          left: margin,
          right: margin,
        ),
      );
    }
  }

  Future<void> _editDesign() async {
    await NumberField.finishEditing();
    if (!mounted) return;
    final name = await showLabelDesigner(
      context,
      store: widget.store,
      fonts: widget.fonts,
      sample: widget.specimens.first,
      name: _design.name,
    );
    if (!mounted) return;
    // The unit may have been changed there.
    _settings = _settings.copyWith(unit: _repository.settings.unit);
    _designs = _repository.designs();
    _setDesign(_designNamed(name));
  }

  /// Makes the whole PDF and hands it to [send], which returns a message.
  Future<void> _output(Future<String?> Function(Uint8List) send) async {
    await NumberField.finishEditing();
    if (!mounted || !_grid.isUsable) return;
    setState(() => _busy = true);
    String? message;
    try {
      message = await send(await _build(widget.specimens));
    } on Exception catch (error) {
      message = 'Could not make the labels: $error';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (message != null) showMessage(context, message);
  }

  Future<void> _print() => _output(
    (pdf) async =>
        await widget.output.print(
          pdf,
          width: _sheet.pageWidth,
          height: _sheet.pageHeight,
        )
        ? 'Sent to the printer'
        : null,
  );

  Future<void> _savePdf() => _output((pdf) async {
    final path = await widget.output.save(pdf);
    return path == null ? null : 'Saved $path. Print it at actual size (100%).';
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: 360,
          child: Column(
            children: [
              Expanded(child: _controls()),
              const Divider(height: 1),
              _buttons(),
            ],
          ),
        ),
        const VerticalDivider(width: 1),
        Expanded(
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            child: _preview == null
                ? const SizedBox()
                : widget.output.preview(_preview!),
          ),
        ),
      ],
    ),
  );

  Widget _buttons() {
    final ready = _grid.isUsable && !_busy;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: ready ? _print : null,
            icon: const Icon(Icons.print_outlined),
            label: const Text('Print…'),
          ),
          OutlinedButton(
            onPressed: ready ? _savePdf : null,
            child: const Text('Save PDF…'),
          ),
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _controls() {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Print labels', style: theme.textTheme.titleLarge),
              ),
              UnitSelector(
                unit: _unit,
                onChanged: (unit) => _update(_settings.copyWith(unit: unit)),
              ),
            ],
          ),
          _summary(theme),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: ValueDropdown(
                  allowBlank: false,
                  label: 'Label design',
                  value: _design.name,
                  items: {
                    for (final design in _designs) design.name: design.name,
                  },
                  onChanged: (name) => _setDesign(_designNamed(name)),
                ),
              ),
              OutlinedButton(
                onPressed: _editDesign,
                child: const Text('Edit…'),
              ),
            ],
          ),
          ValueDropdown(
            allowBlank: false,
            label: 'Label sheet',
            value: _sheetName,
            items: {
              _plain: _plain,
              for (final name in preCutSheets.keys) name: name,
            },
            onChanged: _chooseSheet,
          ),
          ValueDropdown(
            allowBlank: false,
            label: 'Page size',
            value: _pageName,
            items: {for (final size in pageSizes) size.name: size.name},
            onChanged: _choosePage,
          ),
          _pair(
            _length(
              'Page width',
              _sheet.pageWidth,
              (value) => _sheet.copyWith(pageWidth: value),
              min: 20,
            ),
            _length(
              'Page height',
              _sheet.pageHeight,
              (value) => _sheet.copyWith(pageHeight: value),
              min: 20,
            ),
          ),
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Landscape'),
            value: _sheet.isLandscape,
            onChanged: (_) => _setSheet(
              _sheet.copyWith(
                pageWidth: _sheet.pageHeight,
                pageHeight: _sheet.pageWidth,
              ),
            ),
          ),
          ValueDropdown(
            allowBlank: false,
            label: 'Margins',
            value: _marginName,
            items: {for (final name in marginChoices.keys) name: name},
            onChanged: _chooseMargins,
          ),
          _pair(
            _length('Top', _sheet.top, (value) => _sheet.copyWith(top: value)),
            _length(
              'Bottom',
              _sheet.bottom,
              (value) => _sheet.copyWith(bottom: value),
            ),
          ),
          _pair(
            _length(
              'Left',
              _sheet.left,
              (value) => _sheet.copyWith(left: value),
            ),
            _length(
              'Right',
              _sheet.right,
              (value) => _sheet.copyWith(right: value),
            ),
          ),
          _pair(
            _length(
              'Between columns',
              _sheet.gapX,
              (value) => _sheet.copyWith(gapX: value),
            ),
            _length(
              'Between rows',
              _sheet.gapY,
              (value) => _sheet.copyWith(gapY: value),
            ),
          ),
          NumberField(
            label: 'First label to use on the first page',
            value: _startAt.toDouble(),
            min: 1,
            max: _grid.perPage < 1 ? 1 : _grid.perPage.toDouble(),
            decimals: 0,
            onChanged: (value) {
              setState(() => _startAt = value.round());
              unawaited(_refresh());
            },
          ),
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Outline each label, to cut along'),
            value: _settings.outline,
            onChanged: (value) => _update(_settings.copyWith(outline: value)),
          ),
        ],
      ),
    );
  }

  Widget _summary(ThemeData theme) {
    final grid = _grid;
    final problem = TextStyle(color: theme.colorScheme.error);
    if (grid.designTooLarge) {
      return Text(
        'The design is larger than the labels on this sheet. Choose another '
        'design or sheet, or edit the design and pick this sheet as its size.',
        style: problem,
      );
    }
    if (grid.perPage == 0) {
      return Text(
        'No label fits on the page with these margins.',
        style: problem,
      );
    }
    final labels = widget.specimens.length;
    final pages = grid.pagesFor(labels, startAt: _startAt);
    return Text(
      '$labels ${labels == 1 ? 'label' : 'labels'}, '
      '${grid.columns} across × ${grid.rows} down, '
      '$pages ${pages == 1 ? 'page' : 'pages'}'
      '${pages > _previewPages ? ' (the first $_previewPages are shown)' : ''}',
    );
  }

  Widget _pair(Widget first, Widget second) => Row(
    spacing: 8,
    children: [
      Expanded(child: first),
      Expanded(child: second),
    ],
  );

  Widget _length(
    String label,
    double value,
    LabelSheet Function(double) change, {
    double min = 0,
  }) => LengthField(
    label: label,
    value: value,
    unit: _unit,
    min: min,
    onChanged: (value) => _setSheet(change(value)),
  );
}
