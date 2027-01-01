import 'package:material_ui/material_ui.dart';

/// Explains how to put the web app on an iPhone's Home Screen. Only there does
/// iOS keep its copy of the collection for long.
class HomeScreenPage extends StatelessWidget {
  const HomeScreenPage({super.key, required this.onContinue});

  /// Goes on in Safari.
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Put the app on your phone')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        for (final (icon, text) in const [
          (
            Icons.ios_share,
            'Tap the Share button of Safari: a square with an arrow. You may '
                'have to tap ⋯ first.',
          ),
          (Icons.add_box_outlined, 'Scroll down and tap Add to Home Screen.'),
          (Icons.check, 'Tap Add.'),
          (
            Icons.apps,
            'Close Safari, and open the new Collection icon on your Home '
                'Screen.',
          ),
          (
            Icons.qr_code_scanner,
            'There tap Connect to my collection, then Scan the code, and take a '
                'picture of the square code on your computer.',
          ),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                Expanded(
                  child: Text(
                    text,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
        const Text(
          'Always open it from this icon. Safari does not keep the collection '
          'for long.',
        ),
        const SizedBox(height: 24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: onContinue,
            child: const Text('Go on in Safari instead'),
          ),
        ),
      ],
    ),
  );
}
