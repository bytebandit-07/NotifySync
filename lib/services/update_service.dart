import 'dart:convert';
import 'dart:io';

class UpdateInfo {
  const UpdateInfo({
    required this.currentVersion,
    required this.latestVersion,
    required this.hasUpdate,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.releaseUrl,
  });

  final String currentVersion;
  final String latestVersion;
  final bool hasUpdate;
  final String releaseNotes;
  final String downloadUrl;
  final String releaseUrl;
}

class UpdateService {
  const UpdateService();

  static const String currentVersion = '2.1.1';
  static const String _releasesApiUrl =
      'https://api.github.com/repos/bytebandit-07/NotifySync/releases/latest';
  static const String _fallbackReleaseUrl =
      'https://github.com/bytebandit-07/NotifySync/releases';

  /// Compares two semver strings (ignoring leading 'v' and build '+N' suffix).
  /// Returns true when [latest] is strictly newer than [current].
  static bool isNewerVersion(String latest, String current) {
    final latestParts = _parseVersionParts(latest);
    final currentParts = _parseVersionParts(current);
    final maxLen = latestParts.length > currentParts.length
        ? latestParts.length
        : currentParts.length;
    for (var i = 0; i < maxLen; i++) {
      final l = i < latestParts.length ? latestParts[i] : 0;
      final c = i < currentParts.length ? currentParts[i] : 0;
      if (l > c) return true;
      if (l < c) return false;
    }
    return false;
  }

  static List<int> _parseVersionParts(String raw) {
    final cleaned = raw
        .trim()
        .replaceFirst(RegExp(r'^[vV]'), '')
        .split('+')
        .first
        .split('-')
        .first;
    if (cleaned.isEmpty) return const [0];
    return cleaned
        .split('.')
        .map((segment) => int.tryParse(segment.trim()) ?? 0)
        .toList(growable: false);
  }

  Future<UpdateInfo> checkForUpdate() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client
          .getUrl(Uri.parse(_releasesApiUrl))
          .timeout(const Duration(seconds: 10));
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'NotifySync-App');

      final response = await request.close().timeout(const Duration(seconds: 10));
      if (response.statusCode == HttpStatus.notFound) {
        return const UpdateInfo(
          currentVersion: currentVersion,
          latestVersion: currentVersion,
          hasUpdate: false,
          releaseNotes: '',
          downloadUrl: _fallbackReleaseUrl,
          releaseUrl: _fallbackReleaseUrl,
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw HttpException('GitHub API returned status ${response.statusCode}');
      }

      final body = await utf8.decoder
          .bind(response)
          .join()
          .timeout(const Duration(seconds: 10));
      final decoded = jsonDecode(body);
      if (decoded is! Map) {
        throw const FormatException('Unexpected release response format.');
      }

      final tagName = (decoded['tag_name'] as String?)?.trim() ?? currentVersion;
      final normalizedLatest = tagName.replaceFirst(RegExp(r'^[vV]'), '');
      final htmlUrl =
          (decoded['html_url'] as String?)?.trim() ?? _fallbackReleaseUrl;
      final notes = (decoded['body'] as String?)?.trim() ?? '';

      String downloadUrl = htmlUrl;
      final assets = decoded['assets'];
      if (assets is List) {
        for (final asset in assets) {
          if (asset is Map) {
            final name = (asset['name'] as String?)?.toLowerCase() ?? '';
            final url = (asset['browser_download_url'] as String?)?.trim();
            if (name.endsWith('.apk') && url != null && url.isNotEmpty) {
              downloadUrl = url;
              break;
            }
          }
        }
      }

      final hasUpdate = isNewerVersion(normalizedLatest, currentVersion);
      return UpdateInfo(
        currentVersion: currentVersion,
        latestVersion: normalizedLatest,
        hasUpdate: hasUpdate,
        releaseNotes: notes,
        downloadUrl: downloadUrl,
        releaseUrl: htmlUrl,
      );
    } finally {
      client.close(force: true);
    }
  }
}
