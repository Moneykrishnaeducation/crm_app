import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_shared_widgets.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Card displaying a client's MAM investor account and quick access to its workspace.
class MamInvestorAccountCard extends StatelessWidget {
  const MamInvestorAccountCard({
    super.key,
    required this.account,
    required this.onOpenDetails,
  });

  final MamInvestorAccount account;
  final VoidCallback onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final statusColor = account.isCopying ? c.green : c.gold;
    final profitPrefix = account.totalProfit > 0 ? '+' : '';
    final formattedProfit =
        '$profitPrefix${formatMamCurrency(account.totalProfit)}';
    final leverageText = mamLeverageText(account.leverage);

    return RepaintBoundary(
      child: InkWell(
        onTap: () {
          AppHaptics.lightImpact();
          onOpenDetails();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(13),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: account.isCopying ? c.greenLight : c.goldLight,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: account.isCopying
                            ? c.green.withValues(alpha: 0.35)
                            : c.goldBorder,
                      ),
                    ),
                    child: Icon(
                      account.isCopying ? LucideIcons.radio : LucideIcons.pause,
                      color: statusColor,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          account.alias,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.inter(
                            color: c.text,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Account ${account.accountId} • Master ${account.masterAccountId}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.muted, fontSize: 10.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  MamStatusPill(
                    label: account.isCopying ? 'COPYING' : 'PAUSED',
                    color: statusColor,
                    background: account.isCopying ? c.greenLight : c.goldLight,
                    borderColor: account.isCopying
                        ? c.green.withValues(alpha: 0.35)
                        : c.goldBorder,
                    glowingDot: false,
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
                            label: 'Net Balance',
                            value: formatMamCurrency(account.balance),
                            icon: LucideIcons.wallet,
                          ),
                        ),
                        Container(width: 1, height: 28, color: c.subBorder),
                        Expanded(
                          child: MamMicroStat(
                            label: 'Total Profit',
                            value: formattedProfit,
                            icon: LucideIcons.trendingUp,
                            valueColor: account.totalProfit >= 0
                                ? c.green
                                : c.red,
                          ),
                        ),
                      ],
                    ),
                    Divider(height: 12, thickness: 1, color: c.subBorder),
                    Row(
                      children: [
                        Expanded(
                          child: MamMicroStat(
                            label: 'Profit Share',
                            value: '${account.profitShare.toStringAsFixed(0)}%',
                            icon: LucideIcons.percent,
                          ),
                        ),
                        Container(width: 1, height: 28, color: c.subBorder),
                        Expanded(
                          child: MamMicroStat(
                            label: 'Platform',
                            value: leverageText == '—'
                                ? 'MetaTrader 5'
                                : 'MT5 • $leverageText',
                            icon: LucideIcons.monitor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 11),
              SizedBox(
                width: double.infinity,
                height: 44,
                child: FilledButton.icon(
                  onPressed: () {
                    AppHaptics.lightImpact();
                    onOpenDetails();
                  },
                  icon: const Icon(LucideIcons.settings2, size: 14),
                  label: Text(
                    'Account Details',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: MamColors.brandBlue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
