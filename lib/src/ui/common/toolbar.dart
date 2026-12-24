import 'package:material_ui/material_ui.dart';

/// Two groups of controls on one line, or on two lines if [width] is lacking.
class Toolbar extends StatelessWidget {
  const Toolbar({
    super.key,
    required this.width,
    required this.leading,
    required this.trailing,
  });

  /// The least width at which both groups fit on one line.
  final double width;

  /// May contain [Expanded] children.
  final List<Widget> leading;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    child: LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= width
          ? Row(spacing: 6, children: [...leading, ...trailing])
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Row(spacing: 6, children: leading),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  children: trailing,
                ),
              ],
            ),
    ),
  );
}
