import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Information about a timetable discovered on the FAST Lahore FSC portal.
class LahoreTimetableInfo {
  final String title;
  final String downloadUrl;
  final String fileName;

  const LahoreTimetableInfo({
    required this.title,
    required this.downloadUrl,
    required this.fileName,
  });
}

/// Result of downloading a timetable spreadsheet.
class LahoreTimetableDownloadResult {
  final Uint8List bytes;
  final String fileName;
  final String title;
  final String sourceUrl;
  final DateTime downloadedAt;

  const LahoreTimetableDownloadResult({
    required this.bytes,
    required this.fileName,
    required this.title,
    required this.sourceUrl,
    required this.downloadedAt,
  });
}

/// Service to automatically discover and download the latest timetable from the
/// FAST Lahore FSC portal: https://lhr.nu.edu.pk/fsc/studentForms/
class LahoreTimetableService {
  LahoreTimetableService._();

  static const String studentFormsUrl = 'https://lhr.nu.edu.pk/fsc/studentForms/';
  static const String baseUrl = 'https://lhr.nu.edu.pk';

  /// Scrapes the FSC forms page to find the latest timetable Excel link.
  static Future<LahoreTimetableInfo> fetchLatestTimetableInfo({
    http.Client? client,
  }) async {
    final html = await _fetchHtml(studentFormsUrl, client: client);
    return parseTimetableInfoFromHtml(html);
  }

  /// Parses the HTML string from FSC student forms page to locate the timetable link.
  static LahoreTimetableInfo parseTimetableInfoFromHtml(String html) {
    // Match anchor tag containing an .xlsx link
    final linkRegex = RegExp(
      r'''<a\b[^>]*?\bhref=["']?([^"'\s>]+\.xlsx)["']?[^>]*?>(.*?)<\/a>''',
      caseSensitive: false,
      dotAll: true,
    );

    final matches = linkRegex.allMatches(html).toList();
    if (matches.isEmpty) {
      throw Exception('No Excel timetable link found on the FAST Lahore portal.');
    }

    // If multiple .xlsx links exist, prioritize one with "timetable" or "TT" in href or text
    Match selectedMatch = matches.first;
    for (final m in matches) {
      final text = (m.group(2) ?? '').toLowerCase();
      final href = (m.group(1) ?? '').toLowerCase();
      if (text.contains('timetable') ||
          text.contains('time table') ||
          href.contains('tt_') ||
          href.contains('timetable')) {
        selectedMatch = m;
        break;
      }
    }

    return _buildInfoFromMatch(selectedMatch);
  }

  static LahoreTimetableInfo _buildInfoFromMatch(Match match) {
    String rawHref = (match.group(1) ?? '').trim();
    String rawTitle = (match.group(2) ?? '')
        .replaceAll(RegExp(r'<[^>]*>'), '')
        .trim();

    if (rawHref.isEmpty) {
      throw Exception('Timetable link is empty on the portal.');
    }

    // Resolve relative URL
    String fullUrl = rawHref;
    if (!fullUrl.startsWith('http://') && !fullUrl.startsWith('https://')) {
      if (!fullUrl.startsWith('/')) {
        fullUrl = '/$fullUrl';
      }
      fullUrl = '$baseUrl$fullUrl';
    }

    // Extract file name from URL
    final uri = Uri.tryParse(fullUrl);
    String fileName = 'FAST_Lahore_Timetable.xlsx';
    if (uri != null && uri.pathSegments.isNotEmpty) {
      final lastSegment = uri.pathSegments.last;
      if (lastSegment.toLowerCase().endsWith('.xlsx') ||
          lastSegment.toLowerCase().endsWith('.xls')) {
        fileName = lastSegment;
      }
    }

    if (rawTitle.isEmpty) {
      rawTitle = fileName;
    }

    return LahoreTimetableInfo(
      title: rawTitle,
      downloadUrl: fullUrl,
      fileName: fileName,
    );
  }

  /// Downloads the timetable file from the portal.
  /// If [info] is not provided, it will first fetch the latest info from the portal.
  static Future<LahoreTimetableDownloadResult> downloadTimetable({
    LahoreTimetableInfo? info,
    http.Client? client,
  }) async {
    final targetInfo = info ?? await fetchLatestTimetableInfo(client: client);
    final bytes = await _downloadBytes(targetInfo.downloadUrl, client: client);

    return LahoreTimetableDownloadResult(
      bytes: bytes,
      fileName: targetInfo.fileName,
      title: targetInfo.title,
      sourceUrl: targetInfo.downloadUrl,
      downloadedAt: DateTime.now(),
    );
  }

  static Future<String> _fetchHtml(String url, {http.Client? client}) async {
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .get(
            Uri.parse(url),
            headers: const {
              'Accept': '*/*',
            },
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode == 200 && response.body.isNotEmpty) {
        return response.body;
      }
    } catch (_) {
      // Fall through to fallback
    } finally {
      if (client == null) {
        httpClient.close();
      }
    }

    // Fallback for Windows desktop if TLS renegotiation causes issues
    if (!kIsWeb && Platform.isWindows) {
      try {
        final result = await Process.run('curl.exe', ['-s', '-L', url]);
        if (result.exitCode == 0) {
          final output = result.stdout as String;
          if (output.isNotEmpty) {
            return output;
          }
        }
      } catch (_) {}
    }

    throw Exception('Failed to load page from FAST Lahore portal ($url).');
  }

  static Future<Uint8List> _downloadBytes(String url, {http.Client? client}) async {
    final httpClient = client ?? http.Client();
    try {
      final response = await httpClient
          .get(
            Uri.parse(url),
            headers: const {
              'Accept': '*/*',
            },
          )
          .timeout(const Duration(seconds: 30));

      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        return response.bodyBytes;
      }
    } catch (_) {
      // Fall through to fallback
    } finally {
      if (client == null) {
        httpClient.close();
      }
    }

    // Fallback for Windows desktop if TLS renegotiation causes issues
    if (!kIsWeb && Platform.isWindows) {
      try {
        final tempPath =
            '${Directory.systemTemp.path}\\temp_tt_${DateTime.now().millisecondsSinceEpoch}.xlsx';
        final result =
            await Process.run('curl.exe', ['-s', '-L', url, '-o', tempPath]);
        final tempFile = File(tempPath);
        if (result.exitCode == 0 && await tempFile.exists()) {
          final bytes = await tempFile.readAsBytes();
          await tempFile.delete();
          if (bytes.isNotEmpty) {
            return bytes;
          }
        }
      } catch (_) {}
    }

    throw Exception('Failed to download timetable Excel file from $url.');
  }
}
