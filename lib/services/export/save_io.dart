import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

Future<String?> saveLocalFile(Uint8List bytes, String name, String mime) async {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return const MethodChannel('thaman/export').invokeMethod<String>(
      'saveFile',
      {'bytes': bytes, 'name': name, 'mimeType': mime},
    );
  }
  final userDirectory =
      Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'];
  if (userDirectory == null || userDirectory.isEmpty) {
    throw const FileSystemException('تعذر تحديد مجلد حفظ الملفات');
  }
  final directory = Directory(
    '$userDirectory${Platform.pathSeparator}${Platform.isIOS ? 'Documents' : 'Downloads'}',
  );
  await directory.create(recursive: true);
  final file = File('${directory.path}${Platform.pathSeparator}$name');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
