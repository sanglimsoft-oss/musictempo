import 'package:flutter/widgets.dart';

extension Strings on BuildContext {
  /// The Korean text on a Korean device, the English one everywhere else.
  String t(String en, String ko) =>
      Localizations.localeOf(this).languageCode == 'ko' ? ko : en;
}

/// `m:ss`, or `m:ss.cc` with [precise].
String formatTime(Duration d, {bool precise = false}) {
  final seconds = '${d.inSeconds % 60}'.padLeft(2, '0');
  final text = '${d.inMinutes}:$seconds';
  if (!precise) return text;
  return '$text.${'${d.inMilliseconds % 1000 ~/ 10}'.padLeft(2, '0')}';
}
