import 'package:material_ui/material_ui.dart';

import '../../domain/specimen_field.dart';
import '../common/dialogs.dart';
import '../common/form_inputs.dart';
import '../specimen/new_place_dialog.dart';
import '../specimen/specimen_controller.dart';
import '../specimen/specimen_form.dart';
import 'companion_session.dart';

/// The form for a new specimen or an edit that was started in the session's
/// controller. Closes with the specimen's sequence number, or null if
/// cancelled.
class SpecimenEditPage extends StatefulWidget {
  const SpecimenEditPage({super.key, required this.session});

  final CompanionSession session;

  static Future<int?> open(BuildContext context, CompanionSession session) =>
      Navigator.of(context).push<int>(
        MaterialPageRoute(builder: (_) => SpecimenEditPage(session: session)),
      );

  @override
  State<SpecimenEditPage> createState() => _SpecimenEditPageState();
}

class _SpecimenEditPageState extends State<SpecimenEditPage> {
  SpecimenController get _controller => widget.session.specimen;
  late final _isNew = _controller.shown?.specNum == null;

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final saved = await _controller.apply(
      (kind, name) => askAboutNewPlace(context, kind, name),
    );
    if (!mounted) return;
    if (saved) {
      Navigator.pop(context, _controller.shown!.specNum);
    } else if (_controller.errors.isNotEmpty) {
      showMessage(context, _controller.errors.values.join('\n'));
    }
  }

  Future<void> _close() async {
    if (_controller.isModified &&
        !await confirm(
          context,
          title: 'Discard changes?',
          message: 'Your changes to this specimen will be lost.',
          action: 'Discard',
        )) {
      return;
    }
    if (!mounted) return;
    _controller.cancel();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (popped, _) {
      if (!popped) _close();
    },
    child: Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close),
          onPressed: _close,
        ),
        title: Text(_isNew ? 'New specimen' : 'Edit specimen'),
        actions: [
          FilledButton(onPressed: _save, child: const Text('Save')),
          const SizedBox(width: 12),
        ],
      ),
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          final shown = _controller.shown;
          if (shown == null) return const SizedBox();
          final configuration = widget.session.store.configuration.current;
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                spacing: 12,
                children: [
                  SpecimenForm(controller: _controller),
                  if (configuration.isShown(SpecimenField.notes))
                    SizedBox(
                      height: 160,
                      child: ValueTextField(
                        label: configuration.labelOf(SpecimenField.notes),
                        value: shown[SpecimenField.notes],
                        revision: _controller.formRevision,
                        enabled: _controller.isEditing,
                        expands: true,
                        onChanged: (value) =>
                            _controller.setValue(SpecimenField.notes, value),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
