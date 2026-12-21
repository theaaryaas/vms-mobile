import 'release_config.dart';
import 'semver.dart';
import 'update_models.dart';

/// Latest eligible release for [channel]. Drafts are always ignored.
/// Stable: non-prerelease only. Beta: newest of any non-draft (pre or not).
GithubRelease? pickLatestForChannel(Iterable<GithubRelease> releases, UpdateChannel channel) {
  final eligible = <GithubRelease>[];
  for (final r in releases) {
    if (r.draft) continue;
    if (r.tagName.trim().isEmpty) continue;
    if (channel == UpdateChannel.stable && r.prerelease) continue;
    if (SemVer.tryParse(r.tagName) == null) continue;
    eligible.add(r);
  }
  if (eligible.isEmpty) return null;
  eligible.sort((a, b) {
    final sa = SemVer.tryParse(a.tagName)!;
    final sb = SemVer.tryParse(b.tagName)!;
    return sb.compareTo(sa);
  });
  return eligible.first;
}

/// Preferred Windows MSIX, then any .msix whose name contains "windows" or "bitvivid".
GithubReleaseAsset? pickWindowsAsset(GithubRelease release) {
  final packages = release.assets.where((a) => a.name.toLowerCase().endsWith('.msix')).toList();
  if (packages.isEmpty) return null;
  for (final a in packages) {
    if (a.name.toLowerCase() == ReleaseConfig.windowsAssetName.toLowerCase()) return a;
  }
  for (final a in packages) {
    final n = a.name.toLowerCase();
    if (n.contains('windows') || n.contains('bitvivid')) return a;
  }
  return packages.first;
}

/// True when [latest] is a newer build than [currentVersion] for [channel].
/// A lower version is never treated as an update (no auto-downgrade).
bool shouldOfferUpdate({
  required GithubRelease? latest,
  required String currentVersion,
  required UpdateChannel channel,
}) {
  if (latest == null) return false;
  if (channel == UpdateChannel.stable && latest.prerelease) return false;
  return isNewerThan(latest.tagName, currentVersion);
}

bool rollbackEligible(
  RollbackSnapshot? snap,
  DateTime now, {
  bool backupExists = false,
  Duration window = kRollbackWindow,
}) {
  if (snap == null || !snap.hasPrevious || !backupExists) return false;
  return now.difference(snap.installedAt) < window;
}

int rollbackDaysLeft(
  RollbackSnapshot snap,
  DateTime now, {
  int windowDays = kRollbackWindowDays,
}) {
  final elapsed = now.difference(snap.installedAt).inDays;
  final left = windowDays - elapsed;
  if (left < 0) return 0;
  if (left > windowDays) return windowDays;
  return left;
}

List<BackupMeta> backupsExpired(
  Iterable<BackupMeta> all,
  DateTime now, {
  Duration window = kRollbackWindow,
}) {
  return [
    for (final b in all)
      if (!now.difference(b.createdAt).isNegative && now.difference(b.createdAt) >= window) b,
  ];
}

String changelogPreview(String body, {int maxLines = 8}) {
  final lines = body.split('\n').map((l) => l.trimRight()).where((l) => l.trim().isNotEmpty);
  return lines.take(maxLines).join('\n');
}
