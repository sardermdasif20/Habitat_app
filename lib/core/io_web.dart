import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

Future<bool> download(String name, String text, String type) async {
  final blob = web.Blob([text.toJS].toJS, web.BlobPropertyBag(type: type));
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body?.append(link);
  link.click();
  link.remove();
  Timer(const Duration(seconds: 2), () => web.URL.revokeObjectURL(url));
  return true;
}
