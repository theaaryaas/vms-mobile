import 'dart:io';
import 'dart:typed_data';

import 'package:bitvivid_vms/update/release_config.dart';
import 'package:bitvivid_vms/update/semver.dart';
import 'package:bitvivid_vms/update/update_logic.dart';
import 'package:bitvivid_vms/update/update_models.dart';
import 'package:bitvivid_vms/update/update_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

GithubRelease rel({
  required String tag,
  bool draft = false,
  bool pre = false,
  List<GithubReleaseAsset> assets = const [],
  String body = '',
}) {
  return GithubRelease(
    tagName: tag,
    name: tag,
    body: body,
    draft: draft,
    prerelease: pre,
    publishedAt: DateTime.utc(2026, 12, 1),
    assets: assets,
  );
}

GithubReleaseAsset msix(String name) => GithubReleaseAsset(
      id: 1,
      name: name,
      apiUrl: 'https://api.github.com/assets/1',
      browserDownloadUrl: 'https://example/a.msix',
      size: 10,
    );

void main() {
  group('semver', () {
    test('parses v-prefix and prerelease', () {
      final a = SemVer.tryParse('v0.2.0-beta.1');
      expect(a, isNotNull);
      expect(a!.major, 0);
      expect(a.minor, 2);
      expect(a.patch, 0);
      expect(a.prerelease, ['beta', '1']);
    });

    test('orders releases above matching prerelease', () {
      final stable = SemVer.tryParse('0.2.0')!;
      final beta = SemVer.tryParse('0.2.0-beta.1')!;
      expect(stable.compareTo(beta), greaterThan(0));
      expect(isNewerThan('v0.2.0', '0.2.0-beta.1'), isTrue);
    });

    test('orders beta.2 above beta.1', () {
      expect(isNewerThan('v0.2.0-beta.2', '0.2.0-beta.1'), isTrue);
      expect(isNewerThan('v0.2.0-beta.1', '0.2.0-beta.2'), isFalse);
    });

    test('0.2.0 is newer than 0.1.9', () {
      expect(isNewerThan('v0.2.0', '0.1.9'), isTrue);
    });

    test('parses four-part MSIX tags with beta suffix', () {
      final a = SemVer.tryParse('v1.0.0.2-beta.1');
      expect(a, isNotNull);
      expect(a!.major, 1);
      expect(a.minor, 0);
      expect(a.patch, 0);
      expect(a.build, 2);
      expect(a.prerelease, ['beta', '1']);
    });

    test('four-part build orders after patch', () {
      expect(isNewerThan('v1.0.0.2', '1.0.0.1'), isTrue);
      expect(isNewerThan('v1.0.0.2-beta.1', '1.0.0.1'), isTrue);
      expect(isNewerThan('v1.0.0.2', '1.0.0.2-beta.1'), isTrue);
      expect(isNewerThan('v1.0.0.1', '1.0.0'), isTrue);
    });

    test('folds PackageInfo build into a four-part identity', () {
      expect(versionWithBuild('1.0.0', '3'), '1.0.0.3');
      expect(versionWithBuild('1.0.0.3', '9'), '1.0.0.3');
      expect(versionWithBuild('1.0.0', ''), '1.0.0');
    });
  });

  group('channel filter', () {
    final catalog = [
      rel(tag: 'v0.3.0-beta.1', pre: true),
      rel(tag: 'v0.2.1'),
      rel(tag: 'v0.2.0'),
      rel(tag: 'v0.4.0', draft: true),
      rel(tag: 'not-a-version', pre: true),
    ];

    test('stable ignores drafts and prereleases', () {
      final latest = pickLatestForChannel(catalog, UpdateChannel.stable);
      expect(latest?.tagName, 'v0.2.1');
    });

    test('beta picks newest non-draft including prerelease', () {
      final latest = pickLatestForChannel(catalog, UpdateChannel.beta);
      expect(latest?.tagName, 'v0.3.0-beta.1');
    });

    test('beta still prefers a newer stable than an older beta', () {
      final latest = pickLatestForChannel([
        rel(tag: 'v0.2.0-beta.9', pre: true),
        rel(tag: 'v0.3.0'),
      ], UpdateChannel.beta);
      expect(latest?.tagName, 'v0.3.0');
    });

    test('beta accepts four-part MSIX tags', () {
      final latest = pickLatestForChannel([
        rel(tag: 'v1.0.0.1'),
        rel(tag: 'v1.0.0.1-beta.1', pre: true),
        rel(tag: 'v1.0.0.2-beta.1', pre: true),
      ], UpdateChannel.beta);
      expect(latest?.tagName, 'v1.0.0.2-beta.1');
    });
  });

  group('downgrade guard', () {
    test('does not offer a lower stable when current is newer beta', () {
      final latest = rel(tag: 'v0.1.9');
      expect(
        shouldOfferUpdate(latest: latest, currentVersion: '0.2.0-beta.1', channel: UpdateChannel.stable),
        isFalse,
      );
    });

    test('offers a higher stable', () {
      final latest = rel(tag: 'v0.2.0');
      expect(
        shouldOfferUpdate(latest: latest, currentVersion: '0.1.0', channel: UpdateChannel.stable),
        isTrue,
      );
    });

    test('same version is not an update', () {
      final latest = rel(tag: 'v0.1.0');
      expect(
        shouldOfferUpdate(latest: latest, currentVersion: '0.1.0', channel: UpdateChannel.stable),
        isFalse,
      );
    });

    test('does not offer an older four-part tag than the running MSIX build', () {
      final latest = rel(tag: 'v1.0.0.2-beta.1', pre: true);
      expect(
        shouldOfferUpdate(
          latest: latest,
          currentVersion: versionWithBuild('1.0.0', '3'),
          channel: UpdateChannel.beta,
        ),
        isFalse,
      );
    });

    test('offers a newer four-part beta than the running MSIX build', () {
      final latest = rel(tag: 'v1.0.0.4-beta.1', pre: true);
      expect(
        shouldOfferUpdate(
          latest: latest,
          currentVersion: versionWithBuild('1.0.0', '3'),
          channel: UpdateChannel.beta,
        ),
        isTrue,
      );
    });
  });

  group('windows asset', () {
    test('prefers the canonical MSIX name', () {
      final release = rel(
        tag: 'v0.2.0',
        assets: [
          msix('notes.msix'),
          msix(ReleaseConfig.windowsAssetName),
          msix('bitvivid_vms-windows-arm64.msix'),
        ],
      );
      expect(pickWindowsAsset(release)?.name, ReleaseConfig.windowsAssetName);
    });

    test('falls back to an MSIX whose name contains bitvivid or windows', () {
      final release = rel(tag: 'v0.2.0', assets: [msix('client-windows.msix')]);
      expect(pickWindowsAsset(release)?.name, 'client-windows.msix');
    });
  });

  group('rollback window', () {
    final snap = RollbackSnapshot(
      previousVersion: '0.1.0',
      currentVersion: '0.2.0',
      installedAt: DateTime.utc(2026, 12, 1),
      backupPath: r'C:\backups\0.1.0',
    );

    test('eligible inside 15 days when backup exists', () {
      expect(
        rollbackEligible(snap, DateTime.utc(2026, 12, 10), backupExists: true),
        isTrue,
      );
      expect(rollbackDaysLeft(snap, DateTime.utc(2026, 12, 10)), 6);
    });

    test('not eligible at or after 15 days', () {
      expect(
        rollbackEligible(snap, DateTime.utc(2026, 12, 16), backupExists: true),
        isFalse,
      );
      expect(rollbackDaysLeft(snap, DateTime.utc(2026, 12, 16)), 0);
    });

    test('not eligible without backup files', () {
      expect(
        rollbackEligible(snap, DateTime.utc(2026, 12, 2), backupExists: false),
        isFalse,
      );
    });

    test('GC lists backups at or beyond 15 days', () {
      final all = [
        BackupMeta(version: '0.1.0', createdAt: DateTime.utc(2026, 11, 1), path: 'a'),
        BackupMeta(version: '0.1.1', createdAt: DateTime.utc(2026, 12, 5), path: 'b'),
      ];
      final gone = backupsExpired(all, DateTime.utc(2026, 12, 16));
      expect(gone.map((b) => b.version), ['0.1.0']);
    });
  });

  group('PAT resolution', () {
    test('settings token wins over packaged', () {
      expect(resolveGithubPat(settingsPat: ' user-pat ', packagedPat: 'packaged'), 'user-pat');
    });

    test('falls back to packaged when settings empty', () {
      expect(resolveGithubPat(settingsPat: '  ', packagedPat: 'packaged'), 'packaged');
    });

    test('empty when neither is set', () {
      expect(resolveGithubPat(settingsPat: '', packagedPat: ''), '');
    });

    test('falls back to asset when packaged empty', () {
      expect(
        resolveGithubPat(settingsPat: '', packagedPat: '', assetPat: ' asset-pat '),
        'asset-pat',
      );
    });

    test('packaged dart-define wins over asset', () {
      expect(
        resolveGithubPat(settingsPat: '', packagedPat: 'env-pat', assetPat: 'asset-pat'),
        'env-pat',
      );
    });
  });

  test('parses GitHub release JSON', () {
    final release = GithubRelease.fromJson({
      'tag_name': 'v0.2.0',
      'name': '0.2.0',
      'body': 'Fixes wall lag',
      'draft': false,
      'prerelease': false,
      'published_at': '2026-12-11T00:00:00Z',
      'assets': [
        {
          'id': 9,
          'name': ReleaseConfig.windowsAssetName,
          'url': 'https://api.github.com/assets/9',
          'browser_download_url': 'https://example/BitVividVMS.msix',
          'size': 42,
        },
      ],
    });
    expect(release.versionLabel, '0.2.0');
    expect(pickWindowsAsset(release)?.id, 9);
    expect(changelogPreview('# Title\n\nFixes wall lag\n\nMore'), contains('Fixes wall lag'));
  });

  group('msix validation', () {
    test('accepts PK magic and rejects tiny or html files', () {
      expect(isMsixMagic(Uint8List.fromList([0x50, 0x4B, 0x03, 0x04])), isTrue);
      expect(isMsixMagic(Uint8List.fromList([0x3C, 0x68])), isFalse);
      final dir = Directory.systemTemp.createTempSync('vms_msix');
      try {
        final ok = File('${dir.path}${Platform.pathSeparator}ok.msix');
        ok.writeAsBytesSync([0x50, 0x4B, 0x03, 0x04, 1, 2, 3, 4]);
        expect(isMsixFile(ok, minBytes: 4), isTrue);
        final html = File('${dir.path}${Platform.pathSeparator}bad.msix');
        html.writeAsStringSync('<html>not a package</html>');
        expect(isMsixFile(html, minBytes: 4), isFalse);
      } finally {
        dir.deleteSync(recursive: true);
      }
    });
  });

  test('schtasks once time stays on the same calendar day', () {
    expect(
      UpdateService.schtasksOnceTime(DateTime(2026, 12, 12, 3, 36)),
      '03:38',
    );
    expect(
      UpdateService.schtasksOnceTime(DateTime(2026, 12, 12, 23, 59)),
      '23:59',
    );
  });

  test('recoverRollbackSnapshot seeds backups from leftover staging', () {
    final dir = Directory.systemTemp.createTempSync('vms_rb');
    final svc = UpdateService(root: dir);
    try {
      final staged = File(p.join(svc.stagingDir.path, '1.0.0.12', ReleaseConfig.windowsAssetName));
      staged.parent.createSync(recursive: true);
      staged.writeAsBytesSync([0x50, 0x4B, 0x03, 0x04, 1, 2, 3, 4]);
      final snap = svc.recoverRollbackSnapshot(currentVersion: '1.0.0.13', minBytes: 4);
      expect(snap, isNotNull);
      expect(snap!.previousVersion, '1.0.0.12');
      expect(snap.hasPrevious, isTrue);
      expect(svc.backupExists(snap.backupPath), isTrue);
      expect(
        rollbackEligible(snap, DateTime.now().toUtc(), backupExists: true),
        isTrue,
      );
    } finally {
      svc.close();
      dir.deleteSync(recursive: true);
    }
  });

  test('cleanupInstallCache wipes staging and old packages, keeps current', () {
    final dir = Directory.systemTemp.createTempSync('vms_clean');
    final svc = UpdateService(root: dir);
    try {
      final oldStage = File(p.join(svc.stagingDir.path, '1.0.0.10', ReleaseConfig.windowsAssetName));
      oldStage.parent.createSync(recursive: true);
      oldStage.writeAsBytesSync([0x50, 0x4B, 1, 2]);
      final oldPkg = File(p.join(svc.packagesDir.path, '1.0.0.11.msix'));
      oldPkg.parent.createSync(recursive: true);
      oldPkg.writeAsBytesSync([0x50, 0x4B, 1, 2]);
      final keep = File(p.join(svc.packagesDir.path, '1.0.0.13.msix'));
      keep.writeAsBytesSync([0x50, 0x4B, 1, 2]);
      svc.cleanupInstallCache(keepPackageVersion: '1.0.0.13');
      expect(svc.stagingDir.existsSync(), isFalse);
      expect(oldPkg.existsSync(), isFalse);
      expect(keep.existsSync(), isTrue);
    } finally {
      svc.close();
      dir.deleteSync(recursive: true);
    }
  });

  test('apply log is trimmed to 10 KB', () {
    final dir = Directory.systemTemp.createTempSync('vms_log');
    final svc = UpdateService(root: dir);
    try {
      svc.applyLogFile.writeAsBytesSync(List<int>.filled(kMaxApplyLogBytes + 2048, 0x61));
      svc.trimApplyLog();
      expect(svc.applyLogFile.lengthSync(), lessThanOrEqualTo(kMaxApplyLogBytes));
    } finally {
      svc.close();
      dir.deleteSync(recursive: true);
    }
  });

  test('neutralizeStaleApply consumes leftover job and disables apply.cmd', () async {
    final dir = Directory.systemTemp.createTempSync('vms_apply');
    final svc = UpdateService(root: dir);
    try {
      svc.applyJobFile.writeAsStringSync('10872\nC:\\pkg\\1.0.0.11.msix\n');
      svc.applyErrorFile.writeAsStringSync('schtasks failed with code 1');
      svc.applyCmdFile.writeAsStringSync(
        '@echo off\r\n"C:\\helper.exe" --apply --job "C:\\job"\r\n',
      );
      await svc.neutralizeStaleApply();
      expect(svc.applyJobFile.existsSync(), isFalse);
      expect(svc.readApplyError(), isNull);
      expect(svc.applyCmdFile.readAsStringSync(), UpdateService.neutralizedApplyCmd);
    } finally {
      svc.close();
      dir.deleteSync(recursive: true);
    }
  });
}
