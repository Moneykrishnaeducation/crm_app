import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../utils/app_error_message.dart';

/// Shared, theme-aware error state used across app pages.
class AppErrorState extends StatelessWidget {
  const AppErrorState({
    super.key,
    this.message,
    this.onRetry,
    this.retryLabel = 'Retry',
    this.compact = false,
  });

  final String? message;
  final VoidCallback? onRetry;
  final String retryLabel;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final displayMessage = AppErrorMessage.sanitize(message);
    final isTemporary = AppErrorMessage.isInfrastructureError(message) ||
        message == AppErrorMessage.temporarilyUnavailable ||
        message == null ||
        message!.trim().isEmpty;
    final title = isTemporary
        ? AppErrorMessage.temporarilyUnavailable
        : 'Unable to complete request';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 14 : 20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.65)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: compact ? 22 : 28,
            color: colors.onSurfaceVariant,
          ),
          SizedBox(height: compact ? 8 : 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (!isTemporary && displayMessage != title) ...[
            const SizedBox(height: 5),
            Text(
              displayMessage,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ] else if (isTemporary) ...[
            const SizedBox(height: 5),
            Text(
              'Please try again in a moment.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          if (onRetry != null) ...[
            SizedBox(height: compact ? 10 : 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded, size: 15),
              label: Text(retryLabel),
            ),
          ],
        ],
      ),
    );
  }
}
