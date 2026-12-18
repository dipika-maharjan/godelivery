import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../data/admin_places_repository.dart';
import '../../../models/admin_places.dart';
import '../widgets/admin_data_table.dart';
import '../widgets/admin_files.dart';

const _xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// App-bar menu: export CSV / Excel / PDF, template, import.
class PlacesImportExportButton extends ConsumerWidget {
  const PlacesImportExportButton({super.key, required this.canImport, required this.onImported});

  final bool canImport;
  final VoidCallback onImported;

  Future<String?> _pickSheet(BuildContext context, String format) {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Export ${format.toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            for (final (sheet, label) in const [('places', 'Places'), ('landmarks', 'Landmarks'), ('centers', 'Rate centres')])
              ListTile(title: Text(label), onTap: () => Navigator.pop(context, sheet)),
          ],
        ),
      ),
    );
  }

  Future<void> _export(BuildContext context, WidgetRef ref, String format) async {
    final repo = ref.read(adminPlacesRepositoryProvider);
    final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
    if (format == 'xlsx') {
      await downloadAndShare(context, () => repo.export(format: 'xlsx'), 'locations-$stamp.xlsx', mimeType: _xlsxMime);
      return;
    }
    final sheet = await _pickSheet(context, format);
    if (sheet == null || !context.mounted) return;
    if (format == 'pdf') {
      openPdf(
        context,
        title: 'Location list ($sheet)',
        fileName: '$sheet-$stamp.pdf',
        load: () => repo.export(format: 'pdf', sheet: sheet),
      );
    } else {
      await downloadAndShare(
        context,
        () => repo.export(format: 'csv', sheet: sheet),
        '$sheet-$stamp.csv',
        mimeType: 'text/csv',
      );
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['csv', 'xlsx'], withData: true);
    final file = picked?.files.firstOrNull;
    if (file == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(SnackBar(content: Text('Importing ${file.name}…')));
    try {
      final result = await ref
          .read(adminPlacesRepositoryProvider)
          .import(filename: file.name, bytes: file.bytes, path: file.bytes == null ? file.path : null);
      onImported();
      if (!context.mounted) return;
      messenger.hideCurrentSnackBar();
      await showDialog<void>(
        context: context,
        builder: (_) => _ImportResultDialog(result: result),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(adminError(e))));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PopupMenuButton<String>(
      tooltip: 'Import / export',
      icon: const Icon(LucideIcons.arrowDownUp),
      onSelected: (v) => switch (v) {
        'csv' || 'xlsx' || 'pdf' => _export(context, ref, v),
        'template' => downloadAndShare(
          context,
          () => ref.read(adminPlacesRepositoryProvider).importTemplate(),
          'locations-import-template.xlsx',
          mimeType: _xlsxMime,
        ),
        'import' => _import(context, ref),
        _ => null,
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'csv',
          child: ListTile(leading: Icon(LucideIcons.fileText), title: Text('Export CSV')),
        ),
        const PopupMenuItem(
          value: 'xlsx',
          child: ListTile(leading: Icon(LucideIcons.fileSpreadsheet), title: Text('Export Excel (all sheets)')),
        ),
        const PopupMenuItem(
          value: 'pdf',
          child: ListTile(leading: Icon(LucideIcons.printer), title: Text('Print / PDF')),
        ),
        if (canImport) ...[
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'template',
            child: ListTile(leading: Icon(LucideIcons.download), title: Text('Import template')),
          ),
          const PopupMenuItem(
            value: 'import',
            child: ListTile(leading: Icon(LucideIcons.upload), title: Text('Import CSV / Excel…')),
          ),
        ],
      ],
    );
  }
}

class _ImportResultDialog extends StatelessWidget {
  const _ImportResultDialog({required this.result});

  final AdminPlacesImportResult result;

  @override
  Widget build(BuildContext context) {
    final r = result;
    return AlertDialog(
      title: Text(r.errors.isEmpty ? 'Import complete' : 'Imported with ${r.errors.length} error(s)'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Places: ${r.nodesCreated} new, ${r.nodesUpdated} updated'),
              Text('Landmarks: ${r.landmarksCreated} new, ${r.landmarksUpdated} updated'),
              Text('Rate centres: ${r.centersCreated} new'),
              if (r.errors.isNotEmpty) ...[
                const SizedBox(height: 12),
                const Text('Errors', style: TextStyle(fontWeight: FontWeight.w700)),
                for (final e in r.errors)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('• $e', style: const TextStyle(fontSize: 12.5, color: AppColors.danger)),
                  ),
              ],
              const SizedBox(height: 8),
              Text(
                'Import merges only; nothing was deleted. It is not undoable.',
                style: TextStyle(fontSize: 11.5, color: context.colors.textMuted),
              ),
            ],
          ),
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
    );
  }
}
