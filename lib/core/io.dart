import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';

export 'io_native.dart' if (dart.library.js_interop) 'io_web.dart';

Future<({String name, Uint8List bytes})?> upload(String accept) async {
  final extensions = accept
      .split(',')
      .where((part) => part.startsWith('.'))
      .map((part) => part.substring(1))
      .toList();
  final files = await FilePicker.pickFiles(
    type: extensions.isEmpty ? FileType.any : FileType.custom,
    allowedExtensions: extensions.isEmpty ? null : extensions,
  );
  if (files.isEmpty) return null;
  final file = files.single;
  const maxBytes = 8 * 1024 * 1024;
  final size = await file.length();
  if (size != null && size > maxBytes) {
    throw const FormatException('Choose a file under 8 MB.');
  }
  final Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } on Exception {
    throw const FormatException('The selected file could not be opened.');
  }
  if (bytes.length > maxBytes) {
    throw const FormatException('Choose a file under 8 MB.');
  }
  return (name: file.name, bytes: bytes);
}
