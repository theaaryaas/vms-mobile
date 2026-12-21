import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import 'github_releases_client.dart';
import 'release_config.dart';
import 'semver.dart';
import 'update_logic.dart';
import 'update_models.dart';

const kMinMsixBytes = 1024 * 1024;
const kMaxApplyLogBytes = 10 * 1024;

/// True when [file] looks like a zip/MSIX (PK magic) and is large enough.
bool isMsixFile(File file, {int minBytes = kMinMsixBytes}) {
  if (!file.existsSync()) return false;
  if (file.lengthSync() < minBytes) return false;
  RandomAccessFile? raf;
  try {
    raf = file.openSync();
    final magic = raf.readSync(2);
    return magic.length == 2 && magic[0] == 0x50 && magic[1] == 0x4B;
  } catch (_) {
    return false;
  } finally {
    try {
      raf?.closeSync();
    } catch (_) {}
  }
}

bool isMsixMagic(Uint8List bytes) => bytes.length >= 2 && bytes[0] == 0x50 && bytes[1] == 0x4B;

class UpdateService {
  UpdateService({GithubReleasesClient? client, Directory? root})
      : _client = client ?? GithubReleasesClient(),
        _ownsClient = client == null,
        _rootOverride = root;

  final GithubReleasesClient _client;
  final bool _ownsClient;
  final Directory? _rootOverride;

  Directory get root {
    if (_rootOverride != null) return _rootOverride;
    final local = Platform.environment['LOCALAPPDATA'];
    final base = (local != null && local.isNotEmpty) ? local : Directory.systemTemp.path;
    return Directory(p.join(base, 'BitVivid', 'VMS'));
  }

  Directory get backupsDir => Directory(p.join(root.path, 'backups'));
  Directory get stagingDir => Directory(p.join(root.path, 'staging'));
  Directory get packagesDir => Directory(p.join(root.path, 'packages'));
  File get applyErrorFile => File(p.join(root.path, 'apply.error'));
  static const helperExeName = 'bitvivid_update_svc.exe';

  File get helperExe => File(p.join(root.path, helperExeName));

  File get packagedHelperExe =>
      File(p.join(File(Platform.resolvedExecutable).parent.path, helperExeName));

  File get applyLogFile => File(p.join(root.path, 'apply.log'));
  File get applyCmdFile => File(p.join(root.path, 'apply.cmd'));
  File get applyJobFile => File(p.join(root.path, 'pending-apply.txt'));

  static const applyTaskName = 'BitVividVmsApply';
  static const legacyDaemonTaskName = 'BitVividUpdateService';
  static const neutralizedApplyCmd = '@echo off\r\nexit /b 0\r\n';

  Future<List<GithubRelease>> fetchReleases({required String repo, required String pat}) {
    return _client.listReleases(repo: repo, pat: pat);
  }

  String? readApplyError() {
    if (!applyErrorFile.existsSync()) return null;
    try {
      final text = applyErrorFile.readAsStringSync().trim();
      if (text.isEmpty) return null;
      return text;
    } catch (_) {
      return null;
    }
  }

  void clearApplyError() {
    try {
      if (applyErrorFile.existsSync()) applyErrorFile.deleteSync();
    } catch (_) {}
  }

  Future<File> downloadAndStage({
    required String repo,
    required String pat,
    required GithubRelease release,
    required GithubReleaseAsset asset,
    required void Function(double progress) onProgress,
  }) async {
    final staging = Directory(p.join(stagingDir.path, _safe(release.versionLabel)));
    if (staging.existsSync()) {
      staging.deleteSync(recursive: true);
    }
    staging.createSync(recursive: true);
    final dest = File(p.join(staging.path, ReleaseConfig.windowsAssetName));
    final sink = dest.openWrite();
    try {
      await _client.downloadAsset(
        repo: repo,
        pat: pat,
        asset: asset,
        onBytes: (chunk, received, total) {
          sink.add(chunk);
          if (total != null && total > 0) {
            onProgress((received / total).clamp(0.0, 1.0));
          }
        },
      );
      await sink.flush();
      await sink.close();
      onProgress(1);
      _assertMsix(dest, expectedSize: asset.size);
      return dest;
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      if (dest.existsSync()) {
        try {
          dest.deleteSync();
        } catch (_) {}
      }
      rethrow;
    }
  }

  void _assertMsix(File dest, {int expectedSize = 0}) {
    final length = dest.existsSync() ? dest.lengthSync() : 0;
    if (!isMsixFile(dest)) {
      throw GithubReleasesException(
        'Downloaded file is not a Windows MSIX (${length} bytes). '
        'The GitHub token must be able to read release assets.',
      );
    }
    if (expectedSize > 0 && length < expectedSize) {
      throw GithubReleasesException(
        'MSIX download was truncated ($length of $expectedSize bytes). Try again.',
      );
    }
  }

  File packageFile(String version) => File(p.join(packagesDir.path, '${_safe(version)}.msix'));

  File? locatePackageMsix(String version, {int minBytes = kMinMsixBytes}) {
    final exact = packageFile(version);
    if (isMsixFile(exact, minBytes: minBytes)) return exact;
    final staged = File(p.join(stagingDir.path, _safe(version), ReleaseConfig.windowsAssetName));
    if (isMsixFile(staged, minBytes: minBytes)) return staged;
    final packagedDir = File(p.join(packagesDir.path, _safe(version), ReleaseConfig.windowsAssetName));
    if (isMsixFile(packagedDir, minBytes: minBytes)) return packagedDir;
    return null;
  }

  List<({String version, File file})> listCachedMsix({int minBytes = kMinMsixBytes}) {
    final out = <({String version, File file})>[];
    void addDir(Directory dir) {
      if (!dir.existsSync()) return;
      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.toLowerCase().endsWith('.msix')) {
          final version = p.basenameWithoutExtension(entity.path);
          if (isMsixFile(entity, minBytes: minBytes)) {
            out.add((version: version, file: entity));
          }
        } else if (entity is Directory) {
          final named = File(p.join(entity.path, ReleaseConfig.windowsAssetName));
          if (isMsixFile(named, minBytes: minBytes)) {
            out.add((version: p.basename(entity.path), file: named));
          }
        }
      }
    }

    addDir(packagesDir);
    addDir(stagingDir);
    return out;
  }

  ({String version, File file})? newestCachedMsixOlderThan(String version, {int minBytes = kMinMsixBytes}) {
    final current = SemVer.tryParse(version);
    if (current == null) return null;
    ({String version, File file})? best;
    SemVer? bestVer;
    for (final item in listCachedMsix(minBytes: minBytes)) {
      final parsed = SemVer.tryParse(item.version);
      if (parsed == null || parsed.compareTo(current) >= 0) continue;
      if (bestVer == null || parsed.compareTo(bestVer) > 0) {
        best = item;
        bestVer = parsed;
      }
    }
    return best;
  }

  String writeRollbackBackup({required String previousVersion, required File source}) {
    backupsDir.createSync(recursive: true);
    final backupDir = Directory(p.join(backupsDir.path, _safe(previousVersion)));
    backupDir.createSync(recursive: true);
    final backupFile = File(p.join(backupDir.path, ReleaseConfig.windowsAssetName));
    if (p.normalize(source.absolute.path).toLowerCase() !=
        p.normalize(backupFile.absolute.path).toLowerCase()) {
      source.copySync(backupFile.path);
    }
    File(p.join(backupDir.path, 'backup.json')).writeAsStringSync(
      jsonEncode({
        'version': previousVersion,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      }),
    );
    return backupFile.path;
  }

  RollbackSnapshot? recoverRollbackSnapshot({
    required String currentVersion,
    RollbackSnapshot? existing,
    int minBytes = kMinMsixBytes,
  }) {
    if (existing != null && existing.hasPrevious && backupExists(existing.backupPath)) {
      return existing;
    }
    final prev = newestCachedMsixOlderThan(currentVersion, minBytes: minBytes);
    if (prev == null) return existing;
    final backupPath = writeRollbackBackup(previousVersion: prev.version, source: prev.file);
    return RollbackSnapshot(
      previousVersion: prev.version,
      currentVersion: currentVersion,
      installedAt: DateTime.now().toUtc(),
      backupPath: backupPath,
    );
  }

  void ensureCurrentPackageStored(String currentVersion, {int minBytes = kMinMsixBytes}) {
    final dest = packageFile(currentVersion);
    if (isMsixFile(dest, minBytes: minBytes)) return;
    final found = locatePackageMsix(currentVersion, minBytes: minBytes);
    if (found == null) return;
    packagesDir.createSync(recursive: true);
    if (p.normalize(found.absolute.path).toLowerCase() == p.normalize(dest.absolute.path).toLowerCase()) {
      return;
    }
    found.copySync(dest.path);
  }

  Future<RollbackSnapshot> startApplyHelper({
    required String currentVersion,
    required String newVersion,
    required File package,
  }) async {
    packagesDir.createSync(recursive: true);
    var previousVersion = currentVersion;
    File? previousMsix = locatePackageMsix(currentVersion);
    if (previousMsix == null) {
      final older = newestCachedMsixOlderThan(newVersion);
      if (older != null) {
        previousVersion = older.version;
        previousMsix = older.file;
      }
    }
    var backupPath = '';
    if (previousMsix != null) {
      backupPath = writeRollbackBackup(previousVersion: previousVersion, source: previousMsix);
    }
    final stored = packageFile(newVersion);
    package.copySync(stored.path);
    _assertMsix(stored, expectedSize: package.lengthSync());
    final currentPkg = packageFile(currentVersion);
    if (currentPkg.existsSync() &&
        p.normalize(currentPkg.path).toLowerCase() != p.normalize(stored.path).toLowerCase()) {
      try {
        currentPkg.deleteSync();
      } catch (_) {}
    }
    _deleteTree(stagingDir);
    await _launchApplyHelper(waitPid: pid, packagePath: stored.path);
    return RollbackSnapshot(
      previousVersion: previousVersion,
      currentVersion: newVersion,
      installedAt: DateTime.now().toUtc(),
      backupPath: backupPath,
    );
  }

  Future<void> startRollbackHelper({required RollbackSnapshot snap}) async {
    await _launchApplyHelper(waitPid: pid, packagePath: snap.backupPath);
  }

  Future<void> ensureHelperInstalled() async {
    if (!Platform.isWindows) return;
    try {
      await neutralizeStaleApply();
      await _ensureHelperCopied();
    } catch (e) {
      _appendLog('ensureHelperInstalled failed: $e');
    }
  }

  /// Stop leftover Task Scheduler / job files from reinstalling the same build.
  Future<void> neutralizeStaleApply() async {
    root.createSync(recursive: true);
    try {
      if (applyJobFile.existsSync()) {
        applyJobFile.deleteSync();
        _appendLog('cleared leftover pending-apply.txt');
      }
    } catch (e) {
      _appendLog('could not delete pending-apply.txt: $e');
    }
    try {
      await applyCmdFile.writeAsString(neutralizedApplyCmd, flush: true);
    } catch (e) {
      _appendLog('could not neutralize apply.cmd: $e');
    }
    clearApplyError();
    if (!Platform.isWindows) return;
    await _runSchtasks(['/Delete', '/TN', applyTaskName, '/F'], throwOnError: false);
    await _runSchtasks(['/Delete', '/TN', legacyDaemonTaskName, '/F'], throwOnError: false);
  }

  Future<void> _ensureHelperCopied() async {
    final src = packagedHelperExe;
    if (!src.existsSync()) {
      throw GithubReleasesException(
        'BitVivid Update Service ($helperExeName) is missing from this build.',
      );
    }
    root.createSync(recursive: true);
    src.copySync(helperExe.path);
    _appendLog('copied helper ${src.path} -> ${helperExe.path} (${helperExe.lengthSync()} bytes)');
  }

  Future<void> _launchApplyHelper({required int waitPid, required String packagePath}) async {
    await _ensureHelperCopied();
    await applyJobFile.writeAsString('$waitPid\n$packagePath\n', flush: true);
    await applyCmdFile.writeAsString(
      '@echo off\r\n'
      '"${helperExe.path}" --apply --job "${applyJobFile.path}"\r\n',
      flush: true,
    );
    clearApplyError();
    _appendLog('starting apply task waitPid=$waitPid package=$packagePath');
    // ONLOGON / HIGHEST require admin and fail with schtasks 1 (Access is denied).
    // A one-shot LIMITED task can be created as the logged-in user, then /Run now.
    // Task Scheduler starts the helper outside the MSIX process job so it survives quit.
    final startAt = _schtasksOnceTime(DateTime.now());
    await _runSchtasks([
      '/Create',
      '/TN',
      applyTaskName,
      '/F',
      '/SC',
      'ONCE',
      '/ST',
      startAt,
      '/RL',
      'LIMITED',
      '/TR',
      applyCmdFile.path,
    ]);
    await _runSchtasks(['/Run', '/TN', applyTaskName]);
    // Drop the task definition immediately so ONCE/ONLOGON cannot fire again.
    // /Delete does not kill the instance that /Run already started.
    await _runSchtasks(['/Delete', '/TN', applyTaskName, '/F'], throwOnError: false);
    _appendLog('apply task started');
  }

  /// Clock time for `schtasks /SC ONCE /ST`. `/Run` starts the task immediately;
  /// the stamp only has to be a valid create argument for today.
  static String schtasksOnceTime(DateTime now, {Duration offset = const Duration(minutes: 2)}) {
    return _schtasksOnceTime(now, offset: offset);
  }

  static String _schtasksOnceTime(DateTime now, {Duration offset = const Duration(minutes: 2)}) {
    var when = now.add(offset);
    if (when.day != now.day) {
      when = DateTime(now.year, now.month, now.day, 23, 59);
    }
    final hh = when.hour.toString().padLeft(2, '0');
    final mm = when.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  static const _schtasksExe = r'C:\Windows\System32\schtasks.exe';

  Future<void> _runSchtasks(List<String> args, {bool throwOnError = true}) async {
    final result = await Process.run(_schtasksExe, args, runInShell: false);
    final out = '${result.stdout}${result.stderr}'.trim();
    _appendLog('schtasks ${args.join(' ')} => ${result.exitCode}${out.isEmpty ? '' : '\n$out'}');
    if (throwOnError && result.exitCode != 0) {
      throw GithubReleasesException(
        'Could not start BitVivid Update Service (schtasks ${result.exitCode}). '
        'See ${applyLogFile.path}',
      );
    }
  }

  /// Wipe download staging and old MSIX copies. Keeps [keepPackageVersion] so the
  /// next update can seed the 15-day rollback backup.
  void cleanupInstallCache({String keepPackageVersion = ''}) {
    _deleteTree(stagingDir);
    final keepName = keepPackageVersion.trim().isEmpty
        ? ''
        : '${_safe(keepPackageVersion)}.msix'.toLowerCase();
    if (packagesDir.existsSync()) {
      for (final entity in packagesDir.listSync()) {
        final keepFile = keepName.isNotEmpty &&
            entity is File &&
            p.basename(entity.path).toLowerCase() == keepName;
        if (keepFile) continue;
        try {
          if (entity is Directory) {
            entity.deleteSync(recursive: true);
          } else {
            entity.deleteSync();
          }
        } catch (_) {}
      }
    }
    trimApplyLog();
    _appendLog(
      keepName.isEmpty
          ? 'cleaned staging and packages'
          : 'cleaned staging; packages keep $keepName',
    );
  }

  void trimApplyLog() {
    try {
      if (!applyLogFile.existsSync()) return;
      final bytes = applyLogFile.readAsBytesSync();
      if (bytes.length <= kMaxApplyLogBytes) return;
      var start = bytes.length - kMaxApplyLogBytes;
      while (start < bytes.length && bytes[start] != 0x0A) {
        start++;
      }
      if (start < bytes.length) start++;
      applyLogFile.writeAsBytesSync(
        start < bytes.length ? bytes.sublist(start) : const <int>[],
        flush: true,
      );
    } catch (_) {}
  }

  void _deleteTree(Directory dir) {
    if (!dir.existsSync()) return;
    try {
      dir.deleteSync(recursive: true);
    } catch (_) {}
  }

  void _appendLog(String message) {
    try {
      root.createSync(recursive: true);
      applyLogFile.writeAsStringSync(
        '${DateTime.now().toIso8601String()} $message\n',
        mode: FileMode.append,
        flush: true,
      );
      trimApplyLog();
    } catch (_) {}
  }

  Future<void> gcExpiredBackups(DateTime now) async {
    final expired = backupsExpired(await listBackups(), now);
    for (final b in expired) {
      final dir = Directory(b.path);
      if (dir.existsSync()) {
        try {
          dir.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  Future<List<BackupMeta>> listBackups() async {
    if (!backupsDir.existsSync()) return const [];
    final out = <BackupMeta>[];
    for (final entity in backupsDir.listSync()) {
      if (entity is! Directory) continue;
      final metaFile = File(p.join(entity.path, 'backup.json'));
      DateTime? created;
      var version = p.basename(entity.path);
      if (metaFile.existsSync()) {
        try {
          final json = jsonDecode(metaFile.readAsStringSync());
          if (json is Map) {
            version = (json['version'] as String?)?.trim().isNotEmpty == true
                ? json['version'] as String
                : version;
            created = DateTime.tryParse(json['createdAt'] as String? ?? '');
          }
        } catch (_) {}
      }
      created ??= entity.statSync().modified.toUtc();
      out.add(BackupMeta(version: version, createdAt: created, path: entity.path));
    }
    return out;
  }

  bool backupExists(String path) {
    if (path.isEmpty) return false;
    final file = File(path);
    if (file.existsSync()) return true;
    final dir = Directory(path);
    if (!dir.existsSync()) return false;
    try {
      return dir.listSync().any((e) => e.path.toLowerCase().endsWith('.msix'));
    } catch (_) {
      return false;
    }
  }

  static String _safe(String version) {
    return version.replaceAll(RegExp(r'[^\w.\-]+'), '_');
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}
