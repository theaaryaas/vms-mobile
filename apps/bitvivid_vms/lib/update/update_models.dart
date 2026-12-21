const kUpdateCheckInterval = Duration(hours: 6);
const kRollbackWindow = Duration(days: 15);
const kRollbackWindowDays = 15;

enum UpdateChannel { stable, beta }

UpdateChannel updateChannelFromId(String? id) =>
    id == UpdateChannel.beta.name ? UpdateChannel.beta : UpdateChannel.stable;

class GithubReleaseAsset {
  const GithubReleaseAsset({
    required this.id,
    required this.name,
    required this.apiUrl,
    required this.browserDownloadUrl,
    required this.size,
  });

  final int id;
  final String name;
  final String apiUrl;
  final String browserDownloadUrl;
  final int size;

  factory GithubReleaseAsset.fromJson(Map<String, dynamic> json) {
    return GithubReleaseAsset(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name'] as String? ?? '',
      apiUrl: json['url'] as String? ?? '',
      browserDownloadUrl: json['browser_download_url'] as String? ?? '',
      size: (json['size'] as num?)?.toInt() ?? 0,
    );
  }
}

class GithubRelease {
  const GithubRelease({
    required this.tagName,
    required this.name,
    required this.body,
    required this.draft,
    required this.prerelease,
    required this.publishedAt,
    required this.assets,
  });

  final String tagName;
  final String name;
  final String body;
  final bool draft;
  final bool prerelease;
  final DateTime? publishedAt;
  final List<GithubReleaseAsset> assets;

  String get versionLabel {
    final t = tagName.trim();
    if (t.startsWith('v') || t.startsWith('V')) return t.substring(1);
    return t;
  }

  factory GithubRelease.fromJson(Map<String, dynamic> json) {
    final rawAssets = json['assets'];
    final assets = <GithubReleaseAsset>[];
    if (rawAssets is List) {
      for (final item in rawAssets) {
        if (item is Map<String, dynamic>) {
          assets.add(GithubReleaseAsset.fromJson(item));
        } else if (item is Map) {
          assets.add(GithubReleaseAsset.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return GithubRelease(
      tagName: json['tag_name'] as String? ?? '',
      name: json['name'] as String? ?? '',
      body: json['body'] as String? ?? '',
      draft: json['draft'] as bool? ?? false,
      prerelease: json['prerelease'] as bool? ?? false,
      publishedAt: DateTime.tryParse(json['published_at'] as String? ?? ''),
      assets: assets,
    );
  }
}

class RollbackSnapshot {
  const RollbackSnapshot({
    required this.previousVersion,
    required this.currentVersion,
    required this.installedAt,
    required this.backupPath,
  });

  final String previousVersion;
  final String currentVersion;
  final DateTime installedAt;
  final String backupPath;

  bool get hasPrevious => previousVersion.isNotEmpty && backupPath.isNotEmpty;

  Map<String, String> toPrefs() => {
        'previousVersion': previousVersion,
        'currentAppliedVersion': currentVersion,
        'installedAt': installedAt.toIso8601String(),
        'backupPath': backupPath,
      };

  static RollbackSnapshot? fromPrefs({
    required String? previousVersion,
    required String? currentVersion,
    required String? installedAt,
    required String? backupPath,
  }) {
    final prev = previousVersion?.trim() ?? '';
    final cur = currentVersion?.trim() ?? '';
    final path = backupPath?.trim() ?? '';
    final at = DateTime.tryParse(installedAt ?? '');
    if (prev.isEmpty || path.isEmpty || at == null) return null;
    return RollbackSnapshot(
      previousVersion: prev,
      currentVersion: cur,
      installedAt: at,
      backupPath: path,
    );
  }
}

class BackupMeta {
  const BackupMeta({required this.version, required this.createdAt, required this.path});

  final String version;
  final DateTime createdAt;
  final String path;
}

class GithubReleasesException implements Exception {
  GithubReleasesException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}
