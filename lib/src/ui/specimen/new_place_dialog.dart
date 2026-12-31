import 'package:material_ui/material_ui.dart';

import 'specimen_controller.dart';

/// Asks whether to add the nation or state [name] to the tables.
Future<NewPlaceAnswer> askAboutNewPlace(
  BuildContext context,
  String kind,
  String name,
) async =>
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
