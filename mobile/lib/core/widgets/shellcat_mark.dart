import 'package:flutter/widgets.dart';

class ShellcatMark extends StatelessWidget {
  const ShellcatMark(this.size, {super.key, this.decorative = false});

  final double size;
  final bool decorative;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/shellcat.png',
    width: size,
    height: size,
    excludeFromSemantics: decorative,
    semanticLabel: decorative ? null : 'STerm SSH',
  );
}
