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
  static const String _repoSlug = 'bytebandit-07/NotifySync';
  static const String _releasesApiUrl =
      'https://api.github.com/repos/$_repoSlug/releases/latest';
  static const String _latestRedirectUrl =
      'https://github.com/$_repoSlug/releases/latest';
  static const String _fallbackReleaseUrl =
      'https://github.com/$_repoSlug/releases';
  static const Duration _timeout = Duration(seconds: 10);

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

  /// Extracts a release tag (e.g. `v2.1.1`) from a GitHub `/releases/latest`
  /// redirect `Location` header. Returns `null` when no tag is present.
  static String? parseTagFromRedirectLocation(String? location) {
    if (location == null || location.trim().isEmpty) return null;
    final trimmed = location.trim();
    const marker = '/releases/tag/';
    final idx = trimmed.indexOf(marker);
    if (idx < 0) return null;
    final rest = trimmed.substring(idx + marker.length);
    final tag = rest.split(RegExp(r'[?#/]')).first.trim();
    return tag.isEmpty ? null : tag;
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
    final client = HttpClient()..connectionTimeout = _timeout;
    try {
      try {
        final request =
            await client.getUrl(Uri.parse(_releasesApiUrl)).timeout(_timeout);
        request.headers
            .set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
        request.headers.set(HttpHeaders.userAgentHeader, 'NotifySync-App');

        final response = await request.close().timeout(_timeout);
        if (response.statusCode == HttpStatus.notFound) {
          await response.drain<void>().timeout(_timeout);
          return const UpdateInfo(
            currentVersion: currentVersion,
            latestVersion: currentVersion,
            hasUpdate: false,
            releaseNotes: '',
            downloadUrl: _fallbackReleaseUrl,
            releaseUrl: _fallbackReleaseUrl,
          );
        }

        // Fall back to rate-limit-free GitHub web redirect on 403/429/5xx.
        if (response.statusCode == HttpStatus.forbidden ||
            response.statusCode == HttpStatus.tooManyRequests ||
            response.statusCode >= 500) {
          await response.drain<void>().timeout(_timeout);
          return await _checkViaRedirect(client);
        }

        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.drain<void>().timeout(_timeout);
          return await _checkViaRedirect(client);
        }

        final body = await utf8.decoder.bind(response).join().timeout(_timeout);
        final decoded = jsonDecode(body);
        if (decoded is! Map) {
          throw const FormatException('Unexpected release response format.');
        }

        final tagName =
            (decoded['tag_name'] as String?)?.trim() ?? currentVersion;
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
      } catch (_) {
        // Fallback when api.github.com fails due to network/ISP/rate-limit errors.
        return await _checkViaRedirect(client);
      }
    } finally {
      client.close(force: true);
    }
  }

  Future<UpdateInfo> _checkViaRedirect(HttpClient client) async {
    final request =
        await client.headUrl(Uri.parse(_latestRedirectUrl)).timeout(_timeout);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.userAgentHeader, 'NotifySync-App');

    final response = await request.close().timeout(_timeout);
    final location = response.headers.value(HttpHeaders.locationHeader);
    await response.drain<void>().timeout(_timeout);

    final tag = parseTagFromRedirectLocation(location);
    if (tag == null) {
      return const UpdateInfo(
        currentVersion: currentVersion,
        latestVersion: currentVersion,
        hasUpdate: false,
        releaseNotes: '',
        downloadUrl: _fallbackReleaseUrl,
        releaseUrl: _fallbackReleaseUrl,
      );
    }

    final normalizedLatest = tag.replaceFirst(RegExp(r'^[vV]'), '');
    final hasUpdate = isNewerVersion(normalizedLatest, currentVersion);
    final releaseUrl = 'https://github.com/$_repoSlug/releases/tag/$tag';
    final downloadUrl =
        'https://github.com/$_repoSlug/releases/download/$tag/NotifySync-$tag.apk';

    return UpdateInfo(
      currentVersion: currentVersion,
      latestVersion: normalizedLatest,
      hasUpdate: hasUpdate,
      releaseNotes:
          'A new NotifySync update ($tag) is ready to download from GitHub Releases.',
      downloadUrl: downloadUrl,
      releaseUrl: releaseUrl,
    );
  }
}
