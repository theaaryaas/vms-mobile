import 'package:bitvivid_vms/update/github_releases_client.dart';
import 'package:bitvivid_vms/update/update_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

class _SeqClient extends http.BaseClient {
  _SeqClient(this._handlers);

  final List<http.StreamedResponse Function(http.BaseRequest request)> _handlers;
  final requests = <http.BaseRequest>[];
  var _i = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    requests.add(request);
    if (_i >= _handlers.length) {
      throw StateError('Unexpected extra request to ${request.url}');
    }
    return _handlers[_i++](request);
  }
}

void main() {
  test('does not forward the PAT to the GitHub asset CDN redirect', () async {
    final httpClient = _SeqClient([
      (req) {
        expect(req.followRedirects, isFalse);
        expect(req.headers['authorization'], 'Bearer github_pat_test');
        expect(req.url.path, contains('/releases/assets/9'));
        return http.StreamedResponse(
          const Stream.empty(),
          302,
          headers: {'location': 'https://objects.githubusercontent.com/file.msix'},
        );
      },
      (req) {
        expect(req.followRedirects, isFalse);
        expect(req.headers['authorization'], isNull);
        expect(req.url.host, 'objects.githubusercontent.com');
        return http.StreamedResponse(
          Stream<List<int>>.fromIterable([
            [0x50, 0x4B, 0x03, 0x04],
          ]),
          200,
          contentLength: 4,
        );
      },
    ]);
    final gh = GithubReleasesClient(httpClient: httpClient);
    final chunks = <int>[];
    final n = await gh.downloadAsset(
      repo: 'bitvividsolutions/vms-native-client-desktop',
      pat: 'github_pat_test',
      asset: const GithubReleaseAsset(
        id: 9,
        name: 'BitVividVMS.msix',
        apiUrl: 'https://api.github.com/assets/9',
        browserDownloadUrl: 'https://example/BitVividVMS.msix',
        size: 4,
      ),
      onBytes: (chunk, received, total) => chunks.addAll(chunk),
    );
    expect(n, 4);
    expect(chunks, [0x50, 0x4B, 0x03, 0x04]);
    expect(httpClient.requests, hasLength(2));
    gh.close();
  });
}
