import 'dart:io';

Future<String?> downloadCsvFile(String filename, String csvContent) async {
  final home =
      Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  Directory dir;
  if (home != null &&
      Directory('$home${Platform.pathSeparator}Downloads').existsSync()) {
    dir = Directory('$home${Platform.pathSeparator}Downloads');
  } else {
    dir = Directory.systemTemp;
  }
  final file = File('${dir.path}${Platform.pathSeparator}$filename');
  await file.writeAsString(csvContent);
  return file.path;
}
