import 'package:material_ui/material_ui.dart';

/// The width of [text] written on one line.
double textWidth(BuildContext context, String text, TextStyle style) => TextPainter.computeWidth(
  text: TextSpan(text: text, style: style),
  textDirection: Directionality.of(context),
  textScaler: MediaQuery.textScalerOf(context),
);
