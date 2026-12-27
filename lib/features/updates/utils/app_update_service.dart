import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/lovehub_widgets.dart';
import 'app_update_repository.dart';
import 'version_compare.dart';

/// Cold-start update checker.
///
/// Versions below `min_supported_version` show a blocking update dialog with
/// no dismiss option. For optional updates, "Maybe Later" is kept in memory
/// for the current app session only (never persisted), so the dialog appears
/// again on every fresh cold launch until the installed version is up to date.
class AppUpdateService {
  AppUpdateService._();

  static bool _dismissedThisSession = false;
  static bool _inFlight = false;

  static Future<void> checkOnColdStart(BuildContext context) async {
    if (_inFlight) return;
    _inFlight = true;

    AppUpdateInfo? info;
    String currentVersion = '';
    try {
      final results = await Future.wait<dynamic>([
        AppUpdateRepository().loadLatest(),
        PackageInfo.fromPlatform(),
      ]);
      info = results[0] as AppUpdateInfo?;
      final packageInfo = results[1] as PackageInfo;
      currentVersion = packageInfo.version.trim();
    } catch (_) {
      // Never block startup if config/package lookup fails.
      _inFlight = false;
      return;
    }
    _inFlight = false;

    if (info == null || !info.isActive) return;
    if (currentVersion.isEmpty) return;

    final minSupported = info.minSupportedVersion.trim();
    final mandatory = minSupported.isNotEmpty &&
        isBelowMinimumVersion(currentVersion, minSupported);
    final updateAvailable = isNewerVersion(info.latestVersion, currentVersion);
    if (!mandatory && !updateAvailable) return;
    if (!mandatory && _dismissedThisSession) return;
    if (!context.mounted) return;

    final action = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: _UpdateAvailableDialog(
          info: info!,
          currentVersion: currentVersion,
          mandatory: mandatory,
        ),
      ),
    );

    if (action == 'later') {
      if (!mandatory) _dismissedThisSession = true;
      return;
    }
    if (action != 'update') return;

    // Tapping Update Now opens the APK link; if it fails, the same dialog is
    // shown again (mandatory) or remains available next launch (optional).
    final url = info.apkDownloadUrl.trim();
    var launched = false;
    if (url.isNotEmpty) {
      try {
        final uri = Uri.parse(url);
        launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {
        launched = false;
      }
    }
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the update link. Please try again.'),
        ),
      );
      if (mandatory) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) unawaited(checkOnColdStart(context));
        });
      }
    }
  }
}

class _UpdateAvailableDialog extends StatelessWidget {
  const _UpdateAvailableDialog({
    required this.info,
    required this.currentVersion,
    required this.mandatory,
  });

  final AppUpdateInfo info;
  final String currentVersion;
  final bool mandatory;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final notes = info.releaseNotes.trim();
    return AlertDialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: AppColors.primary.withOpacity(0.35)),
      ),
      titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
      contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
      actionsPadding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      title: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              gradient: AppGradients.primarySoft,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withOpacity(0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(
              Icons.system_update_alt_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              mandatory ? 'Update Required' : 'Update Available',
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              mandatory
                  ? 'This version of LoveHub is no longer supported. '
                      'Please install the latest update to continue.'
                  : 'A new version of LoveHub is ready.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
                fontSize: 13.5,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Version ${info.latestVersion} • You have $currentVersion',
              style: theme.textTheme.labelMedium?.copyWith(
                color: AppColors.accent,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Download file: LoveHub-v${info.latestVersion}.apk',
              style: theme.textTheme.labelSmall?.copyWith(
                color: AppColors.textMuted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHigh.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  notes,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!mandatory)
          TextButton(
            onPressed: () => Navigator.of(context).pop('later'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.textSecondary,
            ),
            child: const Text('Maybe Later'),
          ),
        GradientButton(
          label: mandatory ? 'Update Now (Required)' : 'Update Now',
          icon: Icons.download_rounded,
          onPressed: () => Navigator.of(context).pop('update'),
          expand: false,
          height: 44,
          radius: 13,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          fontSize: 13.5,
        ),
      ],
    );
  }
}
