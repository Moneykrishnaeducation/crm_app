import 'package:crm_app/app_notifications.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_modals.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:crm_app/widgets/pool_trades_modal.dart';
import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Management workspace for a MAM master strategy node.
class MamMasterNodeWorkspace extends StatefulWidget {
  const MamMasterNodeWorkspace({
    super.key,
    required this.master,
    this.showBackButton = true,
    this.onBack,
    this.onUpdate,
    this.onToggleMaster,
    this.onViewLiveOrders,
    this.onOpenManageInvestors,
    this.onOpenRiskSettings,
    this.onOpenDeposit,
    this.onOpenWithdraw,
  });

  final MamMasterAccount master;
  final bool showBackButton;
  final VoidCallback? onBack;
  final ValueChanged<MamMasterAccount>? onUpdate;
  final VoidCallback? onToggleMaster;
  final VoidCallback? onViewLiveOrders;
  final VoidCallback? onOpenManageInvestors;
  final VoidCallback? onOpenRiskSettings;
  final VoidCallback? onOpenDeposit;
  final VoidCallback? onOpenWithdraw;

  @override
  State<MamMasterNodeWorkspace> createState() => _MamMasterNodeWorkspaceState();
}

class _MamMasterNodeWorkspaceState extends State<MamMasterNodeWorkspace> {
  late MamMasterAccount _master;
  bool _profitSummaryLoading = false;
  String? _profitSummaryError;
  int _profitSummarySeq = 0;
  bool _settlementInProgress = false;
  bool _statusUpdating = false;

  @override
  void initState() {
    super.initState();
    _master = widget.master;
    _loadProfitSummary();
  }

  @override
  void didUpdateWidget(covariant MamMasterNodeWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.master != oldWidget.master) {
      final loginChanged = widget.master.login != oldWidget.master.login;
      _master = widget.master;
      if (loginChanged) {
        _profitSummarySeq++;
        _profitSummaryLoading = false;
        _profitSummaryError = null;
        _loadProfitSummary();
      }
    }
  }

  Future<void> _loadProfitSummary() async {
    if (_profitSummaryLoading) return;
    final seq = ++_profitSummarySeq;
    if (mounted) {
      setState(() {
        _profitSummaryLoading = true;
        _profitSummaryError = null;
      });
    } else {
      _profitSummaryLoading = true;
      _profitSummaryError = null;
    }

    try {
      final data = await AuthApi.instance.getMamProfitSummary(
        mamAccountId: _master.login,
      );
      if (!mounted || seq != _profitSummarySeq) return;
      final pending = mamDouble(data['pending_amount']);
      final settled = mamDouble(data['total_settled']);
      final trades = mamDouble(data['trade_count']).toInt();
      setState(() {
        _master.pendingWallet = pending;
        _master.pendingRelease = pending;
        _master.totalSettled = settled;
        _master.releasedPayout = settled;
        _master.tradesProcessed = trades;
        _profitSummaryLoading = false;
        _profitSummaryError = null;
      });
      widget.onUpdate?.call(_master);
    } catch (error) {
      debugPrint('Could not load MAM profit summary: $error');
      if (!mounted || seq != _profitSummarySeq) {
        if (seq == _profitSummarySeq) {
          _profitSummaryLoading = false;
        }
        return;
      }
      setState(() {
        _profitSummaryLoading = false;
        _profitSummaryError = mamRequestError(
          error,
          'Could not load profit wallet summary.',
        );
      });
    }
  }

  void _notifyUpdate() {
    if (mounted) {
      setState(() {});
    }
    widget.onUpdate?.call(_master);
  }

  Future<void> _toggleNodeStatus() async {
    if (widget.onToggleMaster != null) {
      AppHaptics.mediumImpact();
      widget.onToggleMaster!();
      return;
    }
    if (_statusUpdating) return;
    AppHaptics.selectionClick();
    final wasActive = _master.status == 'Active';
    setState(() => _statusUpdating = true);
    try {
      final response = await AuthApi.instance.setMamTradingEnabled(
        mamId: _master.login,
        enabled: !wasActive,
      );
      if (!mounted) return;
      AppHaptics.heavyImpact();
      final confirmed = AuthApi.canonicalMamTradingStatus(response);
      if (confirmed == null) {
        throw const AuthApiException(
          'The server did not confirm the MAM trading status.',
        );
      }
      setState(() {
        _master.status = confirmed ? 'Active' : 'Paused';
        _statusUpdating = false;
      });
      widget.onUpdate?.call(_master);
      showAppMessage(
        response['message']?.toString() ??
            (confirmed
                ? 'Master node resumed successfully.'
                : 'Master node paused successfully.'),
        type: AppFeedbackType.success,
      );
    } catch (error) {
      if (!mounted) return;
      AppHaptics.heavyImpact();
      setState(() => _statusUpdating = false);
      showAppMessage(
        mamRequestError(
          error,
          'Could not update the MAM master trading status.',
        ),
        type: AppFeedbackType.error,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // INTERACTIVE MODALS & ACTIONS
  // ---------------------------------------------------------------------------
  void _openDepositSheet() {
    AppHaptics.lightImpact();
    if (widget.onOpenDeposit != null) {
      widget.onOpenDeposit!();
      return;
    }
    openMamFundsPage(
      context,
      withdrawal: false,
      accountId: _master.login,
      accountLabel: '${_master.name} · Master ${_master.login}',
      onCompleted: () {
        _loadProfitSummary();
        widget.onUpdate?.call(_master);
      },
    );
  }

  void _openWithdrawSheet() {
    AppHaptics.lightImpact();
    if (widget.onOpenWithdraw != null) {
      widget.onOpenWithdraw!();
      return;
    }
    openMamFundsPage(
      context,
      withdrawal: true,
      accountId: _master.login,
      accountLabel: '${_master.name} · Master ${_master.login}',
      onCompleted: () {
        _loadProfitSummary();
        widget.onUpdate?.call(_master);
      },
    );
  }

  void _openAccountSettingsSheet() {
    AppHaptics.mediumImpact();
    showMamAccountSettingsSheet(
      context,
      master: _master,
      onUpdated: _notifyUpdate,
    );
  }

  void _openRiskSettingsSheet() {
    AppHaptics.mediumImpact();
    if (widget.onOpenRiskSettings != null) {
      widget.onOpenRiskSettings!();
      return;
    }
    showMamRiskSettingsSheet(
      context,
      master: _master,
      onUpdated: _notifyUpdate,
    );
  }

  void _openManageInvestorsSheet() {
    AppHaptics.lightImpact();
    if (widget.onOpenManageInvestors != null) {
      widget.onOpenManageInvestors!();
      return;
    }
    showMamManageInvestorsSheet(
      context,
      master: _master,
      onInvestorCountSynced: (count) {
        if (!mounted) return;
        setState(() => _master.investorsCount = count);
        widget.onUpdate?.call(_master);
      },
    );
  }

  void _openProfitSettlementSheet() {
    if (_settlementInProgress) return;
    AppHaptics.mediumImpact();
    showMamProfitSettlementSheet(
      context,
      master: _master,
      onTriggerSettlement: _executeProfitSettlement,
    );
  }

  Future<void> _executeProfitSettlement() async {
    if (_settlementInProgress) return;
    setState(() => _settlementInProgress = true);
    try {
      final response = await AuthApi.instance.triggerMamProfitSettlement(
        mamAccountId: _master.login,
      );
      if (!mounted) return;
      AppHaptics.lightImpact();
      await _loadProfitSummary();
      if (!mounted) return;
      AppHaptics.heavyImpact();
      showAppMessage(
        response['message']?.toString() ??
            response['detail']?.toString() ??
            'Settlement request completed. Wallet summary refreshed.',
        type: AppFeedbackType.success,
      );
    } finally {
      if (mounted) {
        setState(() => _settlementInProgress = false);
      }
    }
  }

  void _openPerformanceSheet() {
    AppHaptics.lightImpact();
    if (widget.onViewLiveOrders != null) {
      widget.onViewLiveOrders!();
      return;
    }
    PoolTradesModal.show(
      context,
      poolLogin: _master.login,
      poolName: _master.name,
      isManager: true,
    );
  }

  // ---------------------------------------------------------------------------
  // MAIN BUILD
  // ---------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);

    final showHeader = widget.showBackButton && widget.onBack != null;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 580),
            child: Column(
              children: [
                if (showHeader) _buildHeaderBar(c),
                Expanded(
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      14,
                      showHeader ? 4 : 10,
                      14,
                      90,
                    ),
                    children: [
                      _buildHeroBalanceCard(c),
                      const SizedBox(height: 14),
                      _buildSpecificationsCard(c),
                      const SizedBox(height: 14),
                      _buildSecurityCard(c),
                      const SizedBox(height: 14),
                      _buildProfitWalletCard(c),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBar(MamColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 14, 2),
      child: Row(
        children: [
          IconButton(
            onPressed: () {
              AppHaptics.selectionClick();
              widget.onBack?.call();
            },
            icon: Icon(LucideIcons.arrowLeft, color: c.text, size: 20),
            tooltip: 'Back',
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Master Node Workspace',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MamType.heading(
                    context,
                    size: 16,
                    weight: FontWeight.w800,
                    color: c.text,
                  ),
                ),
                Text(
                  'MT5 Master #${_master.login}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MamType.mono(
                    context,
                    size: 11,
                    weight: FontWeight.w600,
                    color: c.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. HERO BALANCE & ACTION CARD
  // ---------------------------------------------------------------------------
  Widget _buildHeroBalanceCard(MamColors c) {
    final isActive = _master.status == 'Active';
    final pendingText = _profitSummaryLoading
        ? '…'
        : (_profitSummaryError != null
              ? '—'
              : formatMamCurrency(_master.pendingRelease));
    final releasedText = _profitSummaryLoading
        ? '…'
        : (_profitSummaryError != null
              ? '—'
              : formatMamCurrency(_master.releasedPayout));

    return Container(
      decoration: MamDecorations.card(
        context,
        radius: 18,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            c.card,
            c.isDark ? const Color(0xFF142138) : const Color(0xFFF9FBFF),
          ],
        ),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Node Badge + Status Pill + Login ID Row
          Row(
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: c.blueLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.blueBorder),
                  ),
                  child: Text(
                    _master.name.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: MamType.label(
                      context,
                      size: 11.5,
                      weight: FontWeight.w800,
                      color: c.blue,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _statusPill(c, isActive),
              const Spacer(),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'ID: ${_master.login}',
                    style: MamType.mono(
                      context,
                      size: 12,
                      weight: FontWeight.w700,
                      color: c.muted,
                    ),
                  ),
                  AppCopyButton(
                    value: _master.login,
                    label: 'Master Login ID',
                    size: 14,
                    padding: const EdgeInsets.all(4),
                    color: c.muted,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // NET AVAILABLE BALANCE DISPLAY
          Text(
            'NET AVAILABLE BALANCE',
            style: MamType.label(
              context,
              size: 11,
              weight: FontWeight.w700,
              color: c.muted,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 4),

          // Responsive Balance & Action Controls Layout
          LayoutBuilder(
            builder: (context, constraints) {
              final isMobile = constraints.maxWidth < 440;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '\$${_master.balance.toStringAsFixed(2)} USD',
                      style: MamType.figure(
                        context,
                        size: 30,
                        weight: FontWeight.w900,
                        color: c.text,
                      ).copyWith(letterSpacing: -0.5),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Row 1: Primary Financial Actions
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: isMobile ? 46 : 44,
                          child: FilledButton.icon(
                            onPressed: _openDepositSheet,
                            icon: const Icon(LucideIcons.plus, size: 16),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Quick Fund',
                                maxLines: 1,
                                softWrap: false,
                                style: MamType.body(
                                  context,
                                  size: 13,
                                  weight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: MamColors.brandBlue,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: EdgeInsets.symmetric(
                                horizontal: isMobile ? 8 : 10,
                              ),
                              elevation: 0,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: isMobile ? 46 : 44,
                          child: OutlinedButton.icon(
                            onPressed: _openWithdrawSheet,
                            icon: Icon(
                              LucideIcons.arrowUpRight,
                              size: 16,
                              color: c.text,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Withdraw',
                                maxLines: 1,
                                softWrap: false,
                                style: MamType.body(
                                  context,
                                  size: 13,
                                  weight: FontWeight.w700,
                                  color: c.text,
                                ),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: c.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: EdgeInsets.symmetric(
                                horizontal: isMobile ? 8 : 10,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  // Row 2: Master Node Status & Pause/Resume Strip (visible on both mobile & wide layouts)
                  _buildMasterStatusStrip(c, isActive),
                  const SizedBox(height: 10),

                  // Row 3: Workspace Navigation Actions
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: isMobile ? 42 : 44,
                          child: OutlinedButton.icon(
                            onPressed: _openPerformanceSheet,
                            icon: Icon(
                              LucideIcons.barChart2,
                              size: isMobile ? 15 : 16,
                              color: c.text,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Performance',
                                maxLines: 1,
                                softWrap: false,
                                style: MamType.body(
                                  context,
                                  size: isMobile ? 12.5 : 13,
                                  weight: FontWeight.w700,
                                  color: c.text,
                                ),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: c.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: EdgeInsets.symmetric(
                                horizontal: isMobile ? 8 : 10,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: isMobile ? 42 : 44,
                          child: OutlinedButton.icon(
                            onPressed: _openManageInvestorsSheet,
                            icon: Icon(
                              LucideIcons.users,
                              size: isMobile ? 15 : 16,
                              color: c.text,
                            ),
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Investor Pool',
                                maxLines: 1,
                                softWrap: false,
                                style: MamType.body(
                                  context,
                                  size: isMobile ? 12.5 : 13,
                                  weight: FontWeight.w700,
                                  color: c.text,
                                ),
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: c.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              padding: EdgeInsets.symmetric(
                                horizontal: isMobile ? 8 : 10,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 16),

          // Metrics Grid
          Container(
            padding: const EdgeInsets.all(12),
            decoration: MamDecorations.subCard(context, radius: 14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _metricCell(
                        c,
                        'PENDING RELEASE',
                        pendingText,
                        valueColor: c.blue,
                      ),
                    ),
                    Container(width: 1, height: 32, color: c.subBorder),
                    Expanded(
                      child: _metricCell(
                        c,
                        'RELEASED PAYOUT',
                        releasedText,
                        valueColor: c.green,
                      ),
                    ),
                  ],
                ),
                Divider(height: 16, thickness: 1, color: c.subBorder),
                Row(
                  children: [
                    Expanded(
                      child: _metricCell(
                        c,
                        'PROFIT SHARE',
                        '${_master.profitShare.toStringAsFixed(2)}%',
                        valueColor: c.text,
                      ),
                    ),
                    if (_master.risk.trim().isNotEmpty) ...[
                      Container(width: 1, height: 32, color: c.subBorder),
                      Expanded(
                        child: _metricCell(
                          c,
                          'RISK PROFILE',
                          _master.risk,
                          valueColor: c.blue,
                        ),
                      ),
                    ],
                  ],
                ),
                if (_master.leverage.trim().isNotEmpty ||
                    _master.payout.trim().isNotEmpty) ...[
                  Divider(height: 16, thickness: 1, color: c.subBorder),
                  Row(
                    children: [
                      if (_master.leverage.trim().isNotEmpty)
                        Expanded(
                          child: _metricCell(
                            c,
                            'LEVERAGE',
                            _master.leverage,
                            valueColor: c.text,
                          ),
                        ),
                      if (_master.leverage.trim().isNotEmpty &&
                          _master.payout.trim().isNotEmpty)
                        Container(width: 1, height: 32, color: c.subBorder),
                      if (_master.payout.trim().isNotEmpty)
                        Expanded(
                          child: _metricCell(
                            c,
                            'PAYOUT FREQUENCY',
                            _master.payout,
                            valueColor: c.text,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusPill(MamColors c, bool isActive) {
    final color = isActive ? c.green : c.gold;
    final bgColor = isActive ? c.greenLight : c.goldLight;
    final borderColor = isActive ? c.greenBorder : c.goldBorder;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            isActive ? 'ACTIVE' : 'PAUSED',
            style: MamType.label(
              context,
              size: 10,
              weight: FontWeight.w800,
              color: color,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMasterStatusStrip(MamColors c, bool isActive) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isActive
            ? c.greenLight.withValues(alpha: 0.5)
            : c.goldLight.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: isActive ? c.greenBorder : c.goldBorder),
      ),
      child: Row(
        children: [
          Icon(
            isActive ? LucideIcons.radio : LucideIcons.pause,
            size: 16,
            color: isActive ? c.green : c.gold,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isActive ? 'Master Node Active' : 'Master Node Paused',
                  style: MamType.body(
                    context,
                    size: 12,
                    weight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
                Text(
                  isActive
                      ? 'Broadcasting orders to ${_master.investorsCount} followers'
                      : 'Broadcasting suspended by manager',
                  style: MamType.body(
                    context,
                    size: 10.5,
                    weight: FontWeight.w400,
                    color: c.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 36,
            child: OutlinedButton.icon(
              onPressed: _statusUpdating
                  ? null
                  : () {
                      AppHaptics.mediumImpact();
                      _toggleNodeStatus();
                    },
              icon: _statusUpdating
                  ? const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      isActive ? LucideIcons.pause : LucideIcons.play,
                      size: 13,
                      color: isActive ? c.gold : c.green,
                    ),
              label: Text(
                _statusUpdating ? 'Updating…' : (isActive ? 'Pause' : 'Resume'),
                style: MamType.body(
                  context,
                  size: 11.5,
                  weight: FontWeight.w700,
                  color: isActive ? c.gold : c.green,
                ),
              ),
              style: OutlinedButton.styleFrom(
                backgroundColor: c.card,
                side: BorderSide(
                  color: isActive ? c.goldBorder : c.greenBorder,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: const Size(0, 36),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricCell(
    MamColors c,
    String label,
    String value, {
    required Color valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              maxLines: 1,
              style: MamType.label(
                context,
                size: 10,
                weight: FontWeight.w700,
                color: c.muted,
                letterSpacing: 0.4,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    maxLines: 1,
                    softWrap: false,
                    style: MamType.figure(
                      context,
                      size: 13.5,
                      weight: FontWeight.w800,
                      color: valueColor,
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

  // ---------------------------------------------------------------------------
  // 3. CARD 1: MASTER SPECIFICATIONS
  // ---------------------------------------------------------------------------
  Widget _buildSpecificationsCard(MamColors c) {
    return Container(
      decoration: MamDecorations.card(context, radius: 16),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.cpu, size: 18, color: c.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Master Specifications',
                      style: MamType.heading(
                        context,
                        size: 15,
                        weight: FontWeight.w800,
                        color: c.text,
                      ),
                    ),
                    Text(
                      'MetaTrader 5 node specifications',
                      style: MamType.body(
                        context,
                        size: 11,
                        weight: FontWeight.w400,
                        color: c.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: c.border),
          const SizedBox(height: 8),
          _specRow(c, 'Account Name', _master.name),
          _specRow(c, 'Master Login ID', _master.login, copyable: true),
          _specRow(c, 'Trading Platform', _master.tradingPlatform),
          _specRow(c, 'Server', _master.server, copyable: true),
          _specRow(
            c,
            'Payout Cycle',
            _master.payout.trim().isEmpty ? '—' : _master.payout.toLowerCase(),
          ),
          _specRow(c, 'Algo Trading', _master.algoTrading),
          _specRow(c, 'Current Leverage', mamLeverageText(_master.leverage)),
        ],
      ),
    );
  }

  Widget _specRow(
    MamColors c,
    String label,
    String value, {
    bool copyable = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: MamType.body(
              context,
              size: 12,
              weight: FontWeight.w400,
              color: c.muted,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: MamType.body(
                      context,
                      size: 12.5,
                      weight: FontWeight.w700,
                      color: c.text,
                    ),
                  ),
                ),
                if (copyable && value.trim().isNotEmpty && value != '—') ...[
                  const SizedBox(width: 6),
                  AppCopyButton(
                    value: value,
                    label: label,
                    size: 13,
                    padding: const EdgeInsets.all(2),
                    color: c.blue,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 4. CARD 2: SECURITY & CREDENTIALS
  // ---------------------------------------------------------------------------
  Widget _buildSecurityCard(MamColors c) {
    return Container(
      decoration: MamDecorations.card(context, radius: 16),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.shieldCheck, size: 18, color: c.blue),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Security & Credentials',
                      style: MamType.heading(
                        context,
                        size: 15,
                        weight: FontWeight.w800,
                        color: c.text,
                      ),
                    ),
                    Text(
                      'Investor password & MT5 keys',
                      style: MamType.body(
                        context,
                        size: 11,
                        weight: FontWeight.w400,
                        color: c.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Box 1: INVESTOR READ-ONLY CREDENTIALS
          Container(
            padding: const EdgeInsets.all(12),
            decoration: MamDecorations.subCard(context, radius: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'INVESTOR READ-ONLY CREDENTIALS',
                  style: MamType.label(
                    context,
                    size: 11,
                    weight: FontWeight.w800,
                    color: c.text,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Manage investor read-only password and MT5 node keys securely.',
                  style: MamType.body(
                    context,
                    size: 11.5,
                    weight: FontWeight.w400,
                    color: c.muted,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: FilledButton.icon(
                    onPressed: _openAccountSettingsSheet,
                    icon: const Icon(LucideIcons.keyRound, size: 15),
                    label: Text(
                      'Master Security & Settings',
                      style: MamType.body(
                        context,
                        size: 12.5,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: c.navy,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Box 2: RISK & LEVERAGE CONFIGURATION
          Container(
            padding: const EdgeInsets.all(12),
            decoration: MamDecorations.subCard(context, radius: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RISK & LEVERAGE CONFIGURATION',
                  style: MamType.label(
                    context,
                    size: 11,
                    weight: FontWeight.w800,
                    color: c.text,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Current master leverage: ${mamLeverageText(_master.leverage)}. Update the leverage supported by your MT5 account.',
                  style: MamType.body(
                    context,
                    size: 11.5,
                    weight: FontWeight.w400,
                    color: c.muted,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: _openRiskSettingsSheet,
                    icon: const Icon(LucideIcons.slidersHorizontal, size: 15),
                    label: Text(
                      'Configure Leverage',
                      style: MamType.body(
                        context,
                        size: 12,
                        weight: FontWeight.w700,
                        color: c.blue,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.blue,
                      side: BorderSide(color: c.blue.withValues(alpha: 0.3)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 6. CARD 4: PROFIT SHARE WALLET & SETTLEMENTS
  // ---------------------------------------------------------------------------
  Widget _buildProfitWalletCard(MamColors c) {
    final pendingLabel = _profitSummaryError != null
        ? '—'
        : formatMamCurrency(_master.pendingWallet);
    final settledLabel = _profitSummaryError != null
        ? '—'
        : formatMamCurrency(_master.totalSettled);
    final tradesLabel = _profitSummaryError != null
        ? '—'
        : '${_master.tradesProcessed}';

    return Container(
      decoration: MamDecorations.card(context, radius: 16),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profit Share Wallet & Settlements',
                      style: MamType.heading(
                        context,
                        size: 15,
                        weight: FontWeight.w800,
                        color: c.text,
                      ),
                    ),
                    Text(
                      'Manage and trigger performance fee distributions',
                      style: MamType.body(
                        context,
                        size: 11,
                        weight: FontWeight.w400,
                        color: c.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: 44,
                child: FilledButton.icon(
                  onPressed: _settlementInProgress
                      ? null
                      : _openProfitSettlementSheet,
                  icon: const Icon(LucideIcons.zap, size: 14),
                  label: Text(
                    'Trigger Settlement',
                    style: MamType.body(
                      context,
                      size: 12,
                      weight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: MamColors.brandBlue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_profitSummaryError != null && !_profitSummaryLoading) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: c.redLight,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.redBorder),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.circleAlert, size: 16, color: c.red),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _profitSummaryError!,
                      style: MamType.body(
                        context,
                        size: 11.5,
                        weight: FontWeight.w600,
                        color: c.text,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      AppHaptics.selectionClick();
                      _loadProfitSummary();
                    },
                    icon: const Icon(LucideIcons.refreshCw, size: 13),
                    label: const Text('Retry'),
                    style: TextButton.styleFrom(
                      foregroundColor: c.red,
                      minimumSize: const Size(0, 32),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          AppSkeletonizer(
            enabled: _profitSummaryLoading,
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: MamDecorations.subCard(context, radius: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'PENDING WALLET',
                          style: MamType.label(
                            context,
                            size: 9.5,
                            weight: FontWeight.w700,
                            color: c.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _profitSummaryLoading ? r'$0.00' : pendingLabel,
                          style: MamType.figure(
                            context,
                            size: 15,
                            weight: FontWeight.w800,
                            color: c.blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: MamDecorations.subCard(context, radius: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TOTAL SETTLED',
                          style: MamType.label(
                            context,
                            size: 9.5,
                            weight: FontWeight.w700,
                            color: c.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _profitSummaryLoading ? r'$0.00' : settledLabel,
                          style: MamType.figure(
                            context,
                            size: 15,
                            weight: FontWeight.w800,
                            color: c.green,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: MamDecorations.subCard(context, radius: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TRADES PROCESSED',
                          style: MamType.label(
                            context,
                            size: 9.5,
                            weight: FontWeight.w700,
                            color: c.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _profitSummaryLoading ? '00' : tradesLabel,
                          style: MamType.figure(
                            context,
                            size: 15,
                            weight: FontWeight.w800,
                            color: c.text,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
