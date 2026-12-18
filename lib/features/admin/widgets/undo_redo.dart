import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'admin_data_table.dart';

/// One saved edit: [undo] reverts it through the API, [redo] re-applies it.
/// Closures may update captured state (e.g. a recreated row's new id).
class UndoEntry {
  UndoEntry(this.label, {required this.undo, required this.redo});

  final String label;
  final Future<void> Function() undo;
  final Future<void> Function() redo;
}

/// History of saved admin edits with undo / redo (capped at [limit]).
class UndoRedoController extends ChangeNotifier {
  UndoRedoController({this.limit = 100});

  final int limit;
  final List<UndoEntry> _undo = [];
  final List<UndoEntry> _redo = [];
  bool _busy = false;

  /// Bumped after every undo/redo so screens can reload their data.
  final ValueNotifier<int> applied = ValueNotifier(0);

  bool get busy => _busy;
  bool get canUndo => _undo.isNotEmpty && !_busy;
  bool get canRedo => _redo.isNotEmpty && !_busy;
  String? get undoLabel => _undo.isEmpty ? null : _undo.last.label;
  String? get redoLabel => _redo.isEmpty ? null : _redo.last.label;

  /// Records a new edit (already saved) and clears the redo stack.
  void push(UndoEntry entry) {
    _undo.add(entry);
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
    notifyListeners();
  }

  /// Returns the undone label, or null when there was nothing to undo.
  Future<String?> undo() => _step(_undo, _redo, (e) => e.undo());

  Future<String?> redo() => _step(_redo, _undo, (e) => e.redo());

  Future<String?> _step(List<UndoEntry> from, List<UndoEntry> to, Future<void> Function(UndoEntry) run) async {
    if (from.isEmpty || _busy) return null;
    final entry = from.removeLast();
    _busy = true;
    notifyListeners();
    try {
      await run(entry);
      to.add(entry);
      return entry.label;
    } catch (_) {
      // Put it back so the user can retry.
      from.add(entry);
      rethrow;
    } finally {
      _busy = false;
      applied.value++;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    applied.dispose();
    super.dispose();
  }
}

/// Runs undo (or redo) and shows "Undone: …" with the opposite action.
Future<void> runUndoRedo(BuildContext context, UndoRedoController c, {required bool redo}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final label = redo ? await c.redo() : await c.undo();
    if (label == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${redo ? 'Redone' : 'Undone'}: $label'),
          action: SnackBarAction(
            label: redo ? 'Undo' : 'Redo',
            onPressed: () {
              if (context.mounted) runUndoRedo(context, c, redo: !redo);
            },
          ),
        ),
      );
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text('Could not ${redo ? 'redo' : 'undo'}: ${adminError(e)}')));
  }
}

/// Undo / redo app-bar buttons.
class UndoRedoButtons extends StatelessWidget {
  const UndoRedoButtons({super.key, required this.controller});

  final UndoRedoController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: controller.undoLabel == null ? 'Undo' : 'Undo: ${controller.undoLabel}',
            onPressed: controller.canUndo ? () => runUndoRedo(context, controller, redo: false) : null,
            icon: const Icon(LucideIcons.undo2),
          ),
          IconButton(
            tooltip: controller.redoLabel == null ? 'Redo' : 'Redo: ${controller.redoLabel}',
            onPressed: controller.canRedo ? () => runUndoRedo(context, controller, redo: true) : null,
            icon: const Icon(LucideIcons.redo2),
          ),
        ],
      ),
    );
  }
}

class _UndoIntent extends Intent {
  const _UndoIntent();
}

class _RedoIntent extends Intent {
  const _RedoIntent();
}

bool _textFieldFocused() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return false;
  return ctx.widget is EditableText || ctx.findAncestorWidgetOfExactType<EditableText>() != null;
}

/// Ctrl/Cmd+Z undo; Ctrl/Cmd+Shift+Z and Ctrl+Y redo. Ignored while a text
/// field has focus (it keeps its own text undo).
class UndoRedoShortcuts extends StatelessWidget {
  const UndoRedoShortcuts({super.key, required this.controller, required this.child});

  final UndoRedoController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.keyZ, control: true): _UndoIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true): _UndoIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true): _RedoIntent(),
        SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true): _RedoIntent(),
        SingleActivator(LogicalKeyboardKey.keyY, control: true): _RedoIntent(),
      },
      child: Actions(
        actions: {
          _UndoIntent: CallbackAction<_UndoIntent>(
            onInvoke: (_) {
              if (!_textFieldFocused() && controller.canUndo) runUndoRedo(context, controller, redo: false);
              return null;
            },
          ),
          _RedoIntent: CallbackAction<_RedoIntent>(
            onInvoke: (_) {
              if (!_textFieldFocused() && controller.canRedo) runUndoRedo(context, controller, redo: true);
              return null;
            },
          ),
        },
        child: Focus(autofocus: true, child: child),
      ),
    );
  }
}
