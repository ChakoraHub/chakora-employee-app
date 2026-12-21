import 'dart:convert';
import 'dart:js_interop';

@JS('document.createElement')
external _JSAnchorElement _createElement(String tag);

@JS('document.body.appendChild')
external void _appendChild(_JSAnchorElement node);

@JS('document.body.removeChild')
external void _removeChild(_JSAnchorElement node);

extension type _JSAnchorElement(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external void click();
}

Future<String?> downloadCsvFile(String filename, String csvContent) async {
  final encoded = base64Encode(utf8.encode(csvContent));
  final anchor = _createElement('a');
  anchor.href = 'data:text/csv;charset=utf-8;base64,$encoded';
  anchor.download = filename;
  _appendChild(anchor);
  anchor.click();
  _removeChild(anchor);
  return filename;
}
