import 'dart:convert';

import 'package:http/http.dart' as http;

import 'release_config.dart';
import 'update_models.dart';

class GithubReleasesClient {
  GithubReleasesClient({http.Client? httpClient, this.userAgent = 'BitVivid-VMS'})
    : _http = httpClient ?? http.Client(),
      _ownsClient = httpClient == null;

  final http.Client _http;
  final bool _ownsClient;
  final String userAgent;

  static const _api = 'https://api.github.com';
  static const _maxRedirects = 5;

  void close() {
    if (_ownsClient) _http.close();
  }

  Future<List<GithubRelease>> listReleases({
    required String repo,
    required String pat,
    int perPage = 30,
  }) async {
    if (!isGithubRepoPath(repo)) {
      throw GithubReleasesException('Repository must be owner/name.');
    }
    final uri = Uri.parse('$_api/repos/${repo.trim()}/releases?per_page=$perPage');
    final res = await _http.get(uri, headers: _headers(pat));
    if (res.statusCode == 200) {
      final decoded = jsonDecode(res.body);
      if (decoded is! List) {
        throw GithubReleasesException('Unexpected GitHub response.');
      }
      return [
        for (final item in decoded)
          if (item is Map<String, dynamic>)
            GithubRelease.fromJson(item)
          else if (item is Map)
            GithubRelease.fromJson(Map<String, dynamic>.from(item)),
      ];
    }
    throw GithubReleasesException(_statusMessage(res.statusCode, repo, pat), statusCode: res.statusCode);
  }

  /// Streams the release asset to [onBytes]. Returns total bytes written.
  ///
  /// GitHub's asset API 302s to a CDN. The PAT must not be forwarded there.
  Future<int> downloadAsset({
    required String repo,
    required String pat,
    required GithubReleaseAsset asset,
    required void Function(List<int> chunk, int received, int? total) onBytes,
  }) async {
    final uri = asset.id > 0 && isGithubRepoPath(repo)
        ? Uri.parse('$_api/repos/${repo.trim()}/releases/assets/${asset.id}')
        : Uri.parse(asset.browserDownloadUrl);
    if (uri.toString().isEmpty) {
      throw GithubReleasesException('Release has no downloadable Windows MSIX.');
    }
    return _downloadTo(uri, pat: pat, onBytes: onBytes, repo: repo, withAuth: true, hops: 0);
  }

  Future<int> _downloadTo(
    Uri uri, {
    required String pat,
    required void Function(List<int> chunk, int received, int? total) onBytes,
    required String repo,
    required bool withAuth,
    required int hops,
  }) async {
    if (hops > _maxRedirects) {
      throw GithubReleasesException('Too many redirects downloading the MSIX.');
    }
    final req = http.Request('GET', uri);
    req.followRedirects = false;
    if (withAuth) {
      req.headers.addAll(_headers(pat, accept: 'application/octet-stream'));
    } else {
      req.headers['Accept'] = 'application/octet-stream';
      req.headers['User-Agent'] = userAgent;
    }
    final streamed = await _http.send(req);
    if (_isRedirect(streamed.statusCode)) {
      final loc = streamed.headers['location'];
      await streamed.stream.drain<void>();
      if (loc == null || loc.trim().isEmpty) {
        throw GithubReleasesException(
          'GitHub asset redirect had no Location.',
          statusCode: streamed.statusCode,
        );
      }
      final next = uri.resolve(loc);
      return _downloadTo(
        next,
        pat: pat,
        onBytes: onBytes,
        repo: repo,
        withAuth: false,
        hops: hops + 1,
      );
    }
    if (streamed.statusCode != 200) {
      await streamed.stream.drain<void>();
      throw GithubReleasesException(
        _statusMessage(streamed.statusCode, repo, pat),
        statusCode: streamed.statusCode,
      );
    }
    final total = streamed.contentLength;
    var received = 0;
    await for (final chunk in streamed.stream) {
      received += chunk.length;
      onBytes(chunk, received, total);
    }
    return received;
  }

  static bool _isRedirect(int code) =>
      code == 301 || code == 302 || code == 303 || code == 307 || code == 308;

  Map<String, String> _headers(String pat, {String accept = 'application/vnd.github+json'}) {
    return {
      'Accept': accept,
      'User-Agent': userAgent,
      'X-GitHub-Api-Version': '2022-11-28',
      if (pat.isNotEmpty) 'Authorization': 'Bearer $pat',
    };
  }

  String _statusMessage(int code, String repo, String pat) {
    switch (code) {
      case 401:
        return 'GitHub token was rejected. Fix assets/github_defines.json and run again.';
      case 403:
        return 'GitHub refused the request (rate limit or missing permission).';
      case 404:
        return pat.isEmpty
            ? 'Repository $repo was not found. Put a Contents:Read PAT in assets/github_defines.json and run again.'
            : 'Repository $repo was not found or this token cannot read it.';
      default:
        return 'GitHub returned HTTP $code.';
    }
  }
}
