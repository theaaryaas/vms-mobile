import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';

/// Returns true if navigation may continue.
Future<bool> confirmLeaveThemePreview(BuildContext context) async {
  final s = context.read<AppState>();
  if (!s.isThemePreviewing) return true;
  final choice = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      title: const Text('Apply the previewed theme?'),
      content: const Text('You have an unsaved colour theme preview.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: const Text('Discard')),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'apply'), child: const Text('Apply')),
      ],
    ),
  );
  if (!context.mounted) return false;
  if (choice == 'apply') {
    s.applyThemePreview();
    return true;
  }
  if (choice == 'discard') {
    s.discardThemePreview();
    return true;
  }
  return false;
}
