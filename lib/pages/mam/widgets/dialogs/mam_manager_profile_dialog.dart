import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Displays the manager performance profile bottom sheet.
Future<void> showManagerPerformanceProfileModal(
  BuildContext context, {
  required MamManagerProfileData manager,
  required VoidCallback onInvestTap,
  String? investmentUnavailableMessage,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    isDismissible: true,
    backgroundColor: Colors.transparent,
    builder: (_) => ManagerPerformanceProfileModal(
      manager: manager,
      onInvestTap: onInvestTap,
      investmentUnavailableMessage: investmentUnavailableMessage,
    ),
  );
}

/// Modal bottom sheet showing performance metrics and investment action for a MAM manager.
class ManagerPerformanceProfileModal extends StatelessWidget {
  const ManagerPerformanceProfileModal({
    super.key,
    required this.manager,
    required this.onInvestTap,
    this.investmentUnavailableMessage,
  });

  final MamManagerProfileData manager;
  final VoidCallback onInvestTap;
  final String? investmentUnavailableMessage;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final displayName = manager.name.trim().isEmpty
        ? 'MAM Manager'
        : manager.name.trim();
    final isLive = manager.isLive;
    final statusColor = isLive ? c.green : c.muted;
    final statusLabel = isLive ? 'LIVE MANAGER' : 'PAUSED';
    final growthPrefix = manager.historicalGrowth > 0 ? '+' : '';

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: c.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: c.muted.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: c.blue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.blue.withValues(alpha: 0.3)),
                  ),
                  child: Icon(LucideIcons.shieldCheck, color: c.blue, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Manager Performance Profile',
                    style: MamType.heading(
                      context,
                      size: 16,
                      weight: FontWeight.w800,
                      color: c.text,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(LucideIcons.x, color: c.muted, size: 20),
                  onPressed: () {
                    AppHaptics.lightImpact();
                    Navigator.pop(context);
                  },
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: c.border),

          // Body
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
              child: Column(
                children: [
                  // Profile Box
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: c.subCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: c.blue.withValues(alpha: 0.15),
                          child: Icon(
                            LucideIcons.user,
                            color: c.blue,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: MamType.heading(
                                        context,
                                        size: 15,
                                        weight: FontWeight.w800,
                                        color: c.text,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: statusColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  Text(
                                    'ID: ${manager.login}',
                                    style: MamType.body(
                                      context,
                                      size: 12,
                                      weight: FontWeight.w500,
                                      color: c.muted,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: statusColor.withValues(
                                        alpha: 0.12,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: statusColor.withValues(
                                          alpha: 0.3,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      statusLabel,
                                      style: MamType.label(
                                        context,
                                        size: 9.5,
                                        weight: FontWeight.w800,
                                        letterSpacing: 0.4,
                                        color: statusColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // 6 Stat Boxes (2 rows x 3 columns)
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatBox(
                          context,
                          c: c,
                          label: 'ACCOUNT BALANCE',
                          value: formatMamCurrency(manager.accountBalance),
                          valueColor: c.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatBox(
                          context,
                          c: c,
                          label: 'CURRENT EQUITY',
                          value: formatMamCurrency(manager.currentEquity),
                          valueColor: c.text,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatBox(
                          context,
                          c: c,
                          label: 'PERFORMANCE FEE',
                          value:
                              '${manager.performanceFee.toStringAsFixed(0)}%',
                          valueColor: c.gold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _buildStatBox(
                          context,
                          c: c,
                          label: 'HISTORICAL GROWTH',
                          value:
                              '$growthPrefix${manager.historicalGrowth.toStringAsFixed(2)}%',
                          valueColor: manager.historicalGrowth >= 0
                              ? c.green
                              : c.red,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatBox(
                          context,
                          c: c,
                          label: 'RISK PROFILE',
                          value: manager.riskProfile.toLowerCase(),
                          valueColor: c.gold,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildStatBox(
                          context,
                          c: c,
                          label: 'TRACK RECORD',
                          value: '${manager.trackRecordDays} days',
                          valueColor: c.text,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 22),

                  // Bottom Action Buttons: CLOSE & + INVEST WITH THIS MANAGER
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: () {
                          AppHaptics.lightImpact();
                          Navigator.pop(context);
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.text,
                          side: BorderSide(color: c.border),
                          minimumSize: const Size(96, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: Text(
                          'CLOSE',
                          style: MamType.body(
                            context,
                            size: 12.5,
                            weight: FontWeight.w700,
                            color: c.text,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            FilledButton.icon(
                              onPressed: investmentUnavailableMessage == null
                                  ? () {
                                      AppHaptics.mediumImpact();
                                      onInvestTap();
                                    }
                                  : null,
                              icon: Icon(
                                investmentUnavailableMessage == null
                                    ? LucideIcons.plus
                                    : LucideIcons.lockKeyhole,
                                size: 16,
                              ),
                              label: Text(
                                investmentUnavailableMessage == null
                                    ? 'INVEST WITH THIS MANAGER'
                                    : 'INVESTMENT UNAVAILABLE',
                                style: MamType.body(
                                  context,
                                  size: 11.5,
                                  weight: FontWeight.w800,
                                  color: investmentUnavailableMessage == null
                                      ? Colors.white
                                      : c.muted,
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: c.blue,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: c.subCard,
                                disabledForegroundColor: c.muted,
                                minimumSize: const Size.fromHeight(46),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                            if (investmentUnavailableMessage != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                investmentUnavailableMessage!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: c.muted,
                                  fontSize: 10,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatBox(
    BuildContext context, {
    required MamColors c,
    required String label,
    required String value,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: c.subCard,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MamType.label(
              context,
              size: 9,
              weight: FontWeight.w700,
              letterSpacing: 0.4,
              color: c.muted,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MamType.figure(
              context,
              size: 14,
              weight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}
