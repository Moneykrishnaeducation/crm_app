import 'dart:async';

import 'package:crm_app/app_notifications.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_investor_live_positions_page.dart';
import 'package:crm_app/pages/mam/widgets/mam_modals.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Workspace page for managing an investor's MAM copy-trading account.
class MamInvestorPage extends StatefulWidget {
  const MamInvestorPage({
    super.key,
    this.onBack,
    this.onExploreAvailable,
    this.showBackButton = true,
    this.initialAccountId,
    this.initialAccountDetails,
    this.onAccountUpdated,
    this.onOpenDeposit,
    this.onOpenWithdraw,
  });

  final VoidCallback? onBack;
  final VoidCallback? onExploreAvailable;
  final bool showBackButton;
  final String? initialAccountId;
  final Map<String, dynamic>? initialAccountDetails;
  final ValueChanged<MamInvestorAccount>? onAccountUpdated;
  final MamFundsRedirectCallback? onOpenDeposit;
  final MamFundsRedirectCallback? onOpenWithdraw;

  @override
  State<MamInvestorPage> createState() => _MamInvestorPageState();
}

class _MamInvestorPageState extends State<MamInvestorPage> {
  late List<InvestorAccountData> _accounts;
  late int _selectedAccountIndex;
  bool _isAccountLoading = false;
  bool _isCopyToggleLoading = false;
  bool _loadingCopyConfig = false;
  int? _investorOpenTradeCount;
  int? _masterOpenTradeCount;
  double? _tradeWinRate;
  bool _hasTradePatternData = false;
  bool _isTradeOverviewLoading = false;
  String? _tradeOverviewError;

  @override
  void initState() {
    super.initState();
    _selectedAccountIndex = 0;
    final details = widget.initialAccountDetails;
    if (details != null) {
      _accounts = [_accountDataFromDetails(details)];
      _refreshTradeOverview();
    } else {
      _accounts = [];
      final accountId = widget.initialAccountId?.trim() ?? '';
      if (accountId.isNotEmpty) {
        unawaited(_loadAccountById(accountId));
      }
    }
  }

  @override
  void didUpdateWidget(covariant MamInvestorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final details = widget.initialAccountDetails;
    final accountId = widget.initialAccountId?.trim() ?? '';
    final oldAccountId = oldWidget.initialAccountId?.trim() ?? '';

    if (details != null) {
      final detailsChanged = !mapEquals(
        details,
        oldWidget.initialAccountDetails,
      );
      final idChanged = accountId != oldAccountId;
      if (idChanged || detailsChanged) {
        final previous = _accounts.isNotEmpty ? _currentAccount : null;
        final next = _accountDataFromDetails(details, existing: previous);
        final switchedAccount =
            previous == null || previous.accountId != next.accountId;
        setState(() {
          _accounts = [next];
          _selectedAccountIndex = 0;
          _isAccountLoading = false;
          if (switchedAccount) {
            _investorOpenTradeCount = null;
            _masterOpenTradeCount = null;
            _tradeWinRate = null;
            _hasTradePatternData = false;
            _tradeOverviewError = null;
          }
        });
        if (switchedAccount) {
          unawaited(_refreshTradeOverview());
        }
      }
      return;
    }

    if (accountId.isNotEmpty) {
      if (accountId != oldAccountId ||
          oldWidget.initialAccountDetails != null ||
          _accounts.isEmpty) {
        setState(() {
          _accounts = [];
          _selectedAccountIndex = 0;
          _investorOpenTradeCount = null;
          _masterOpenTradeCount = null;
          _tradeWinRate = null;
          _hasTradePatternData = false;
          _tradeOverviewError = null;
        });
        unawaited(_loadAccountById(accountId));
      }
      return;
    }

    if (oldWidget.initialAccountDetails != null || oldAccountId.isNotEmpty) {
      setState(() {
        _accounts = [];
        _selectedAccountIndex = 0;
        _isAccountLoading = false;
        _investorOpenTradeCount = null;
        _masterOpenTradeCount = null;
        _tradeWinRate = null;
        _hasTradePatternData = false;
        _tradeOverviewError = null;
      });
    }
  }

  InvestorAccountData _accountDataFromDetails(
    Map<String, dynamic> details, {
    InvestorAccountData? existing,
  }) {
    final accountId = mamText(
      mamFirstValue(details, const [
            'accountId',
            'trading_account_id',
            'account_id',
            'id',
          ]) ??
          widget.initialAccountId,
    );
    final sameExisting = existing != null && existing.accountId == accountId
        ? existing
        : null;

    final masterId = mamText(details['master_account_id']);
    final status = mamText(details['status']).toLowerCase();
    final rawCopyPermission = details['investor_allow_copy'];
    final hasRawMode =
        details.containsKey('copy_mode') ||
        details.containsKey('copy_multiplier_mode');
    final rawCopyMode = mamText(
      mamFirstValue(details, const ['copy_mode', 'copy_multiplier_mode']),
    ).toLowerCase();

    final String initialScalingMethod;
    if (hasRawMode && rawCopyMode.isNotEmpty) {
      initialScalingMethod =
          rawCopyMode == 'fixed_multiple' || rawCopyMode == 'fixed'
          ? 'FIXED RATIO'
          : 'BALANCE RATIO';
    } else {
      initialScalingMethod = sameExisting?.scalingMethod ?? 'BALANCE RATIO';
    }

    final parsedCopyFactor = parseMamDouble(
      mamFirstValue(details, const ['copy_factor', 'fixed_copy_multiplier']),
    );
    final initialCopyFactor = parsedCopyFactor != null && parsedCopyFactor > 0
        ? parsedCopyFactor
        : (sameExisting?.multiplicationFactor ?? 1.0);

    final hasDualTrade = details.containsKey('dual_trade_enabled');
    final initialOrderCloning = hasDualTrade
        ? mamApiBool(details['dual_trade_enabled'])
        : (sameExisting?.orderCloning ?? false);

    final hasMultiTrade = details.containsKey('multi_trade_count');
    final initialCloneCount = hasMultiTrade
        ? (parseMamDouble(details['multi_trade_count'])?.toInt() ?? 1).clamp(
            1,
            5,
          )
        : (sameExisting?.cloneCount ?? 1);

    final initialCopyEnabled = rawCopyPermission != null
        ? mamApiBool(rawCopyPermission)
        : (status == 'copying' || status == 'running' || status == 'active');

    final rawAlias = mamInvestmentDisplayName(
      mamText(mamFirstValue(details, const ['name', 'mam_account_name'])),
    );
    final riskLevel = mamText(
      mamFirstValue(details, const ['risk_level', 'riskLevel']),
    );
    final leverage = mamText(
      mamFirstValue(details, const ['leverage', 'package_leverage']),
    );

    return InvestorAccountData(
      accountId: accountId,
      masterAccountId: masterId,
      alias: rawAlias.isEmpty ? 'MAM Investment $accountId' : rawAlias,
      platform: 'MetaTrader 5 (MT5)',
      server: 'VTIndex-MT5',
      balance: mamDouble(
        mamFirstValue(details, const ['current_balance', 'balance']),
      ),
      totalProfit: mamDouble(
        mamFirstValue(details, const ['profit', 'total_profit']),
      ),
      profitShare: mamDouble(
        mamFirstValue(details, const [
          'profit_share',
          'profit_sharing_percentage',
          'profit_sharing',
        ]),
      ),
      riskLevel: riskLevel.isEmpty ? '—' : riskLevel,
      leverage: leverage.isEmpty ? '—' : leverage,
      isCopying: initialCopyEnabled,
      scalingMethod: initialScalingMethod,
      multiplicationFactor: initialCopyFactor,
      orderCloning: initialOrderCloning,
      cloneCount: initialCloneCount,
    );
  }

  InvestorAccountData _accountDataFromModel(MamInvestorAccount model) {
    final normalizedMode = model.copyMode.trim().toLowerCase();
    return InvestorAccountData(
      accountId: model.accountId,
      masterAccountId: model.masterAccountId,
      alias: model.alias,
      platform: 'MetaTrader 5 (MT5)',
      server: 'VTIndex-MT5',
      balance: model.balance,
      totalProfit: model.totalProfit,
      profitShare: model.profitShare,
      riskLevel: model.riskLevel.trim().isEmpty ? '—' : model.riskLevel,
      leverage: model.leverage.trim().isEmpty ? '—' : model.leverage,
      isCopying: model.isCopying,
      scalingMethod:
          normalizedMode == 'fixed_multiple' || normalizedMode == 'fixed'
          ? 'FIXED RATIO'
          : 'BALANCE RATIO',
      multiplicationFactor: model.copyFactor > 0 ? model.copyFactor : 1.0,
      orderCloning: model.dualTradeEnabled,
      cloneCount: model.multiTradeCount.clamp(1, 5),
    );
  }

  MamInvestorAccount _toMamInvestorAccount(InvestorAccountData acc) {
    return MamInvestorAccount(
      accountId: acc.accountId,
      alias: acc.alias,
      masterAccountId: acc.masterAccountId,
      balance: acc.balance,
      totalProfit: acc.totalProfit,
      profitShare: acc.profitShare,
      isCopying: acc.isCopying,
      riskLevel: acc.riskLevel.trim() == '—' ? '' : acc.riskLevel,
      leverage: acc.leverage.trim() == '—' ? '' : acc.leverage,
      copyMode: acc.scalingMethod == 'FIXED RATIO'
          ? 'fixed_multiple'
          : 'balance_ratio',
      copyFactor: acc.multiplicationFactor,
      dualTradeEnabled: acc.orderCloning,
      multiTradeCount: acc.cloneCount,
      investorAllowCopy: acc.isCopying,
    );
  }

  Future<void> _loadAccountById(String accountId) async {
    if (mounted) {
      setState(() => _isAccountLoading = true);
    }
    try {
      final response = await AuthApi.instance.getUserMamInvestments(
        pageSize: 50,
      );
      final rows = extractMamRows(response);
      Map<String, dynamic>? matched;
      for (final item in rows) {
        final id = mamText(
          mamFirstValue(item, const [
            'accountId',
            'trading_account_id',
            'account_id',
            'id',
          ]),
        );
        if (id == accountId) {
          matched = item;
          break;
        }
      }
      if (!mounted) return;
      if (matched != null) {
        final model = mamInvestorAccountFromMap(matched);
        final data = _accountDataFromModel(model);
        setState(() {
          _accounts = [data];
          _selectedAccountIndex = 0;
          _isAccountLoading = false;
        });
        widget.onAccountUpdated?.call(model);
        unawaited(_refreshTradeOverview());
      } else {
        setState(() {
          _accounts = [];
          _isAccountLoading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _isAccountLoading = false);
    }
  }

  List<Map<String, dynamic>> _extractPositions(dynamic response) {
    if (response is List) {
      return response
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
    }
    if (response is Map) {
      final data = response['data'];
      final raw =
          response['positions'] ?? (data is Map ? data['positions'] : null);
      if (raw is List) {
        return raw
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .toList();
      }
    }
    return const [];
  }

  Future<void> _refreshTradeOverview() async {
    if (_accounts.isEmpty) return;
    final acc = _currentAccount;
    if (mounted) {
      setState(() {
        _isTradeOverviewLoading = true;
        _tradeOverviewError = null;
      });
    }
    try {
      final investorFuture = AuthApi.instance.getOpenPositions(acc.accountId);
      final masterFuture = acc.masterAccountId.isEmpty
          ? Future<Map<String, dynamic>>.value({'positions': <dynamic>[]})
          : AuthApi.instance.getPammOpenPositions(
              acc.masterAccountId,
              isManager: true,
            );
      final patternFuture = AuthApi.instance.getTradePatternAnalysis(
        acc.accountId,
      );
      final results = await Future.wait<dynamic>([
        investorFuture.then<dynamic>((value) => value).catchError((_) => null),
        masterFuture.then<dynamic>((value) => value).catchError((_) => null),
        patternFuture.then<dynamic>((value) => value).catchError((_) => null),
      ]);
      final investorPositions = results[0] == null
          ? null
          : _extractPositions(results[0]);
      final masterPositions = results[1] == null
          ? null
          : _extractPositions(results[1]);
      final patterns = results[2] as List<Map<String, dynamic>>?;
      var count = 0;
      var wins = 0;
      for (final item in patterns ?? const <Map<String, dynamic>>[]) {
        count += int.tryParse((item['count'] ?? 0).toString()) ?? 0;
        wins += int.tryParse((item['win_count'] ?? 0).toString()) ?? 0;
      }
      if (!mounted) return;
      final allFailed =
          results[0] == null && results[1] == null && results[2] == null;
      setState(() {
        _investorOpenTradeCount = investorPositions?.length;
        _masterOpenTradeCount = masterPositions?.length;
        _hasTradePatternData = results[2] != null;
        _tradeWinRate = count > 0 ? wins * 100 / count : null;
        _isTradeOverviewLoading = false;
        _tradeOverviewError = allFailed
            ? 'Could not load live trade metrics.'
            : null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isTradeOverviewLoading = false;
          _tradeOverviewError = 'Could not load live trade metrics.';
        });
      }
    }
  }

  Future<void> _toggleCopying(InvestorAccountData account) async {
    if (_isCopyToggleLoading) return;
    AppHaptics.selectionClick();
    final enableCopying = !account.isCopying;

    setState(() => _isCopyToggleLoading = true);
    try {
      await AuthApi.instance.setMamInvestorCopying(
        accountId: account.accountId,
        enabled: enableCopying,
      );

      if (!mounted) return;
      setState(() {
        account.isCopying = enableCopying;
        _isCopyToggleLoading = false;
      });
      widget.onAccountUpdated?.call(_toMamInvestorAccount(account));
      showAppMessage(
        enableCopying
            ? 'Trade copying resumed for Account ${account.accountId}'
            : 'Trade copying paused for Account ${account.accountId}',
        type: AppFeedbackType.success,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isCopyToggleLoading = false);
      showAppMessage(
        mamRequestError(
          error,
          'Could not ${enableCopying ? 'resume' : 'pause'} trade copying. Please try again.',
        ),
        type: AppFeedbackType.error,
      );
    }
  }

  InvestorAccountData get _currentAccount => _accounts[_selectedAccountIndex];
  MamColors get _c => MamColors.of(context);

  String _displayRiskLevel(String riskLevel) {
    final trimmed = riskLevel.trim();
    return trimmed.isEmpty ? '—' : trimmed;
  }

  Future<void> _copyToClipboard(String text, String label) {
    return copyMamValue(context, text, label: '$label copied: $text');
  }

  @override
  Widget build(BuildContext context) {
    final canGoBack =
        widget.showBackButton &&
        (widget.onBack != null || Navigator.canPop(context));

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                if (canGoBack)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () {
                            AppHaptics.selectionClick();
                            if (widget.onBack != null) {
                              widget.onBack!();
                            } else {
                              Navigator.maybePop(context);
                            }
                          },
                          icon: Icon(
                            LucideIcons.arrowLeft,
                            color: _c.text,
                            size: 20,
                          ),
                          tooltip: 'Back',
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            _accounts.isNotEmpty
                                ? _currentAccount.alias
                                : 'MAM Investor Account',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MamType.heading(
                              context,
                              size: 16,
                              weight: FontWeight.w800,
                              color: _c.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Expanded(
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: _isAccountLoading && _accounts.isEmpty
                        ? [_buildLoadingSkeleton()]
                        : _accounts.isEmpty
                        ? [_buildEmptyInvestorState()]
                        : [
                            _buildHeroBalanceCard(_currentAccount),
                            const SizedBox(height: 12),
                            _buildAllocationSpecificationsCard(),
                            const SizedBox(height: 12),
                            _buildSecurityCredentialsCard(),
                            const SizedBox(height: 12),
                            _buildLiveOrdersTradesCard(),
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

  Widget _buildLoadingSkeleton() {
    final sample = InvestorAccountData(
      accountId: '9042101',
      masterAccountId: '8401001',
      alias: 'Alpha Quant Yield Investment',
      platform: 'MetaTrader 5 (MT5)',
      server: 'VTIndex-MT5',
      balance: 12500.00,
      totalProfit: 1840.50,
      profitShare: 20.0,
      riskLevel: 'Medium',
      leverage: '1:500',
    );
    return AppSkeletonizer(
      enabled: true,
      child: Column(
        children: [
          _buildHeroBalanceCard(sample),
          const SizedBox(height: 12),
          Container(height: 220, decoration: MamDecorations.card(context)),
        ],
      ),
    );
  }

  Widget _buildEmptyInvestorState() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 72),
      padding: const EdgeInsets.all(24),
      decoration: MamDecorations.card(context, radius: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: _c.blueLight,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(LucideIcons.wallet, color: _c.blue, size: 27),
          ),
          const SizedBox(height: 16),
          Text(
            'Investment account details unavailable',
            textAlign: TextAlign.center,
            style: MamType.heading(
              context,
              size: 16,
              weight: FontWeight.w800,
              color: _c.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'The account was created, but its latest details have not loaded yet. Return to MAM accounts and refresh the investment list.',
            textAlign: TextAlign.center,
            style: MamType.body(
              context,
              size: 12,
              color: _c.muted,
              height: 1.5,
            ),
          ),
          if (widget.onExploreAvailable != null) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: () {
                  AppHaptics.selectionClick();
                  widget.onExploreAvailable?.call();
                },
                child: const Text('BACK TO MAM ACCOUNTS'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 2. HERO BALANCE CARD
  // ---------------------------------------------------------------------------
  Widget _buildHeroBalanceCard([InvestorAccountData? account]) {
    final acc = account ?? _currentAccount;
    final profitColor = acc.totalProfit >= 0 ? _c.green : _c.red;

    Widget metric(String label, String value, {Color? color}) {
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MamType.label(
                context,
                size: 9,
                weight: FontWeight.w700,
                color: _c.muted,
                letterSpacing: .35,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: MamType.figure(
                context,
                size: 14,
                weight: FontWeight.w800,
                color: color ?? _c.text,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: MamDecorations.card(context, radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  acc.alias.isEmpty
                      ? 'MAM INVESTMENT'
                      : acc.alias.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MamType.label(
                    context,
                    size: 10.5,
                    weight: FontWeight.w800,
                    color: _c.blue,
                    letterSpacing: .35,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () => _copyToClipboard(acc.accountId, 'Account ID'),
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 5,
                    horizontal: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'ID: ${acc.accountId}',
                        style: MamType.mono(
                          context,
                          size: 10,
                          weight: FontWeight.w600,
                          color: _c.muted,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(LucideIcons.copy, size: 12, color: _c.muted),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Text(
            'NET AVAILABLE BALANCE',
            style: MamType.label(
              context,
              size: 9,
              weight: FontWeight.w700,
              color: _c.muted,
              letterSpacing: .5,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            alignment: Alignment.centerLeft,
            fit: BoxFit.scaleDown,
            child: Text(
              '\$ ${acc.balance.toStringAsFixed(2)} USD',
              style: MamType.figure(
                context,
                size: 29,
                weight: FontWeight.w900,
                color: _c.text,
              ).copyWith(letterSpacing: -.6),
            ),
          ),
          const SizedBox(height: 13),
          Divider(height: 1, color: _c.border),
          const SizedBox(height: 12),
          Row(
            children: [
              metric(
                'Total profit',
                '\$ ${acc.totalProfit.toStringAsFixed(2)}',
                color: profitColor,
              ),
              Container(width: 1, height: 30, color: _c.border),
              const SizedBox(width: 14),
              metric(
                'Profit share',
                '${acc.profitShare.toStringAsFixed(0)}%',
                color: _c.blue,
              ),
              Container(width: 1, height: 30, color: _c.border),
              const SizedBox(width: 14),
              metric('Risk level', _displayRiskLevel(acc.riskLevel)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: FilledButton.icon(
                    onPressed: _openDepositModal,
                    icon: const Icon(LucideIcons.plus, size: 15),
                    label: const Text('Deposit'),
                    style: FilledButton.styleFrom(
                      backgroundColor: MamColors.brandBlue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      textStyle: MamType.body(
                        context,
                        size: 12,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: OutlinedButton.icon(
                    onPressed: _openWithdrawModal,
                    icon: Icon(
                      LucideIcons.arrowUpRight,
                      size: 15,
                      color: _c.text,
                    ),
                    label: Text(
                      'Withdraw',
                      style: MamType.body(
                        context,
                        size: 12,
                        weight: FontWeight.w700,
                        color: _c.text,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: _c.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: acc.isCopying ? _c.greenLight : _c.goldLight,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: acc.isCopying ? _c.greenBorder : _c.goldBorder,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    acc.isCopying
                        ? 'Trade copying active'
                        : 'Trade copying paused',
                    style: MamType.body(
                      context,
                      size: 11,
                      weight: FontWeight.w700,
                      color: _c.text,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _isCopyToggleLoading
                      ? null
                      : () => _toggleCopying(acc),
                  style: TextButton.styleFrom(
                    foregroundColor: acc.isCopying ? _c.gold : _c.green,
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: _isCopyToggleLoading
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: _c.blue,
                          ),
                        )
                      : Text(acc.isCopying ? 'Pause' : 'Resume'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 3. CARD 1: ALLOCATION SPECIFICATIONS
  // ---------------------------------------------------------------------------
  Widget _buildAllocationSpecificationsCard() {
    final acc = _currentAccount;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: MamDecorations.card(context, radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ACCOUNT DETAILS',
            style: MamType.label(
              context,
              size: 12,
              weight: FontWeight.w800,
              color: _c.text,
              letterSpacing: .45,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Investment account information',
            style: MamType.body(
              context,
              size: 10.5,
              weight: FontWeight.w400,
              color: _c.muted,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            decoration: MamDecorations.subCard(context, radius: 11),
            child: Column(
              children: [
                _specRow('Account ID', acc.accountId, copyable: true),
                _specDivider(),
                _specRow(
                  'Master Account ID',
                  acc.masterAccountId.trim().isEmpty
                      ? '—'
                      : acc.masterAccountId,
                  copyable: acc.masterAccountId.trim().isNotEmpty,
                ),
                _specDivider(),
                _specRow('Account Alias', acc.alias),
                _specDivider(),
                _specRow('Trading Platform', acc.platform),
                _specDivider(),
                _specRow('Risk Level', _displayRiskLevel(acc.riskLevel)),
                _specDivider(),
                _specRow('Leverage', mamLeverageText(acc.leverage)),
                _specDivider(),
                _specRow(
                  'Status',
                  acc.isCopying ? 'Active Copying' : 'Copying Paused',
                  isBadge: true,
                  badgeColor: acc.isCopying ? _c.green : _c.gold,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _specDivider() =>
      Divider(height: 1, thickness: 1, color: _c.subBorder);

  Widget _specRow(
    String label,
    String value, {
    bool copyable = false,
    bool isBadge = false,
    Color? badgeColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: MamType.body(
              context,
              size: 12,
              weight: FontWeight.w600,
              color: _c.muted,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (isBadge)
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: (badgeColor ?? _c.green).withValues(
                          alpha: _c.isDark ? 0.2 : 0.1,
                        ),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: (badgeColor ?? _c.green).withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: badgeColor ?? _c.green,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MamType.body(
                                context,
                                size: 11,
                                weight: FontWeight.w700,
                                color: badgeColor ?? _c.green,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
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
                        color: _c.text,
                      ),
                    ),
                  ),
                if (copyable) ...[
                  const SizedBox(width: 6),
                  InkWell(
                    onTap: () => _copyToClipboard(value, label),
                    borderRadius: BorderRadius.circular(6),
                    child: Container(
                      constraints: const BoxConstraints(
                        minHeight: 44,
                        minWidth: 44,
                      ),
                      alignment: Alignment.center,
                      child: Icon(LucideIcons.copy, size: 14, color: _c.blue),
                    ),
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
  Widget _buildSecurityCredentialsCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: MamDecorations.card(context, radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _c.greenLight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _c.greenBorder),
                ),
                child: Icon(LucideIcons.shieldCheck, color: _c.green, size: 18),
              ),
              const SizedBox(width: 10),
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
                        color: _c.text,
                      ),
                    ),
                    Text(
                      'Investor sub-account credentials',
                      style: MamType.body(
                        context,
                        size: 11,
                        weight: FontWeight.w400,
                        color: _c.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Sub-card 1: Investor Password Settings
          Container(
            padding: const EdgeInsets.all(14),
            decoration: MamDecorations.subCard(context, radius: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(LucideIcons.keyRound, size: 16, color: _c.blue),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TERMINAL ACCESS CREDENTIALS',
                            style: MamType.label(
                              context,
                              size: 10.5,
                              weight: FontWeight.w800,
                              color: _c.muted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Update your investor terminal password anytime. This does not interfere with the master manager\'s trade execution.',
                            style: MamType.body(
                              context,
                              size: 11.5,
                              weight: FontWeight.w400,
                              color: _c.text,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: _openInvestorPasswordModal,
                    icon: Icon(LucideIcons.settings, size: 15, color: _c.text),
                    label: Text(
                      'Investor Password Settings',
                      style: MamType.body(
                        context,
                        size: 12.5,
                        weight: FontWeight.w700,
                        color: _c.text,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: _c.border),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Sub-card 2: Multiplier Scaling
          Container(
            padding: const EdgeInsets.all(14),
            decoration: MamDecorations.subCard(context, radius: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(LucideIcons.sliders, size: 16, color: _c.gold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'MULTIPLIER SCALING',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: MamType.label(
                                    context,
                                    size: 10.5,
                                    weight: FontWeight.w800,
                                    color: _c.muted,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: _c.goldLight,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: _c.goldBorder),
                                ),
                                child: Text(
                                  _currentAccount.scalingMethod ==
                                          'BALANCE RATIO'
                                      ? 'Balance Ratio'
                                      : '${_currentAccount.multiplicationFactor.toStringAsFixed(2)}x Ratio',
                                  style: MamType.body(
                                    context,
                                    size: 9.5,
                                    weight: FontWeight.w700,
                                    color: _c.gold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Customize proportional trade volume or enable multi-order execution cloning.',
                            style: MamType.body(
                              context,
                              size: 11.5,
                              weight: FontWeight.w400,
                              color: _c.text,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    onPressed: _loadingCopyConfig ? null : _openScalingModal,
                    icon: _loadingCopyConfig
                        ? SizedBox(
                            width: 15,
                            height: 15,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: _c.blue,
                            ),
                          )
                        : Icon(
                            LucideIcons.arrowLeftRight,
                            size: 15,
                            color: _c.blue,
                          ),
                    label: Text(
                      _loadingCopyConfig
                          ? 'Loading Copy Config...'
                          : 'Edit Copy Multipliers',
                      style: MamType.body(
                        context,
                        size: 12.5,
                        weight: FontWeight.w700,
                        color: _c.blue,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(color: _c.blueBorder),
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
  // 5. CARD 3: LIVE ORDERS & TRADES
  // ---------------------------------------------------------------------------
  Widget _buildLiveOrdersTradesCard() {
    final tiles = <Widget>[];
    if (_investorOpenTradeCount != null) {
      tiles.add(
        _tradeNavTile(
          icon: LucideIcons.barChart2,
          iconColor: _c.blue,
          title: 'Investor Live Trades',
          subtitle: 'Your open positions & floating P&L',
          badgeText: _isTradeOverviewLoading
              ? 'Loading'
              : '$_investorOpenTradeCount Open',
          badgeColor: _c.green,
          onTap: _openLiveTradesSheet,
        ),
      );
    }
    if (_masterOpenTradeCount != null) {
      tiles.add(
        _tradeNavTile(
          icon: LucideIcons.usersRound,
          iconColor: _c.gold,
          title: 'Master Manager Trades',
          subtitle: 'Source orders executed by master node',
          badgeText: _isTradeOverviewLoading
              ? 'Loading'
              : '$_masterOpenTradeCount Open',
          badgeColor: _c.blue,
          onTap: _openMasterTradesSheet,
        ),
      );
    }
    if (_hasTradePatternData) {
      tiles.add(
        _tradeNavTile(
          icon: LucideIcons.lineChart,
          iconColor: _c.green,
          title: 'Trade Pattern Analysis',
          subtitle: 'AI behavioral metrics & win rate',
          badgeText: _isTradeOverviewLoading
              ? 'Loading'
              : (_tradeWinRate != null
                    ? '${_tradeWinRate!.toStringAsFixed(1)}% Win'
                    : '0 trades'),
          badgeColor: _tradeWinRate != null ? _c.green : _c.muted,
          onTap: _openTradePatternSheet,
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: MamDecorations.card(context, radius: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: _c.blueLight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _c.blueBorder),
                ),
                child: Icon(LucideIcons.activity, color: _c.blue, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Live Orders & Trades',
                      style: MamType.heading(
                        context,
                        size: 15,
                        weight: FontWeight.w800,
                        color: _c.text,
                      ),
                    ),
                    Text(
                      'Real-time exposure & manager positions',
                      style: MamType.body(
                        context,
                        size: 11,
                        weight: FontWeight.w400,
                        color: _c.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_isTradeOverviewLoading && tiles.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _c.blue,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Loading live trade overview...',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: MamType.body(
                        context,
                        size: 12,
                        weight: FontWeight.w600,
                        color: _c.muted,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (tiles.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
              decoration: MamDecorations.subCard(context, radius: 12),
              child: Row(
                children: [
                  Icon(
                    _tradeOverviewError != null
                        ? LucideIcons.circleAlert
                        : LucideIcons.info,
                    size: 16,
                    color: _tradeOverviewError != null ? _c.red : _c.muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _tradeOverviewError ??
                          'No live trades or pattern metrics available yet.',
                      style: MamType.body(
                        context,
                        size: 12,
                        weight: FontWeight.w600,
                        color: _c.muted,
                      ),
                    ),
                  ),
                  if (_tradeOverviewError != null)
                    TextButton(
                      onPressed: () {
                        AppHaptics.selectionClick();
                        _refreshTradeOverview();
                      },
                      child: const Text('Retry'),
                    ),
                ],
              ),
            )
          else
            for (var i = 0; i < tiles.length; i++) ...[
              tiles[i],
              if (i < tiles.length - 1) const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  Widget _tradeNavTile({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String badgeText,
    required Color badgeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        AppHaptics.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 68),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: MamDecorations.subCard(context, radius: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: _c.isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 16, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: MamType.body(
                      context,
                      size: 13,
                      weight: FontWeight.w700,
                      color: _c.text,
                    ),
                  ),
                  const SizedBox(height: 1.5),
                  Text(
                    subtitle,
                    style: MamType.body(
                      context,
                      size: 11,
                      weight: FontWeight.w400,
                      color: _c.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: _c.isDark ? 0.2 : 0.1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: badgeColor.withValues(alpha: 0.35)),
              ),
              child: Text(
                badgeText,
                style: MamType.body(
                  context,
                  size: 10.5,
                  weight: FontWeight.w700,
                  color: badgeColor,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(LucideIcons.chevronRight, size: 16, color: _c.muted),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 6. INTERACTIVE MODAL: COEFFICIENT & SCALING MODAL
  // ---------------------------------------------------------------------------
  Future<void> _openScalingModal() async {
    if (_loadingCopyConfig) return;
    AppHaptics.selectionClick();
    final acc = _currentAccount;
    setState(() => _loadingCopyConfig = true);
    try {
      final saved = await AuthApi.instance.getMamCopyCoefficient(acc.accountId);
      if (!mounted) return;

      var payload = saved;
      final nested = saved['data'] ?? saved['coefficient'] ?? saved['result'];
      if (nested is Map) {
        payload = nested.cast<String, dynamic>();
      }

      final rawMode = mamText(
        mamFirstValue(payload, const [
          'copy_mode',
          'mode',
          'copy_multiplier_mode',
        ]),
      ).toLowerCase();
      final method = rawMode.isEmpty
          ? acc.scalingMethod
          : (rawMode == 'fixed_multiple' || rawMode == 'fixed'
                ? 'FIXED RATIO'
                : 'BALANCE RATIO');
      final parsedFactor = mamDouble(
        mamFirstValue(payload, const [
          'copy_factor',
          'factor',
          'fixed_copy_multiplier',
        ]),
        fallback: acc.multiplicationFactor,
      );
      final rawDual = mamFirstValue(payload, const [
        'dual_trade_enabled',
        'order_cloning',
      ]);
      final orderCloning = rawDual != null
          ? mamApiBool(rawDual)
          : acc.orderCloning;
      final parsedClone = parseMamDouble(
        mamFirstValue(payload, const ['multi_trade_count', 'clone_count']),
      )?.toInt();
      final cloneCount = (parsedClone ?? acc.cloneCount).clamp(1, 5);

      setState(() {
        acc.scalingMethod = method;
        acc.multiplicationFactor = parsedFactor > 0 ? parsedFactor : 1.0;
        acc.orderCloning = orderCloning;
        acc.cloneCount = cloneCount;
      });
      widget.onAccountUpdated?.call(_toMamInvestorAccount(acc));
    } catch (error) {
      if (error is AuthApiException &&
          (error.statusCode == 401 || error.statusCode == 403)) {
        return;
      }
      debugPrint(
        'Could not load saved MAM copy config for ${acc.accountId}: $error',
      );
    } finally {
      if (mounted) {
        setState(() => _loadingCopyConfig = false);
      }
    }

    if (!mounted) return;
    showEditCopyMultipliersModal(
      context,
      accountId: acc.accountId,
      initialMethod: acc.scalingMethod,
      initialFactor: acc.multiplicationFactor,
      initialOrderCloning: acc.orderCloning,
      initialCloneCount: acc.cloneCount,
      onDeploy: (method, factor, orderCloning, cloneCount) async {
        final mode = method == 'FIXED RATIO'
            ? 'fixed_multiple'
            : 'balance_ratio';
        try {
          await AuthApi.instance.saveMamCopyCoefficient(
            accountId: acc.accountId,
            mode: mode,
            factor: factor,
            dualTradeEnabled: orderCloning,
            multiTradeCount: orderCloning ? cloneCount : 1,
          );
          if (!mounted) return;
          setState(() {
            acc.scalingMethod = method;
            acc.multiplicationFactor = factor;
            acc.orderCloning = orderCloning;
            acc.cloneCount = orderCloning ? cloneCount : 1;
          });
          widget.onAccountUpdated?.call(_toMamInvestorAccount(acc));
          showMamMessage(
            context,
            'Copy configuration saved for Account ${acc.accountId}',
          );
        } catch (error) {
          showMamMessage(
            context,
            mamRequestError(
              error,
              'Could not save the copy configuration. Please try again.',
            ),
            isError: true,
          );
          rethrow;
        }
      },
    );
  }

  // ---------------------------------------------------------------------------
  // 7. INTERACTIVE MODAL: QUICK DEPOSIT
  // ---------------------------------------------------------------------------
  void _openDepositModal() {
    AppHaptics.selectionClick();
    final acc = _currentAccount;
    unawaited(
      openMamFundsPage(
        context,
        withdrawal: false,
        accountId: acc.accountId,
        accountLabel: '${acc.alias} · MT5 Live ${acc.accountId}',
        onRedirect: widget.onOpenDeposit,
        onCompleted: () =>
            unawaited(_refreshInvestorAccountBalance(acc.accountId)),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 8. INTERACTIVE MODAL: QUICK WITHDRAW
  // ---------------------------------------------------------------------------
  void _openWithdrawModal() {
    AppHaptics.selectionClick();
    final acc = _currentAccount;
    unawaited(
      openMamFundsPage(
        context,
        withdrawal: true,
        accountId: acc.accountId,
        accountLabel: '${acc.alias} · MT5 Live ${acc.accountId}',
        onRedirect: widget.onOpenWithdraw,
        onCompleted: () =>
            unawaited(_refreshInvestorAccountBalance(acc.accountId)),
      ),
    );
  }

  Future<void> _refreshInvestorAccountBalance(String accountId) async {
    try {
      final response = await AuthApi.instance.getUserMamInvestments(
        pageSize: 50,
      );
      final rows = extractMamRows(response);
      for (final item in rows) {
        final id = mamText(
          mamFirstValue(item, const [
            'accountId',
            'trading_account_id',
            'account_id',
            'id',
          ]),
        );
        if (id == accountId) {
          final serverBalance = parseMamDouble(
            mamFirstValue(item, const ['current_balance', 'balance']),
          );
          final serverProfit = parseMamDouble(
            mamFirstValue(item, const ['profit', 'total_profit']),
          );
          if (!mounted) return;
          InvestorAccountData? updatedAccount;
          setState(() {
            for (final acc in _accounts) {
              if (acc.accountId == accountId) {
                if (serverBalance != null) acc.balance = serverBalance;
                if (serverProfit != null) acc.totalProfit = serverProfit;
                updatedAccount = acc;
              }
            }
          });
          if (updatedAccount != null) {
            widget.onAccountUpdated?.call(
              _toMamInvestorAccount(updatedAccount!),
            );
          }
          break;
        }
      }
    } catch (_) {
      // Keep current state if refresh fails; next overview poll will reconcile.
    }
    if (mounted) {
      unawaited(_refreshTradeOverview());
    }
  }

  // ---------------------------------------------------------------------------
  // 9. INTERACTIVE MODAL: INVESTOR PASSWORD & CREDENTIALS
  // ---------------------------------------------------------------------------
  void _openInvestorPasswordModal() {
    AppHaptics.selectionClick();
    final acc = _currentAccount;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _InvestorPasswordSheet(accountId: acc.accountId),
    );
  }

  // ---------------------------------------------------------------------------
  // 10. INTERACTIVE MODAL: LIVE TRADES SHEET
  // ---------------------------------------------------------------------------
  void _openLiveTradesSheet() {
    _showLivePositionsSheet(
      title: 'Investor Live Trades',
      accountId: _currentAccount.accountId,
      isMaster: false,
    );
  }

  void _showLivePositionsSheet({
    required String title,
    required String accountId,
    required bool isMaster,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MamInvestorLivePositionsPage(
          accountId: accountId,
          accountName: title,
          isMasterScope: isMaster,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 11. INTERACTIVE MODAL: MASTER TRADES SHEET
  // ---------------------------------------------------------------------------
  void _openMasterTradesSheet() {
    final masterId = _currentAccount.masterAccountId;
    if (masterId.isEmpty) {
      showAppMessage('Master account information is unavailable.');
      return;
    }
    _showLivePositionsSheet(
      title: 'Master Manager Trades',
      accountId: masterId,
      isMaster: true,
    );
  }

  // ---------------------------------------------------------------------------
  // 12. INTERACTIVE MODAL: TRADE PATTERN ANALYSIS
  // ---------------------------------------------------------------------------
  void _openTradePatternSheet() {
    final accountId = _currentAccount.accountId;
    final future = AuthApi.instance.getTradePatternAnalysis(
      accountId,
      days: 30,
    );
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.76,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        decoration: BoxDecoration(
          color: _c.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: _c.border),
        ),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: _c.muted.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Trade Pattern Analysis',
                        style: MamType.heading(
                          ctx,
                          size: 16,
                          weight: FontWeight.w800,
                          color: _c.text,
                        ),
                      ),
                      Text(
                        'Account $accountId • Last 30 days',
                        style: MamType.body(
                          ctx,
                          size: 11,
                          weight: FontWeight.w400,
                          color: _c.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () {
                    AppHaptics.selectionClick();
                    Navigator.pop(ctx);
                  },
                  icon: Icon(LucideIcons.x, color: _c.muted),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return Center(
                      child: CircularProgressIndicator(color: _c.blue),
                    );
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        'Unable to load trade analytics.',
                        style: MamType.body(context, color: _c.muted),
                      ),
                    );
                  }
                  final patterns = snapshot.data ?? const [];
                  final total = patterns.fold<int>(
                    0,
                    (sum, p) =>
                        sum + (int.tryParse((p['count'] ?? 0).toString()) ?? 0),
                  );
                  final wins = patterns.fold<int>(
                    0,
                    (sum, p) =>
                        sum +
                        (int.tryParse((p['win_count'] ?? 0).toString()) ?? 0),
                  );
                  final winRate = total == 0 ? 0.0 : wins * 100 / total;
                  if (patterns.isEmpty) {
                    return Center(
                      child: Text(
                        'No closed-trade analytics available yet.',
                        style: MamType.body(context, color: _c.muted),
                      ),
                    );
                  }
                  return Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: MamDecorations.subCard(context, radius: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'OVERALL WIN RATE',
                                  style: MamType.label(
                                    context,
                                    size: 10,
                                    weight: FontWeight.w700,
                                    color: _c.muted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${winRate.toStringAsFixed(1)}%',
                                  style: MamType.figure(
                                    context,
                                    size: 24,
                                    weight: FontWeight.w800,
                                    color: _c.text,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '$total CLOSED TRADES',
                                  style: MamType.label(
                                    context,
                                    size: 10,
                                    weight: FontWeight.w700,
                                    color: _c.muted,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '$wins WINNING',
                                  style: MamType.figure(
                                    context,
                                    size: 12,
                                    weight: FontWeight.w800,
                                    color: _c.green,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(
                        child: ListView.separated(
                          itemCount: patterns.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final p = patterns[index];
                            final profit = mamDouble(p['profit']);
                            final count =
                                int.tryParse((p['count'] ?? 0).toString()) ?? 0;
                            final rate = mamDouble(p['win_rate']);
                            final recommendation = mamText(p['recommendation']);
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: MamDecorations.subCard(
                                context,
                                radius: 12,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          mamText(p['label']).isEmpty
                                              ? 'Trade pattern'
                                              : mamText(p['label']),
                                          style: MamType.body(
                                            context,
                                            size: 12,
                                            weight: FontWeight.w700,
                                            color: _c.text,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${rate.toStringAsFixed(0)}% win',
                                        style: MamType.figure(
                                          context,
                                          size: 11,
                                          weight: FontWeight.w800,
                                          color: _c.blue,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '$count trades',
                                        style: MamType.body(
                                          context,
                                          size: 10.5,
                                          weight: FontWeight.w400,
                                          color: _c.muted,
                                        ),
                                      ),
                                      Text(
                                        '${profit >= 0 ? '+' : ''}${profit.toStringAsFixed(2)} USD',
                                        style: MamType.figure(
                                          context,
                                          size: 11,
                                          weight: FontWeight.w800,
                                          color: profit >= 0
                                              ? _c.green
                                              : _c.red,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (recommendation.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Text(
                                      recommendation,
                                      style: MamType.body(
                                        context,
                                        size: 10.5,
                                        weight: FontWeight.w400,
                                        color: _c.muted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvestorPasswordSheet extends StatefulWidget {
  const _InvestorPasswordSheet({required this.accountId});

  final String accountId;

  @override
  State<_InvestorPasswordSheet> createState() => _InvestorPasswordSheetState();
}

class _InvestorPasswordSheetState extends State<_InvestorPasswordSheet> {
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _isSaving = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submitPassword() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    AppHaptics.mediumImpact();
    setState(() => _isSaving = true);
    try {
      await AuthApi.instance.updateTradingAccountPassword(
        accountId: widget.accountId,
        newPassword: _passwordController.text,
      );
      if (!mounted) return;
      showMamMessage(
        context,
        'Investor password updated for Account ${widget.accountId}',
      );
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      showMamMessage(
        context,
        mamRequestError(
          error,
          'Unable to update the investor password. Please try again.',
        ),
        isError: true,
      );
    }
  }

  InputDecoration _passwordDecoration({
    required MamColors c,
    required String label,
    required bool obscure,
    required VoidCallback toggle,
  }) {
    return MamDecorations.input(
      context,
      hint: '',
      label: label,
      radius: 10,
      suffixIcon: IconButton(
        onPressed: () {
          AppHaptics.selectionClick();
          toggle();
        },
        icon: Icon(
          obscure ? LucideIcons.eye : LucideIcons.eyeOff,
          size: 18,
          color: c.muted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: c.border),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: c.muted.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: c.blueLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(LucideIcons.keyRound, size: 18, color: c.blue),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Change Investor Password',
                          style: MamType.heading(
                            context,
                            size: 16,
                            weight: FontWeight.w800,
                            color: c.text,
                          ),
                        ),
                        Text(
                          'MT5 Account ${widget.accountId}',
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
                  IconButton(
                    onPressed: _isSaving
                        ? null
                        : () {
                            AppHaptics.selectionClick();
                            Navigator.pop(context);
                          },
                    icon: Icon(LucideIcons.x, color: c.muted),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: c.blueLight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.blueBorder),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(LucideIcons.info, size: 16, color: c.blue),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This changes the MT5 read-only investor password. It does not change the master trading password.',
                        style: MamType.body(
                          context,
                          size: 11.5,
                          weight: FontWeight.w400,
                          color: c.text,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                enabled: !_isSaving,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                decoration: _passwordDecoration(
                  c: c,
                  label: 'New investor password',
                  obscure: _obscurePassword,
                  toggle: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
                validator: (value) {
                  final password = value ?? '';
                  if (password.isEmpty) {
                    return 'Enter a new password';
                  }
                  if (password.length < 8) {
                    return 'Password must be at least 8 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmPasswordController,
                obscureText: _obscureConfirmPassword,
                enabled: !_isSaving,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submitPassword(),
                decoration: _passwordDecoration(
                  c: c,
                  label: 'Confirm new investor password',
                  obscure: _obscureConfirmPassword,
                  toggle: () => setState(
                    () => _obscureConfirmPassword = !_obscureConfirmPassword,
                  ),
                ),
                validator: (value) {
                  if ((value ?? '').isEmpty) {
                    return 'Confirm your new password';
                  }
                  if (value != _passwordController.text) {
                    return 'Passwords do not match';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _isSaving ? null : _submitPassword,
                  style: FilledButton.styleFrom(
                    backgroundColor: MamColors.brandBlue,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: MamColors.brandBlue.withValues(
                      alpha: 0.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 19,
                          height: 19,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Update Investor Password',
                          style: MamType.body(
                            context,
                            size: 13,
                            weight: FontWeight.w700,
                            color: Colors.white,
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
