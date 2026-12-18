import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/utils/share_helper.dart';
import '../../../widgets/pdf_viewer_page.dart';
import 'admin_data_table.dart';

/// Writes [bytes] to a temp file and opens the share sheet.
Future<void> shareBytes(Uint8List bytes, String fileName, {String? mimeType}) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path, mimeType: mimeType)],
      subject: fileName,
      sharePositionOrigin: defaultShareOrigin(),
    ),
  );
}

/// Downloads with [load] then shares, showing a snackbar on failure.
Future<void> downloadAndShare(BuildContext context, Future<Uint8List> Function() load, String fileName, {String? mimeType}) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(SnackBar(content: Text('Preparing $fileName…'), duration: const Duration(seconds: 2)));
  try {
    final bytes = await load();
    await shareBytes(bytes, fileName, mimeType: mimeType);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(adminError(e))));
  }
}

/// Opens a PDF preview with print/share (printing package).
void openPdf(BuildContext context, {required String title, required String fileName, required Future<Uint8List> Function() load}) {
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => PdfViewerPage(title: title, fileName: fileName, loadBytes: load),
    ),
  );
}
