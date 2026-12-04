import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Responsive card for a discoverable MAM master pool (mobile `< 480`, desktop `>= 480`).
class MamAvailablePoolCard extends StatelessWidget {
  const MamAvailablePoolCard({
    super.key,
    required this.manager,
    required this.isInvesting,
    required this.onView,
    required this.onInvest,
  });

  final AvailableMamPool manager;
  final bool isInvesting;
  final VoidCallback onView;
  final VoidCallback onInvest;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 480) {
            return _AvailablePoolCardMobile(
              manager: manager,
              isInvesting: isInvesting,
              onView: onView,
              onInvest: onInvest,
            );
          }
          return _AvailablePoolCardDesktop(
            manager: manager,
            isInvesting: isInvesting,
            onView: onView,
            onInvest: onInvest,
          );
        },
      ),
    );
  }
}

class _AvailablePoolCardMobile extends StatelessWidget {
  const _AvailablePoolCardMobile({
    required this.manager,
    required this.isInvesting,
    required this.onView,
    required this.onInvest,
  });

  final AvailableMamPool manager;
  final bool isInvesting;
  final VoidCallback onView;
  final VoidCallback onInvest;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final risk = manager.riskScore.trim();
    final riskColor = risk.toLowerCase() == 'low'
        ? c.green
        : risk.toLowerCase() == 'high'
        ? c.red
        : c.gold;
    final managerTitle = manager.name.trim().isEmpty
        ? 'MAM Manager'
        : manager.name.trim();
    final leverageText = manager.leverage.trim().isEmpty
        ? ''
        : mamLeverageText(manager.leverage);

    Widget detailRow(String label, String value, {Color? valueColor}) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: GoogleFonts.inter(
                  color: c.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value.isEmpty ? '—' : value,
              textAlign: TextAlign.right,
              style: GoogleFonts.inter(
                color: valueColor ?? c.text,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? .12 : .025),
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
              Expanded(
                child: Text(
                  managerTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    color: c.text,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'ID: ${manager.id}',
                style: GoogleFonts.inter(
                  color: c.muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: manager.isEnabled ? c.green : c.muted,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          if (manager.managerName.isNotEmpty) ...[
            const SizedBox(height: 3),
            Text(
              manager.managerName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(color: c.muted, fontSize: 10.5),
            ),
          ],
          const SizedBox(height: 15),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MANAGER BALANCE',
                      style: GoogleFonts.inter(
                        color: c.muted,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .45,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        formatMamCompactCurrency(manager.balance),
                        style: GoogleFonts.inter(
                          color: c.text,
                          fontSize: 27,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -.6,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'PROFIT SHARE',
                    style: GoogleFonts.inter(
                      color: c.muted,
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .35,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${manager.profitSharingPercentage.toStringAsFixed(0)}%',
                    style: GoogleFonts.inter(
                      color: c.blue,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: c.border),
          detailRow(
            'Historical growth',
            manager.historicalGrowth,
            valueColor: c.green,
          ),
          Divider(height: 1, color: c.border),
          detailRow(
            'Risk profile',
            risk.isEmpty ? '—' : risk,
            valueColor: risk.isEmpty ? c.muted : riskColor,
          ),
          Divider(height: 1, color: c.border),
          detailRow('Account age', manager.accountAge),
          if (leverageText.isNotEmpty && leverageText != '—') ...[
            Divider(height: 1, color: c.border),
            detailRow('Leverage', leverageText),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () {
                      AppHaptics.lightImpact();
                      onView();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.text,
                      side: BorderSide(color: c.border),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: const Text('View details'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: FilledButton(
                    onPressed: !manager.isEnabled || isInvesting
                        ? null
                        : () {
                            AppHaptics.mediumImpact();
                            onInvest();
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: c.blue,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: c.border,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: GoogleFonts.inter(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: isInvesting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            manager.isEnabled ? 'Invest now' : 'Unavailable',
                            maxLines: 1,
                            softWrap: false,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AvailablePoolCardDesktop extends StatelessWidget {
  const _AvailablePoolCardDesktop({
    required this.manager,
    required this.isInvesting,
    required this.onView,
    required this.onInvest,
  });

  final AvailableMamPool manager;
  final bool isInvesting;
  final VoidCallback onView;
  final VoidCallback onInvest;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final risk = manager.riskScore;
    final riskColor = risk.toLowerCase() == 'low'
        ? c.green
        : risk.toLowerCase() == 'high'
        ? c.red
        : c.gold;
    final initial = manager.name.isEmpty
        ? 'M'
        : manager.name.substring(0, 1).toUpperCase();

    Widget metric(String label, String value, {Color? color}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: c.muted,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: .35,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value.isEmpty ? '—' : value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.inter(
              color: color ?? c.text,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? .12 : .025),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: c.blueLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.blueBorder),
                ),
                child: Text(
                  initial,
                  style: GoogleFonts.inter(
                    color: c.blue,
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      manager.name.isEmpty ? 'MAM Manager' : manager.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        color: c.text,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (manager.managerName.isNotEmpty) manager.managerName,
                        'ID ${manager.id}',
                      ].join('  •  '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.muted, fontSize: 10.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: manager.isEnabled ? c.greenLight : c.subCard,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: manager.isEnabled ? c.greenBorder : c.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.circle,
                      size: 6,
                      color: manager.isEnabled ? c.green : c.muted,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      manager.isEnabled ? 'ACTIVE MAM' : 'DISABLED',
                      style: TextStyle(
                        color: manager.isEnabled ? c.green : c.muted,
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: c.subCard,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: c.subBorder),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    metric(
                      'Balance',
                      formatMamCompactCurrency(manager.balance),
                    ),
                    const SizedBox(width: 8),
                    metric(
                      'Profit Share',
                      '${manager.profitSharingPercentage.toStringAsFixed(0)}%',
                      color: c.blue,
                    ),
                    const SizedBox(width: 8),
                    metric('Account Age', manager.accountAge),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(height: 1, color: c.subBorder),
                const SizedBox(height: 10),
                Row(
                  children: [
                    metric(
                      'Historical Growth',
                      manager.historicalGrowth,
                      color: c.green,
                    ),
                    const SizedBox(width: 8),
                    metric(
                      'Risk Profile',
                      risk.isEmpty ? '—' : risk,
                      color: risk.isEmpty ? c.muted : riskColor,
                    ),
                    const SizedBox(width: 8),
                    metric('Leverage', mamLeverageText(manager.leverage)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    onPressed: () {
                      AppHaptics.lightImpact();
                      onView();
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.blue,
                      side: BorderSide(color: c.blueBorder),
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: const Text('View'),
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: SizedBox(
                  height: 44,
                  child: FilledButton(
                    onPressed: !manager.isEnabled || isInvesting
                        ? null
                        : () {
                            AppHaptics.mediumImpact();
                            onInvest();
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: MamColors.brandGold,
                      foregroundColor: MamColors.brandNavy,
                      disabledBackgroundColor: c.border,
                      minimumSize: const Size.fromHeight(44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: isInvesting
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Invest',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
