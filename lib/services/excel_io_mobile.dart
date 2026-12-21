import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<String> saveAndShareExcel(Uint8List bytes, String fileName) async {
  final dir = await getApplicationDocumentsDirectory();
  final file = File('${dir.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);

  // share_plus v10 static API
  await Share.shareXFiles(
    [XFile(file.path)],
    subject: 'DPS TODO Tasks (Excel)',
  );
  return 'Saved to ${file.path}';
}
