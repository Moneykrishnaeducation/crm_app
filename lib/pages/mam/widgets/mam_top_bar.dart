import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_shared_widgets.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Top navigation header and 3-tab segmented switcher for the MAM module.
class MamTopBar extends StatelessWidget {
  const MamTopBar({
    super.key,
    required this.activeTab,
    required this.mastersCount,
    required this.investorsCount,
    required this.availableCount,
    required this.showBackButton,
    required this.canPopRoute,
    required this.onBack,
    required this.onSelectTab,
    this.skeletonize = false,
  });

  final int activeTab;
  final int mastersCount;
  final int investorsCount;
  final int availableCount;
  final bool showBackButton;
  final bool canPopRoute;
  final VoidCallback onBack;
  final ValueChanged<int> onSelectTab;
  final bool skeletonize;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    const labels = ['Manager', 'Investor', 'Available'];
    const icons = [
      LucideIcons.briefcaseBusiness,
      LucideIcons.usersRound,
      LucideIcons.layers,
    ];
    final counts = [mastersCount, investorsCount, availableCount];

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.subCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: c.isDark ? const Color(0xFF263750) : const Color(0xFFBFD5FF),
        ),
      ),
      child: MamSkeletonizer(
        enabled: skeletonize,
        child: Column(
          children: [
            Row(
              children: [
                if (showBackButton && canPopRoute) ...[
                  IconButton(
                    icon: Icon(LucideIcons.arrowLeft, color: c.text, size: 20),
                    onPressed: () {
                      AppHaptics.selectionClick();
                      onBack();
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    tooltip: 'Back',
                  ),
                  const SizedBox(width: 4),
                ],
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [MamColors.brandNavy, MamColors.brandBlue],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: MamColors.brandBlue.withValues(alpha: .28),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(
                    LucideIcons.briefcaseBusiness,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'MAM',
                          style: GoogleFonts.inter(
                            color: c.text,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Multi-Account Manager & Pooled Allocations',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.inter(
                          color: c.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: c.isDark
                    ? const Color(0xFF17243A)
                    : const Color(0xFFEAF1FC),
                borderRadius: BorderRadius.circular(13),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  for (var i = 0; i < labels.length; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: activeTab == i,
                        label: labels[i],
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () {
                              AppHaptics.selectionClick();
                              onSelectTab(i);
                            },
                            borderRadius: BorderRadius.circular(9),
                            splashColor: MamColors.brandBlue.withValues(
                              alpha: 0.15,
                            ),
                            highlightColor: MamColors.brandBlue.withValues(
                              alpha: 0.08,
                            ),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeInOutCubic,
                              constraints: const BoxConstraints(minHeight: 44),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                gradient: activeTab == i
                                    ? const LinearGradient(
                                        colors: [
                                          MamColors.brandBlue,
                                          MamColors.brandDeepBlue,
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      )
                                    : null,
                                color: activeTab == i
                                    ? null
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(9),
                                boxShadow: activeTab == i
                                    ? [
                                        BoxShadow(
                                          color: MamColors.brandBlue.withValues(
                                            alpha: 0.35,
                                          ),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    icons[i],
                                    size: 14,
                                    color: activeTab == i
                                        ? Colors.white
                                        : c.muted,
                                  ),
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      labels[i],
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.inter(
                                        color: activeTab == i
                                            ? Colors.white
                                            : c.text,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 5,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: activeTab == i
                                          ? Colors.white.withValues(alpha: 0.24)
                                          : c.border.withValues(alpha: 0.7),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '${counts[i]}',
                                      style: GoogleFonts.inter(
                                        color: activeTab == i
                                            ? Colors.white
                                            : c.muted,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
