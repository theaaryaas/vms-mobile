import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import 'settings_widgets.dart';

class SettingsUpdatesTab extends StatelessWidget {
  const SettingsUpdatesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final pending = s.pendingUpdate;
    final last = s.lastUpdateCheckAt;
    final lastLabel = last == null ? 'Never' : DateFormat('yyyy-MM-dd HH:mm').format(last.toLocal());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Current build', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text('Version ${s.appVersion}  ·  build ${s.appBuildNumber}', style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 6),
              Text(
                'Channel: ${s.updateChannel.name}  ·  Last checked: $lastLabel',
                style: TextStyle(color: Midnight.muted, fontSize: 12),
              ),
              if (s.githubStatus.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(s.githubStatus, style: TextStyle(color: Midnight.muted, fontSize: 12)),
              ],
              const SizedBox(height: 8),
              Text(
                'Install log: ${s.updateService.applyLogFile.path}',
                style: TextStyle(color: Midnight.muted, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SettingsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Automatic checks', style: TextStyle(fontWeight: FontWeight.w700)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Check for updates periodically', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: Text(
                  'When enabled, the client checks GitHub at startup and every 6 hours, then shows a toast with the changelog. Install never runs until you click Update.',
                  style: TextStyle(color: Midnight.muted, fontSize: 12),
                ),
                value: s.autoUpdateChecks,
                onChanged: s.setAutoUpdateChecks,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: s.updateChecking || s.updateDownloading ? null : () => s.checkForUpdates(userInitiated: true),
                  icon: s.updateChecking
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.refresh, size: 16),
                  label: const Text('Check now'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (pending != null)
          SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('Available update', style: TextStyle(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    SettingsStatusPill(label: pending.prerelease ? 'Beta' : 'Stable', ok: !pending.prerelease),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${pending.tagName}${pending.publishedAt == null ? '' : '  ·  ${DateFormat('yyyy-MM-dd').format(pending.publishedAt!.toLocal())}'}',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 180),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      pending.body.trim().isEmpty ? 'No changelog provided for this release.' : pending.body.trim(),
                      style: TextStyle(color: Midnight.muted, fontSize: 12, height: 1.4),
                    ),
                  ),
                ),
                if (s.updateDownloading) ...[
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: s.updateProgress <= 0 ? null : s.updateProgress),
                  const SizedBox(height: 8),
                  Text(
                    s.updateProgress >= 1 ? 'Closing to install update…' : 'Downloading update…',
                    style: TextStyle(color: Midnight.muted, fontSize: 12),
                  ),
                ],
                if (s.updateError.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(s.updateError, style: TextStyle(color: Midnight.error, fontSize: 12)),
                ] else if (!s.canInstallUpdates) ...[
                  const SizedBox(height: 8),
                  Text(
                    kReleaseMode
                        ? 'Installing updates is only supported on Windows.'
                        : 'Installing updates is available in release builds only. Check and changelog still work.',
                    style: TextStyle(color: Midnight.muted, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(onPressed: s.updateDownloading ? null : s.snoozePendingUpdate, child: const Text('Later')),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: s.updateDownloading || !s.canInstallUpdates ? null : s.applyPendingUpdate,
                        child: const Text('Update'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else
          SettingsCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Available update', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  s.lastUpdateCheckAt == null
                      ? 'Check now to look for a newer ${s.updateChannel.name} build.'
                      : s.githubStatus.startsWith('No ')
                          ? s.githubStatus
                          : 'You are on the latest ${s.updateChannel.name} build.',
                  style: TextStyle(color: Midnight.muted, fontSize: 12),
                ),
                if (s.updateError.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(s.updateError, style: TextStyle(color: Midnight.error, fontSize: 12)),
                ],
              ],
            ),
          ),
        const SizedBox(height: 16),
        SettingsCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Rollback', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              if (s.rollbackIsEligible) ...[
                Text(
                  'Roll back to ${s.rollbackSnapshot!.previousVersion}  ·  ${s.rollbackDaysRemaining} day${s.rollbackDaysRemaining == 1 ? '' : 's'} left',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  'Keeps the previous install for 15 days after an update if the new build feels worse.',
                  style: TextStyle(color: Midnight.muted, fontSize: 12),
                ),
                if (s.updateError.isNotEmpty && pending == null) ...[
                  const SizedBox(height: 8),
                  Text(s.updateError, style: TextStyle(color: Midnight.error, fontSize: 12)),
                ],
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: OutlinedButton(
                    onPressed: s.updateDownloading || !s.canInstallUpdates ? null : s.rollbackUpdate,
                    child: const Text('Roll back'),
                  ),
                ),
              ] else
                Text('No rollback available.', style: TextStyle(color: Midnight.muted, fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }
}
