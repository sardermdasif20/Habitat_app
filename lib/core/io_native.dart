import 'package:flutter/services.dart';

Future<bool> download(String name, String text, String type) async {
  await Clipboard.setData(ClipboardData(text: text));
  return false;
}
