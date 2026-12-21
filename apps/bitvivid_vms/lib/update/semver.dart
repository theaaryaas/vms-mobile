/// Parses and compares SemVer-ish GitHub tags (`v0.2.0`, `1.0.0.2-beta.1`).
///
/// A fourth numeric segment is the MSIX/Windows build (`1.0.0.3`).
class SemVer implements Comparable<SemVer> {
  SemVer(this.major, this.minor, this.patch, this.build, this.prerelease, this.raw);

  final int major;
  final int minor;
  final int patch;
  final int build;
  final List<String> prerelease;
  final String raw;

  bool get isPrerelease => prerelease.isNotEmpty;

  static SemVer? tryParse(String input) {
    var s = input.trim();
    if (s.isEmpty) return null;
    if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
    final plus = s.indexOf('+');
    if (plus >= 0) s = s.substring(0, plus);
    final dash = s.indexOf('-');
    final core = dash >= 0 ? s.substring(0, dash) : s;
    final pre = dash >= 0 ? s.substring(dash + 1) : '';
    final parts = core.split('.');
    if (parts.isEmpty || parts.length > 4) return null;
    int? n(String v) => int.tryParse(v);
    for (final p in parts) {
      if (n(p) == null) return null;
    }
    final major = n(parts[0])!;
    final minor = parts.length > 1 ? n(parts[1])! : 0;
    final patch = parts.length > 2 ? n(parts[2])! : 0;
    final build = parts.length > 3 ? n(parts[3])! : 0;
    final preParts = pre.isEmpty ? const <String>[] : pre.split('.');
    return SemVer(major, minor, patch, build, preParts, input.trim());
  }

  @override
  int compareTo(SemVer other) {
    final core = major != other.major
        ? major.compareTo(other.major)
        : minor != other.minor
            ? minor.compareTo(other.minor)
            : patch != other.patch
                ? patch.compareTo(other.patch)
                : build.compareTo(other.build);
    if (core != 0) return core;
    if (prerelease.isEmpty && other.prerelease.isEmpty) return 0;
    if (prerelease.isEmpty) return 1;
    if (other.prerelease.isEmpty) return -1;
    final n = prerelease.length < other.prerelease.length ? prerelease.length : other.prerelease.length;
    for (var i = 0; i < n; i++) {
      final c = _preId(prerelease[i], other.prerelease[i]);
      if (c != 0) return c;
    }
    return prerelease.length.compareTo(other.prerelease.length);
  }

  static int _preId(String a, String b) {
    final ai = int.tryParse(a);
    final bi = int.tryParse(b);
    if (ai != null && bi != null) return ai.compareTo(bi);
    if (ai != null && bi == null) return -1;
    if (ai == null && bi != null) return 1;
    return a.compareTo(b);
  }

  @override
  String toString() => raw;
}

/// Fold PackageInfo `1.0.0` + build `3` into `1.0.0.3` when the version has no fourth segment.
String versionWithBuild(String version, String buildNumber) {
  final parsed = SemVer.tryParse(version);
  final build = int.tryParse(buildNumber.trim());
  if (parsed == null || build == null || build <= 0 || parsed.build > 0) return version.trim();
  return '${parsed.major}.${parsed.minor}.${parsed.patch}.$build';
}

/// True when [candidateTag] is a higher SemVer than [currentVersion].
bool isNewerThan(String candidateTag, String currentVersion) {
  final a = SemVer.tryParse(candidateTag);
  final b = SemVer.tryParse(currentVersion);
  if (a == null || b == null) return candidateTag.trim() != currentVersion.trim();
  return a.compareTo(b) > 0;
}
