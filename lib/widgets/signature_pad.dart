import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Full-screen signature capture. Pops a PNG data URL
/// (`data:image/png;base64,…`) or null when cancelled.
Future<String?> showSignatureDialog(
  BuildContext context, {
  String title = 'Signature',
  String message = 'Sign below.',
  String confirmLabel = 'Save signature',
  String emptyError = 'Please sign before continuing.',
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => SignatureCaptureDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      emptyError: emptyError,
    ),
  );
}

class SignatureCaptureDialog extends StatefulWidget {
  const SignatureCaptureDialog({
    super.key,
    this.title = 'Receiver confirmation',
    this.message = 'Ask the receiver to sign below to confirm receipt.',
    this.confirmLabel = 'Confirm receipt',
    this.emptyError = 'Ask the receiver to sign before continuing.',
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String emptyError;

  @override
  State<SignatureCaptureDialog> createState() =>
      _SignatureCaptureDialogState();
}

class _SignatureCaptureDialogState extends State<SignatureCaptureDialog> {
  final _boundaryKey = GlobalKey();
  final List<List<Offset>> _strokes = [];
  String? _error;

  Future<void> _save() async {
    if (_strokes.isEmpty) {
      setState(() => _error = widget.emptyError);
      return;
    }

    try {
      final boundary =
          _boundaryKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 2);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) throw StateError('Could not encode the signature.');

      final signature =
          'data:image/png;base64,${base64Encode(byteData.buffer.asUint8List())}';
      if (signature.length > 1900000) {
        throw StateError('Signature image is too large. Please sign again.');
      }
      if (mounted) Navigator.of(context).pop(signature);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dialogWidth = size.width - 32;
    final dialogHeight = size.height - 48;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 720, maxHeight: dialogHeight),
        child: SizedBox(
          width: dialogWidth > 720 ? 720 : dialogWidth,
          height: dialogHeight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(widget.message),
                const SizedBox(height: 12),
                Expanded(
                  child: RepaintBoundary(
                    key: _boundaryKey,
                    child: Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Colors.black26),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (details) => setState(() {
                          _error = null;
                          _strokes.add([details.localPosition]);
                        }),
                        onPanUpdate: (details) => setState(
                          () => _strokes.last.add(details.localPosition),
                        ),
                        child: CustomPaint(
                          painter: _SignaturePainter(_strokes),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => setState(() {
                        _strokes.clear();
                        _error = null;
                      }),
                      child: const Text('Clear'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: _save,
                      child: Text(widget.confirmLabel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SignaturePainter extends CustomPainter {
  const _SignaturePainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawPoints(ui.PointMode.points, stroke, paint);
        continue;
      }
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
