import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Footer row for cursor-paginated post lists. Shows a spinner while the next
/// page loads and a retry button when loading the next page fails.
class FeedPaginationFooter extends StatelessWidget {
  const FeedPaginationFooter({
    super.key,
    required this.loading,
    required this.error,
    required this.hasMore,
    required this.onRetry,
  });

  final bool loading;
  final String? error;
  final bool hasMore;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (error != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(
              error!,
              style: TextStyle(color: AppColors.textSecondary),
            ),
          ),
        ),
      );
    }
    if (!hasMore) return const SizedBox(height: 12);
    return const SizedBox(height: 36);
  }
}
