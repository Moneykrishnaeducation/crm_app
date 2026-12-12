import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_shared_widgets.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Card displaying a manager-owned MAM master node with status, KPIs, and actions.
class MamMasterNodeCard extends StatelessWidget {
  const MamMasterNodeCard({
    super.key,
    required this.master,
    required this.isUpdatingStatus,
    required this.onTap,
    required this.onDeposit,
    required this.onWithdraw,
    required this.onToggleStatus,
    this.onOpenQuotes,
  });

  final MamMasterAccount master;
  final bool isUpdatingStatus;
  final VoidCallback onTap;
  final VoidCallback onDeposit;
  final VoidCallback onWithdraw;
  final VoidCallback onToggleStatus;
  final VoidCallback? onOpenQuotes;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final isActive = master.status == 'Active';
    final statusColor = isActive ? c.green : c.gold;
    final riskLevel = mamRiskToLevel(master.risk);
    final gainPrefix = master.monthlyGain >= 0 ? '+' : '-';

    return RepaintBoundary(
      child: InkWell(
        onTap: () {
          AppHaptics.lightImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                c.card,
                c.isDark ? const Color(0xFF131F33) : const Color(0xFFFBFDFF),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: c.isDark ? 0.25 : 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isActive ? c.greenLight : c.goldLight,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: isActive
                            ? c.green.withValues(alpha: 0.35)
                            : c.goldBorder,
                      ),
                    ),
                    child: Icon(
                      isActive ? LucideIcons.radio : LucideIcons.pause,
                      color: statusColor,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            master.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              color: c.text,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'MT5 Account: ${master.login} • ${master.allocationMethod}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: c.muted,
                                  fontSize: 10.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            MamRiskMeter(level: riskLevel),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  MamStatusPill(
                    label: master.status.toUpperCase(),
                    color: statusColor,
                    background: isActive ? c.greenLight : c.goldLight,
                    borderColor: isActive
                        ? c.green.withValues(alpha: 0.35)
                        : c.goldBorder,
                    glowingDot: true,
                  ),
                ],
              ),
              const SizedBox(height: 11),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: c.subCard,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.subBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: MamMicroStat(
                            label: 'Managed AUM',
                            value: formatMamCurrency(master.totalAum),
                            icon: LucideIcons.wallet,
                          ),
                        ),
                        Container(width: 1, height: 28, color: c.subBorder),
                        Expanded(
                          child: MamMicroStat(
                            label: 'Followers',
                            value: '${master.investorsCount} active',
                            icon: LucideIcons.users,
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 12, thickness: 1, color: c.subBorder),
                    Row(
                      children: [
                        Expanded(
                          child: MamMicroStat(
                            label: 'Performance Fee',
                            value: '${master.profitShare.toStringAsFixed(0)}%',
                            icon: LucideIcons.percent,
                          ),
                        ),
                        Container(width: 1, height: 28, color: c.subBorder),
                        Expanded(
                          child: MamMicroStat(
                            label: 'Leverage / 30D Gain',
                            value:
                                '${master.leverage} • $gainPrefix${master.monthlyGain.abs().toStringAsFixed(1)}%',
                            icon: LucideIcons.trendingUp,
                            valueColor: master.monthlyGain >= 0
                                ? c.green
                                : c.red,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 11),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: FilledButton.icon(
                            onPressed: () {
                              AppHaptics.mediumImpact();
                              onDeposit();
                            },
                            icon: Icon(
                              LucideIcons.plusCircle,
                              size: 14,
                              color: c.blue,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Deposit Funds',
                                maxLines: 1,
                                softWrap: false,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: c.blue,
                                ),
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: c.blueLight,
                              foregroundColor: c.blue,
                              elevation: 0,
                              minimumSize: const Size.fromHeight(44),
                              side: BorderSide(color: c.blueBorder),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: FilledButton.icon(
                            onPressed: () {
                              AppHaptics.mediumImpact();
                              onWithdraw();
                            },
                            icon: Icon(
                              LucideIcons.arrowUpRight,
                              size: 14,
                              color: c.gold,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Withdraw Funds',
                                maxLines: 1,
                                softWrap: false,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: c.gold,
                                ),
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: c.goldLight,
                              foregroundColor: c.gold,
                              elevation: 0,
                              minimumSize: const Size.fromHeight(44),
                              side: BorderSide(color: c.goldBorder),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: OutlinedButton.icon(
                            onPressed: isUpdatingStatus
                                ? null
                                : () {
                                    AppHaptics.mediumImpact();
                                    onToggleStatus();
                                  },
                            icon: isUpdatingStatus
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(
                                    isActive
                                        ? LucideIcons.pause
                                        : LucideIcons.play,
                                    size: 14,
                                    color: isActive ? c.gold : c.green,
                                  ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                isActive ? 'Pause Node' : 'Resume Node',
                                maxLines: 1,
                                softWrap: false,
                                style: GoogleFonts.inter(
                                  color: isActive ? c.gold : c.green,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: isActive
                                    ? c.goldBorder
                                    : c.green.withValues(alpha: 0.4),
                              ),
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 44,
                          child: FilledButton.icon(
                            onPressed: () {
                              AppHaptics.lightImpact();
                              onTap();
                            },
                            icon: const Icon(
                              LucideIcons.settings2,
                              size: 14,
                              color: Colors.white,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Account Details',
                                maxLines: 1,
                                softWrap: false,
                                style: GoogleFonts.inter(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: MamColors.brandBlue,
                              foregroundColor: Colors.white,
                              elevation: 0,
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (onOpenQuotes != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 40,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          AppHaptics.lightImpact();
                          onOpenQuotes!();
                        },
                        icon: Icon(
                          LucideIcons.candlestickChart,
                          size: 14,
                          color: c.blue,
                        ),
                        label: Text(
                          'Quotes',
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: c.blue,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.blue,
                          side: BorderSide(
                            color: c.blue.withValues(alpha: 0.35),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
