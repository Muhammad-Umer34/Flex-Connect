import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:app/theme/app_palette.dart';

class UpdateService {
  UpdateService._();

  static const String currentVersion = '1.0.14';
  static const MethodChannel _installerChannel =
      MethodChannel('com.example.app/app_installer');

  static bool _hasCheckedForUpdates = false;

  // Background download state
  static bool isDownloading = false;
  static bool isDownloadComplete = false;
  static String? downloadedApkPath;
  static String? downloadedVersion;
  static final ValueNotifier<double> downloadProgress = ValueNotifier<double>(0.0);
  static final ValueNotifier<String> downloadStatusText = ValueNotifier<String>('');

  static Future<void> checkForUpdates(BuildContext context) async {
    if (_hasCheckedForUpdates) return;
    _hasCheckedForUpdates = true;

    try {
      final installedVersion = currentVersion;

      final response = await http.get(
        Uri.parse(
            'https://api.github.com/repos/Muhammad-Umer34/Flex-Connect-App/releases/latest'),
        headers: {'User-Agent': 'Flex-Connect-App-Update-Checker'},
      ).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);

        String latestVersion = data['tag_name'] ?? '1.0.0';
        if (latestVersion.startsWith('v')) {
          latestVersion = latestVersion.substring(1);
        }

        final updateAvailable =
            _isVersionNewer(installedVersion, latestVersion);

        if (updateAvailable) {
          final releaseNotes = data['body'] ?? '';
          final isCritical =
              releaseNotes.toUpperCase().contains('[CRITICAL]');

          String apkDownloadUrl = '';
          final assets = data['assets'] as List?;
          if (assets != null && assets.isNotEmpty) {
            for (var asset in assets) {
              final name = asset['name'] as String?;
              if (name != null && name.endsWith('.apk')) {
                apkDownloadUrl = asset['browser_download_url'] ?? '';
                break;
              }
            }
            if (apkDownloadUrl.isEmpty) {
              apkDownloadUrl = assets.first['browser_download_url'] ?? '';
            }
          }

          final releasePageUrl = data['html_url'] ??
              'https://github.com/Muhammad-Umer34/Flex-Connect-App/releases/latest';

          // Check if APK was already pre-downloaded in local cache
          final cachedApk = await _getCachedApk(latestVersion);
          if (cachedApk != null && cachedApk.existsSync()) {
            downloadedApkPath = cachedApk.path;
            downloadedVersion = latestVersion;
            isDownloadComplete = true;
          } else if (apkDownloadUrl.isNotEmpty && !isDownloading) {
            // Silently initiate background pre-download
            _startBackgroundDownload(apkDownloadUrl, latestVersion);
          }

          if (context.mounted) {
            _showUpdateDialog(
              context,
              installedVersion: installedVersion,
              latestVersion: latestVersion,
              apkDownloadUrl: apkDownloadUrl,
              releasePageUrl: releasePageUrl,
              releaseNotes: releaseNotes,
              isCritical: isCritical,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('GitHub-based in-app upgrade check error: $e');
    }
  }

  static Future<File?> _getCachedApk(String version) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/flex_connect_v$version.apk');
      if (file.existsSync() && file.lengthSync() > 1024 * 1024) {
        return file;
      }
    } catch (_) {}
    return null;
  }

  static void _startBackgroundDownload(String url, String version) async {
    if (isDownloading) return;
    isDownloading = true;
    isDownloadComplete = false;
    downloadProgress.value = 0.0;
    downloadStatusText.value = 'Preparing download...';

    try {
      final tempDir = await getTemporaryDirectory();
      final targetFile = File('${tempDir.path}/flex_connect_v$version.apk');
      final tempFile = File('${tempDir.path}/flex_connect_v$version.apk.tmp');

      if (tempFile.existsSync()) {
        try {
          tempFile.deleteSync();
        } catch (_) {}
      }

      final client = http.Client();
      final request = http.Request('GET', Uri.parse(url));
      request.headers['User-Agent'] = 'Flex-Connect-App-Updater';
      final response = await client.send(request);

      if (response.statusCode == 200 || response.statusCode == 302) {
        final totalBytes = response.contentLength ?? 0;
        int receivedBytes = 0;

        final sink = tempFile.openWrite();

        await response.stream.listen((List<int> chunk) {
          sink.add(chunk);
          receivedBytes += chunk.length;
          if (totalBytes > 0) {
            final progress = (receivedBytes / totalBytes).clamp(0.0, 1.0);
            downloadProgress.value = progress;
            final receivedMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
            final totalMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
            downloadStatusText.value = '$receivedMb MB / $totalMb MB (${(progress * 100).toInt()}%)';
          } else {
            final receivedMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
            downloadStatusText.value = '$receivedMb MB downloaded';
          }
        }).asFuture();

        await sink.flush();
        await sink.close();

        // Rename temp file to target file upon successful download
        if (targetFile.existsSync()) {
          try {
            targetFile.deleteSync();
          } catch (_) {}
        }
        await tempFile.rename(targetFile.path);

        downloadedApkPath = targetFile.path;
        downloadedVersion = version;
        isDownloadComplete = true;
        isDownloading = false;
        downloadProgress.value = 1.0;
        downloadStatusText.value = 'Download complete! Ready to install.';
      } else {
        isDownloading = false;
        downloadStatusText.value = 'Download failed.';
      }
    } catch (e) {
      isDownloading = false;
      downloadStatusText.value = 'Download failed: $e';
      debugPrint('Background APK download failed: $e');
    }
  }

  static Future<bool> installDownloadedApk([String? filePath]) async {
    final path = filePath ?? downloadedApkPath;
    if (path == null || path.isEmpty) return false;

    try {
      final result = await _installerChannel.invokeMethod<bool>(
        'installApk',
        {'filePath': path},
      );
      return result ?? false;
    } on PlatformException catch (e) {
      debugPrint('Error triggering package installer: ${e.message}');
      return false;
    } catch (e) {
      debugPrint('Unexpected error installing APK: $e');
      return false;
    }
  }

  static bool _isVersionNewer(String current, String latest) {
    try {
      final cParts = current.split('.').map((x) => int.parse(x)).toList();
      final lParts = latest.split('.').map((x) => int.parse(x)).toList();
      final length =
          cParts.length > lParts.length ? cParts.length : lParts.length;

      for (int i = 0; i < length; i++) {
        final c = i < cParts.length ? cParts[i] : 0;
        final l = i < lParts.length ? lParts[i] : 0;
        if (l > c) return true;
        if (c > l) return false;
      }
    } catch (_) {
      return current != latest;
    }
    return false;
  }

  static void _showUpdateDialog(
    BuildContext context, {
    required String installedVersion,
    required String latestVersion,
    required String apkDownloadUrl,
    required String releasePageUrl,
    required String releaseNotes,
    required bool isCritical,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: !isCritical,
      builder: (dialogContext) {
        return PopScope(
          canPop: !isCritical,
          child: _UpdateDialogContent(
            installedVersion: installedVersion,
            latestVersion: latestVersion,
            apkDownloadUrl: apkDownloadUrl,
            releasePageUrl: releasePageUrl,
            releaseNotes: releaseNotes,
            isCritical: isCritical,
            isDark: isDark,
          ),
        );
      },
    );
  }

  static String _cleanMarkdownFormatting(String text) {
    if (text.isEmpty) return text;
    return text
        .replaceAll(RegExp(r'#+\s*'), '')
        .replaceAll(RegExp(r'\*\*([^*]+)\*\*'), r'\1')
        .replaceAll(RegExp(r'\*([^*]+)\*'), r'\1')
        .replaceAll(RegExp(r'`([^`]+)`'), r'\1')
        .replaceAll(RegExp(r'^\s*[-*]\s+', multiLine: true), '• ')
        .trim();
  }
}

class _UpdateDialogContent extends StatefulWidget {
  final String installedVersion;
  final String latestVersion;
  final String apkDownloadUrl;
  final String releasePageUrl;
  final String releaseNotes;
  final bool isCritical;
  final bool isDark;

  const _UpdateDialogContent({
    required this.installedVersion,
    required this.latestVersion,
    required this.apkDownloadUrl,
    required this.releasePageUrl,
    required this.releaseNotes,
    required this.isCritical,
    required this.isDark,
  });

  @override
  State<_UpdateDialogContent> createState() => _UpdateDialogContentState();
}

class _UpdateDialogContentState extends State<_UpdateDialogContent> {
  @override
  void initState() {
    super.initState();
    UpdateService.downloadProgress.addListener(_onProgressChanged);
  }

  @override
  void dispose() {
    UpdateService.downloadProgress.removeListener(_onProgressChanged);
    super.dispose();
  }

  void _onProgressChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final isReady = UpdateService.isDownloadComplete &&
        UpdateService.downloadedVersion == widget.latestVersion;
    final isDownloading = UpdateService.isDownloading;

    return AlertDialog(
      backgroundColor: isDark ? AppPalette.dSurface : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isReady
                  ? AppPalette.success.withValues(alpha: 0.15)
                  : AppPalette.accentSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              isReady
                  ? Icons.check_circle_rounded
                  : Icons.system_update_rounded,
              color: isReady
                  ? AppPalette.success
                  : AppPalette.accentNow,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isReady ? 'Update ready to install' : 'New update available',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 17,
                letterSpacing: -0.4,
              ),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isReady
                ? 'Version ${widget.latestVersion} has been downloaded and is ready to install instantly.'
                : 'A new version (${widget.latestVersion}) is available. Current: v${widget.installedVersion}.',
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: isDark ? AppPalette.dMuted : AppPalette.text2,
            ),
          ),

          // Download Progress Indicator
          if (isDownloading) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? AppPalette.dBg : AppPalette.fill,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Downloading in background...',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${(UpdateService.downloadProgress.value * 100).toInt()}%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppPalette.accentNow,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: UpdateService.downloadProgress.value > 0
                          ? UpdateService.downloadProgress.value
                          : null,
                      backgroundColor: isDark
                          ? AppPalette.dBorder
                          : AppPalette.border,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppPalette.accentNow,
                      ),
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ValueListenableBuilder<String>(
                    valueListenable: UpdateService.downloadStatusText,
                    builder: (_, status, _) {
                      return Text(
                        status,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? AppPalette.dMuted : AppPalette.muted,
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],

          if (widget.releaseNotes.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'WHAT\'S NEW',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isDark ? AppPalette.dFaint : AppPalette.faint,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 110),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? AppPalette.dBg : AppPalette.bg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Text(
                  UpdateService._cleanMarkdownFormatting(widget.releaseNotes),
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.4,
                    color: isDark ? AppPalette.dMuted : AppPalette.text2,
                  ),
                ),
              ),
            ),
          ],

          // Secondary browser fallback link
          const SizedBox(height: 12),
          InkWell(
            onTap: () async {
              final uri = Uri.parse(widget.releasePageUrl);
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.open_in_browser_rounded,
                  size: 14,
                  color: isDark ? AppPalette.dMuted : AppPalette.muted,
                ),
                const SizedBox(width: 4),
                Text(
                  'View release on GitHub',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? AppPalette.dMuted : AppPalette.muted,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        if (!widget.isCritical)
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              isDownloading ? 'Hide' : 'Later',
              style: TextStyle(
                color: isDark ? AppPalette.dMuted : AppPalette.muted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: isReady ? AppPalette.success : AppPalette.accentNow,
            foregroundColor: AppPalette.onAccentNow,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: Icon(
            isReady ? Icons.install_mobile_rounded : Icons.download_rounded,
            size: 18,
          ),
          onPressed: () async {
            if (isReady) {
              final success = await UpdateService.installDownloadedApk();
              if (!success) {
                // Fallback to release page if install intent couldn't launch
                final uri = Uri.parse(widget.releasePageUrl);
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              }
            } else if (!isDownloading && widget.apkDownloadUrl.isNotEmpty) {
              UpdateService._startBackgroundDownload(
                widget.apkDownloadUrl,
                widget.latestVersion,
              );
            }
          },
          label: Text(
            isReady
                ? 'Install now'
                : (isDownloading ? 'Downloading...' : 'Download update'),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
