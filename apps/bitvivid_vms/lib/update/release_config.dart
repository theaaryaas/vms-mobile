import 'dart:convert';

import 'package:flutter/services.dart';

/// GitHub Releases defaults.
///
/// PAT is read from [definesAssetPath] (shipped in the Flutter bundle).
/// Optional override: `--dart-define=GITHUB_RELEASES_PAT=...`
class ReleaseConfig {
  static const packagedPat = String.fromEnvironment('GITHUB_RELEASES_PAT');
  static const defaultRepo = String.fromEnvironment(
    'GITHUB_RELEASES_REPO',
    defaultValue: 'bitvividsolutions/vms-native-client-desktop',
  );
  static const windowsAssetName = 'BitVividVMS.msix';
  static const definesAssetPath = 'assets/github_defines.json';
}

String normalizeGithubPat(String pat) {
  final trimmed = pat.trim();
  if (trimmed.isEmpty || trimmed.contains('REPLACE_ME')) return '';
  return trimmed;
}

Future<String> loadGithubPatFromAssets() async {
  try {
    final raw = await rootBundle.loadString(ReleaseConfig.definesAssetPath);
    final decoded = jsonDecode(raw);
    if (decoded is Map) {
      return normalizeGithubPat(decoded['GITHUB_RELEASES_PAT']?.toString() ?? '');
    }
  } catch (_) {}
  return '';
}

String resolveGithubPat({
  required String settingsPat,
  String packagedPat = ReleaseConfig.packagedPat,
  String assetPat = '',
}) {
  final settings = normalizeGithubPat(settingsPat);
  if (settings.isNotEmpty) return settings;
  final fromEnv = normalizeGithubPat(packagedPat);
  if (fromEnv.isNotEmpty) return fromEnv;
  return normalizeGithubPat(assetPat);
}

bool isGithubRepoPath(String repo) {
  final parts = repo.trim().split('/');
  if (parts.length != 2) return false;
  final owner = parts[0];
  final name = parts[1];
  if (owner.isEmpty || name.isEmpty) return false;
  final ok = RegExp(r'^[A-Za-z0-9_.-]+$');
  return ok.hasMatch(owner) && ok.hasMatch(name);
}
