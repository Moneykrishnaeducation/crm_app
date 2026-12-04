import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Displays the detail bottom sheet for an available MAM manager pool.
Future<void> showMamAvailableManagerDetailSheet(
  BuildContext context, {
  required AvailableMamPool manager,
  required VoidCallback onInvest,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: .58),
    builder: (_) =>
        MamAvailableManagerDetailSheet(manager: manager, onInvest: onInvest),
  );
}

/// Bottom sheet presenting balance, equity, and trading terms for an available MAM pool.
class MamAvailableManagerDetailSheet extends StatelessWidget {
  const MamAvailableManagerDetailSheet({
    super.key,
    required this.manager,
    required this.onInvest,
  });

  final AvailableMamPool manager;
  final VoidCallback onInvest;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final risk = manager.riskScore.trim();

    Widget metric(String label, String value, IconData icon) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 13),
          decoration: MamDecorations.subCard(context, radius: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: c.blue),
              const SizedBox(height: 8),
              Text(
                label.toUpperCase(),
                style: MamType.label(
                  context,
                  color: c.muted,
                  size: 8.5,
                  weight: FontWeight.w800,
                  letterSpacing: .35,
                ),
              ),
              const SizedBox(height: 4),
              FittedBox(
                alignment: Alignment.centerLeft,
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: MamType.figure(
                    context,
                    color: c.text,
                    size: 15,
                    weight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget detail(String label, String value, IconData icon) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 15, color: c.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: MamType.body(context, color: c.muted, size: 11.5),
              ),
            ),
            Text(
              value.isEmpty ? '—' : value,
              style: MamType.body(
                context,
                color: c.text,
                size: 11.5,
                weight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: EdgeInsets.fromLTRB(
        18,
        12,
        18,
        18 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: c.border),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: c.muted.withValues(alpha: .35),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: c.card,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    c.card,
                    c.isDark
                        ? const Color(0xFF142138)
                        : const Color(0xFFF1F6FF),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: c.blueLight,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.blueBorder),
                    ),
                    child: Icon(LucideIcons.userRound, color: c.blue, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          manager.name.isEmpty ? 'MAM Manager' : manager.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: MamType.heading(
                            context,
                            color: c.text,
                            size: 15,
                            weight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Manager ID  ·  ${manager.id}',
                          style: MamType.body(
                            context,
                            color: c.muted,
                            size: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      AppHaptics.lightImpact();
                      Navigator.pop(context);
                    },
                    icon: Icon(Icons.close, color: c.muted),
                    constraints: const BoxConstraints(
                      minWidth: 38,
                      minHeight: 38,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 13),
            Row(
              children: [
                metric(
                  'Balance',
                  formatMamCompactCurrency(manager.balance),
                  LucideIcons.wallet,
                ),
                const SizedBox(width: 9),
                metric(
                  'Equity',
                  formatMamCompactCurrency(manager.equity),
                  LucideIcons.activity,
                ),
              ],
            ),
            const SizedBox(height: 13),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: MamDecorations.subCard(context, radius: 15),
              child: Column(
                children: [
                  detail('Manager', manager.managerName, LucideIcons.user),
                  Divider(height: 1, color: c.subBorder),
                  detail(
                    'Performance fee',
                    '${manager.profitSharingPercentage.toStringAsFixed(2)}%',
                    LucideIcons.percent,
                  ),
                  Divider(height: 1, color: c.subBorder),
                  detail(
                    'Risk profile',
                    risk.isEmpty ? '—' : risk,
                    LucideIcons.shield,
                  ),
                  Divider(height: 1, color: c.subBorder),
                  detail('Leverage', manager.leverage, LucideIcons.scale),
                  Divider(height: 1, color: c.subBorder),
                  detail(
                    'Account age',
                    manager.accountAge,
                    LucideIcons.calendarDays,
                  ),
                  Divider(height: 1, color: c.subBorder),
                  detail(
                    'Historical growth',
                    manager.historicalGrowth,
                    LucideIcons.trendingUp,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton.icon(
                onPressed: manager.isEnabled
                    ? () {
                        AppHaptics.mediumImpact();
                        Navigator.pop(context);
                        onInvest();
                      }
                    : null,
                icon: const Icon(LucideIcons.arrowRight, size: 17),
                label: const Text('Invest in this MAM'),
                style: FilledButton.styleFrom(
                  backgroundColor: c.blue,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: c.border,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: MamType.body(
                    context,
                    size: 13,
                    weight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
