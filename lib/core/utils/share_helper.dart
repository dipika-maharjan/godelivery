import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// iPad shows the share sheet as a popover and needs an anchor rect, or the
/// share call fails (App Review tests on iPad). Default to the screen centre.
Rect defaultShareOrigin() {
  final view = ui.PlatformDispatcher.instance.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  return Rect.fromCenter(
    center: Offset(size.width / 2, size.height / 2),
    width: 1,
    height: 1,
  );
}

/// Shares plain text (e.g. a tracking link) via the OS share sheet.
Future<void> shareText(String text, {String? subject}) {
  return SharePlus.instance.share(
    ShareParams(
      text: text,
      subject: subject,
      sharePositionOrigin: defaultShareOrigin(),
    ),
  );
}

/// Writes [contents] to a temp file named [fileName] and shares it.
Future<void> shareTextFile(
  String contents, {
  required String fileName,
  String? subject,
}) async {
  final tempDir = await getTemporaryDirectory();
  final file = File('${tempDir.path}/$fileName');
  await file.writeAsString(contents, flush: true);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path)],
      subject: subject,
      sharePositionOrigin: defaultShareOrigin(),
    ),
  );
}

/// Captures whatever is under [boundaryKey] (a [RepaintBoundary]'s key) as a
/// PNG and shares it as an image, optionally with [text]/[subject].
Future<void> shareWidgetSnapshot(
  GlobalKey boundaryKey, {
  String fileName = 'snapshot.png',
  String? text,
  String? subject,
}) async {
  final boundary =
      boundaryKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) return;

  final image = await boundary.toImage(pixelRatio: 3.0);
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  if (byteData == null) return;
  final bytes = byteData.buffer.asUint8List();

  final tempDir = await getTemporaryDirectory();
  final file = File('${tempDir.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);

  await SharePlus.instance.share(
    ShareParams(
      files: [XFile(file.path)],
      text: text,
      subject: subject,
      sharePositionOrigin: defaultShareOrigin(),
    ),
  );
}
