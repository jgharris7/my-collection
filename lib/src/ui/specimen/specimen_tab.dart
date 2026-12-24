import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/configuration.dart';
import '../../domain/specimen_field.dart';
import '../../domain/specimen_type.dart';
import '../common/dialogs.dart';
import '../common/form_inputs.dart';
import '../common/toolbar.dart';
import 'photo_panel.dart';
import 'specimen_controller.dart';
import 'specimen_form.dart';
import 'specimen_label.dart';

/// Data entry: one specimen at a time.
class SpecimenTab extends StatefulWidget {
  const SpecimenTab({
    super.key,
    required this.controller,
    this.photoPicker = pickPhotos,
  });

  final SpecimenController controller;
  final PhotoPicker photoPicker;

  @override
  State<SpecimenTab> createState() => _SpecimenTabState();
}

class _SpecimenTabState extends State<SpecimenTab> {
  final _find = TextEditingController();
  final _scroll = ScrollController();

  SpecimenController get _controller => widget.controller;

  @override
  void dispose() {
    _find.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _findId() {
    if (_find.text.trim().isEmpty) return;
    if (!_controller.findById(_find.text)) {
      showMessage(context, 'No specimen number starts with "${_find.text}"');
    }
  }

  Future<void> _apply() async {
    if (await _controller.apply(_askAboutNewPlace)) return;
    if (!mounted || _controller.errors.isEmpty) return;
    showMessage(context, _controller.errors.values.join('\n'));
  }

  Future<NewPlaceAnswer> _askAboutNewPlace(String kind, String name) async =>
      await showDialog<NewPlaceAnswer>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('New $kind'),
          content: Text(
            '"$name" is not in the table of locations. Add it?\n\n'
            'If you choose "Don\'t add", it is saved with this specimen only.',
          ),
          actions: [
            for (final (label, answer) in const [
              ('Cancel', NewPlaceAnswer.cancel),
              ("Don't add", NewPlaceAnswer.dontAdd),
              ('Add', NewPlaceAnswer.add),
            ])
              TextButton(
                onPressed: () => Navigator.pop(context, answer),
                child: Text(label),
              ),
          ],
        ),
      ) ??
      NewPlaceAnswer.cancel;

  Future<void> _cancel() async {
    if (_controller.isModified &&
        !await confirm(
          context,
          title: 'Discard changes?',
          message: 'Your changes to this specimen will be lost.',
          action: 'Discard',
        )) {
      return;
    }
    _controller.cancel();
  }

  Future<void> _delete() async {
    final specimen = _controller.shown!;
    final confirmed = await confirm(
      context,
      title: 'Delete specimen?',
      message:
          '${specimen[SpecimenField.specId]} – ${specimen.displayName}\n\n'
          'This cannot be undone. Photo files are kept.',
      action: 'Delete',
    );
    if (confirmed) _controller.delete();
  }

  Future<void> _showLabel() async {
    final text = specimenLabelText(_controller.shown!);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Label data'),
        content: SelectableText(text),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Copy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => Column(
      children: [
        Expanded(
          child: _controller.shown == null
              ? const Center(
                  child: Text('The collection is empty. Choose New.'),
                )
              : Padding(
                  padding: const EdgeInsets.all(10),
                  child: LayoutBuilder(builder: _body),
                ),
        ),
        const Divider(height: 1),
        _toolbar(context),
      ],
    ),
  );

  Widget _body(BuildContext context, BoxConstraints constraints) {
    final photos = PhotoPanel(
      controller: _controller,
      picker: widget.photoPicker,
    );
    if (constraints.maxWidth < 900) {
      return SingleChildScrollView(
        controller: _scroll,
        child: Column(
          children: [
            SpecimenForm(controller: _controller),
            SizedBox(height: 260, child: photos),
            if (_showNotes) ...[
              const SizedBox(height: 10),
              SizedBox(height: 180, child: _notes()),
            ],
          ],
        ),
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: 5,
          child: Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.only(right: 14),
              child: SpecimenForm(controller: _controller),
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: Column(
            children: [
              Expanded(flex: 3, child: photos),
              if (_showNotes) ...[
                const SizedBox(height: 14),
                Expanded(flex: 2, child: _notes()),
              ],
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (_controller.isModified) const Text('Modified'),
                  const SizedBox(width: 12),
                  TextButton.icon(
                    onPressed: _showLabel,
                    icon: const Icon(Icons.label_outline),
                    label: const Text('Label data'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Configuration get _configuration => _controller.store.configuration.current;
  bool get _showNotes => _configuration.isShown(SpecimenField.notes);

  Widget _notes() => ValueTextField(
    label: _configuration.labelOf(SpecimenField.notes),
    value: _controller.shown![SpecimenField.notes],
    revision: _controller.formRevision,
    enabled: _controller.isEditing,
    expands: true,
    onChanged: (value) => _controller.setValue(SpecimenField.notes, value),
  );

  Widget _toolbar(BuildContext context) {
    final editing = _controller.isEditing;
    final hasRecord = _controller.shown != null;
    final index = _controller.index;
    return Toolbar(
      width: 1150,
      leading: [
        SizedBox(
          width: 150,
          child: TextField(
            controller: _find,
            enabled: !editing,
            decoration: fieldDecoration('Number to find'),
            onSubmitted: (_) => _findId(),
          ),
        ),
        OutlinedButton(
          onPressed: editing ? null : _findId,
          child: const Text('Find Id'),
        ),
        IconButton(
          tooltip: 'Previous',
          onPressed: editing || index <= 0
              ? null
              : () => _controller.showAt(index - 1),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: _controller.count < 2
              ? const SizedBox()
              : Slider(
                  max: _controller.count - 1.0,
                  value: index.clamp(0, _controller.count - 1).toDouble(),
                  onChanged: editing
                      ? null
                      : (value) => _controller.showAt(value.round()),
                ),
        ),
        IconButton(
          tooltip: 'Next',
          onPressed: editing || index >= _controller.count - 1
              ? null
              : () => _controller.showAt(index + 1),
          icon: const Icon(Icons.chevron_right),
        ),
        Text(
          hasRecord && index >= 0
              ? '${index + 1} of ${_controller.count}'
              : '${_controller.count} specimens',
        ),
      ],
      trailing: [
        MenuAnchor(
          menuChildren: [
            for (final type in SpecimenType.values)
              MenuItemButton(
                onPressed: () => _controller.startNew(type),
                child: Text('New ${type.label.toLowerCase()}'),
              ),
          ],
          builder: (context, menu, _) => FilledButton.tonal(
            onPressed: editing
                ? null
                : () => menu.isOpen ? menu.close() : menu.open(),
            child: const Text('New'),
          ),
        ),
        FilledButton.tonal(
          onPressed: editing || !hasRecord ? null : _controller.startDuplicate,
          child: const Text('Dup'),
        ),
        FilledButton.tonal(
          onPressed: editing || !hasRecord ? null : _delete,
          child: const Text('Delete'),
        ),
        FilledButton.tonal(
          onPressed: editing || !hasRecord ? null : _controller.startEdit,
          child: const Text('Edit'),
        ),
        OutlinedButton(
          onPressed: editing ? _cancel : null,
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: editing ? _apply : null,
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
