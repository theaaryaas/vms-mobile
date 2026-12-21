import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../update/update_logic.dart';

class UpdateToastOverlay extends StatelessWidget {
  const UpdateToastOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final release = s.pendingUpdate;
    if (!s.showUpdateToast || release == null) return const SizedBox.shrink();
    final preview = changelogPreview(release.body);
    return Positioned(
      right: 20,
      bottom: 20,
      child: Material(
        color: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Midnight.card,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Midnight.line),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Update available · ${release.tagName}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: release.prerelease ? Midnight.cardHighest : Midnight.successContainer,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        release.prerelease ? 'Beta' : 'Stable',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: release.prerelease ? Midnight.muted : Midnight.onSuccessContainer,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  preview.isEmpty ? 'A new BitVivid VMS build is ready.' : preview,
                  maxLines: 8,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Midnight.muted, fontSize: 12, height: 1.35),
                ),
                if (s.updateDownloading) ...[
                  const SizedBox(height: 10),
                  LinearProgressIndicator(value: s.updateProgress <= 0 ? null : s.updateProgress),
                  const SizedBox(height: 8),
                  Text(
                    s.updateProgress >= 1 ? 'Closing to install update…' : 'Downloading update…',
                    style: TextStyle(color: Midnight.muted, fontSize: 11),
                  ),
                ],
                if (s.updateError.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(s.updateError, style: TextStyle(color: Midnight.error, fontSize: 11)),
                ],
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: s.updateDownloading ? null : s.snoozePendingUpdate, child: const Text('Later')),
                    const SizedBox(width: 4),
                    OutlinedButton(
                      onPressed: s.updateDownloading ? null : s.openUpdatesSettings,
                      child: const Text('View notes'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: s.updateDownloading || !s.canInstallUpdates ? null : s.applyPendingUpdate,
                      child: const Text('Update'),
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
