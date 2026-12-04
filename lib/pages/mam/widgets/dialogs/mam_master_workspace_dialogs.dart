import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_investor_live_positions_page.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Displays the bottom sheet to inspect and manage connected MAM investors.
Future<void> showMamManageInvestorsSheet(
  BuildContext context, {
  required MamMasterAccount master,
  required ValueChanged<int> onInvestorCountSynced,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MamManageInvestorsSheet(
      master: master,
      onInvestorCountSynced: onInvestorCountSynced,
    ),
  );
}

/// Displays the bottom sheet for configuring master account leverage.
Future<void> showMamRiskSettingsSheet(
  BuildContext context, {
  required MamMasterAccount master,
  required VoidCallback onUpdated,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _MamRiskSettingsSheet(master: master, onUpdated: onUpdated),
  );
}

/// Displays the bottom sheet for updating the master MT5 investor password.
Future<void> showMamAccountSettingsSheet(
  BuildContext context, {
  required MamMasterAccount master,
  required VoidCallback onUpdated,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        _MamAccountSettingsSheet(master: master, onUpdated: onUpdated),
  );
}

/// Displays the confirmation dialog to trigger MAM profit settlement.
Future<void> showMamProfitSettlementSheet(
  BuildContext context, {
  required MamMasterAccount master,
  required Future<void> Function() onTriggerSettlement,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _MamProfitSettlementDialog(
      master: master,
      onTriggerSettlement: onTriggerSettlement,
    ),
  );
}

class _MamManageInvestorsSheet extends StatefulWidget {
  const _MamManageInvestorsSheet({
    required this.master,
    required this.onInvestorCountSynced,
  });

  final MamMasterAccount master;
  final ValueChanged<int> onInvestorCountSynced;

  @override
  State<_MamManageInvestorsSheet> createState() =>
      _MamManageInvestorsSheetState();
}

class _MamManageInvestorsSheetState extends State<_MamManageInvestorsSheet> {
  final Set<String> _expandedLogins = <String>{};
  final Set<String> _updatingLogins = <String>{};
  List<Map<String, dynamic>> _investors = const <Map<String, dynamic>>[];
  bool _loading = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadInvestors();
  }

  Future<void> _loadInvestors() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await AuthApi.instance.getMamInvestors(widget.master.login);
      if (!mounted) return;
      final mutableRows = rows
          .map((row) => Map<String, dynamic>.from(row))
          .toList();
      setState(() {
        _investors = mutableRows;
        _loading = false;
      });
      widget.onInvestorCountSynced(mutableRows.length);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  String _field(
    Map<String, dynamic> item,
    List<String> keys, {
    String fallback = '—',
  }) {
    final value = mamFirstValue(item, keys);
    return value == null ? fallback : value.toString();
  }

  double _number(Map<String, dynamic> item, List<String> keys) =>
      mamDouble(mamFirstValue(item, keys));

  bool _isCopyEnabled(Map<String, dynamic> investor) {
    final rawCopy = mamFirstValue(investor, const [
      'manager_allow_copy',
      'manage_allow_copy',
      'investor_allow_copy',
    ]);
    return mamApiBool(rawCopy);
  }

  Future<void> _toggleCopy(
    Map<String, dynamic> investor,
    String itemKey,
    String accountId,
    bool targetEnabled,
  ) async {
    if (_updatingLogins.contains(itemKey)) return;
    AppHaptics.selectionClick();
    setState(() => _updatingLogins.add(itemKey));
    try {
      final response = await AuthApi.instance.toggleMamInvestorCopy(accountId);
      final returned = mamFirstValue(response, const [
        'manager_allow_copy',
        'manage_allow_copy',
        'investor_allow_copy',
      ]);
      final nextValue = returned == null
          ? targetEnabled
          : mamApiBool(returned, fallback: targetEnabled);
      if (!mounted) return;
      setState(() {
        investor['manager_allow_copy'] = nextValue;
        investor['manage_allow_copy'] = nextValue;
        investor['investor_allow_copy'] = nextValue;
        _updatingLogins.remove(itemKey);
      });
      AppHaptics.lightImpact();
      final msg = mamText(response['message']);
      showMamMessage(
        context,
        msg.isNotEmpty
            ? msg
            : (nextValue ? 'Copy trading enabled.' : 'Copy trading paused.'),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _updatingLogins.remove(itemKey));
      AppHaptics.heavyImpact();
      showMamMessage(
        context,
        mamRequestError(error, 'Could not update copy-trading status.'),
        isError: true,
      );
    }
  }

  Widget _detailLine(MamColors c, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: MamType.body(
                context,
                color: c.muted,
                size: 11,
                weight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: MamType.body(
                context,
                color: c.text,
                size: 11,
                weight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _investorMetric(
    MamColors c,
    String label,
    String value, {
    Color? valueColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: c.muted,
            fontSize: 9,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: MamType.figure(
            context,
            color: valueColor ?? c.text,
            size: 12,
            weight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _buildInvestorCard(
    MamColors c,
    Map<String, dynamic> investor,
    int index,
  ) {
    final accountId = _field(investor, const [
      'account_id',
      'investor_account_id',
      'login',
    ]);
    final itemKey = accountId != '—' ? accountId : 'investor_$index';
    final name = _field(investor, const [
      'account_name',
      'username',
      'name',
    ], fallback: 'Investor ${index + 1}');
    final email = _field(investor, const ['email', 'user_email']);
    final balance = _number(investor, const ['balance']);
    final equity = _number(investor, const ['equity', 'balance']);
    final credit = _number(investor, const ['credit']);
    final profit = _number(investor, const ['profit', 'floating_profit']);
    final leverage = _field(investor, const ['leverage']);
    final group = _field(investor, const [
      'group_name',
      'group',
      'trade_group',
    ]);
    final country = _field(investor, const ['country']);
    final created = _field(investor, const [
      'created_at',
      'created',
      'reg_date',
    ]);
    final copyEnabled = _isCopyEnabled(investor);
    final copyUpdating = _updatingLogins.contains(itemKey);
    final expanded = _expandedLogins.contains(itemKey);

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: Ink(
          decoration: MamDecorations.subCard(context, radius: 14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () {
                    AppHaptics.selectionClick();
                    setState(() {
                      if (expanded) {
                        _expandedLogins.remove(itemKey);
                      } else {
                        _expandedLogins.add(itemKey);
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: c.greenLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          LucideIcons.userRound,
                          color: c.green,
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MamType.body(
                                context,
                                color: c.text,
                                size: 13,
                                weight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'MT5 Account $accountId',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: MamType.body(
                                context,
                                color: c.muted,
                                size: 10,
                                weight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        expanded
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 18,
                        color: c.muted,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 42,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: copyEnabled
                              ? c.greenLight.withValues(alpha: 0.55)
                              : c.subCard,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: copyEnabled
                                ? c.green.withValues(alpha: 0.28)
                                : c.subBorder,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: copyEnabled ? c.green : c.muted,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                copyEnabled ? 'COPY ON' : 'COPY OFF',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: MamType.label(
                                  context,
                                  color: copyEnabled ? c.green : c.muted,
                                  size: 10,
                                  weight: FontWeight.w900,
                                  letterSpacing: 0.35,
                                ),
                              ),
                            ),
                            if (copyUpdating)
                              const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            else
                              Transform.scale(
                                scale: 0.82,
                                child: Switch.adaptive(
                                  value: copyEnabled,
                                  activeTrackColor: c.green.withValues(
                                    alpha: 0.5,
                                  ),
                                  activeThumbColor: c.green,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  onChanged: (val) => _toggleCopy(
                                    investor,
                                    itemKey,
                                    accountId,
                                    val,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 42,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            AppHaptics.lightImpact();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => MamInvestorLivePositionsPage(
                                  accountId: accountId,
                                  accountName: name,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(LucideIcons.activity, size: 15),
                          label: Text(
                            'Live Positions',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: MamType.body(
                              context,
                              size: 10,
                              weight: FontWeight.w800,
                              color: c.blue,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.blue,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            side: BorderSide(
                              color: c.blue.withValues(alpha: 0.28),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (expanded) ...[
                  const SizedBox(height: 12),
                  Container(height: 1, color: c.subBorder),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _investorMetric(
                          c,
                          'BALANCE',
                          formatMamCurrency(balance),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _investorMetric(
                          c,
                          'EQUITY',
                          formatMamCurrency(equity),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _investorMetric(
                          c,
                          'FLOATING P/L',
                          '${profit >= 0 ? '+' : '-'}\$${profit.abs().toStringAsFixed(2)}',
                          valueColor: profit >= 0 ? c.green : c.red,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _detailLine(c, 'Email', email),
                  _detailLine(c, 'Credit', formatMamCurrency(credit)),
                  _detailLine(c, 'Leverage', mamLeverageText(leverage)),
                  _detailLine(c, 'Trading Group', group),
                  _detailLine(c, 'Country', country),
                  _detailLine(c, 'Created', created),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final screenHeight = MediaQuery.sizeOf(context).height;

    return Container(
      height: screenHeight * 0.92,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: c.border),
      ),
      child: Column(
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
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Investor Pool & Allocations',
                      style: MamType.heading(
                        context,
                        color: c.text,
                        size: 17,
                        weight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Master ${widget.master.login} · Connected investor account details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () {
                  AppHaptics.lightImpact();
                  Navigator.pop(context);
                },
                icon: Icon(LucideIcons.x, color: c.muted, size: 20),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(child: _buildBody(c)),
        ],
      ),
    );
  }

  Widget _buildBody(MamColors c) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.alertCircle, color: c.red, size: 28),
            const SizedBox(height: 8),
            Text(
              'Could not load investor accounts',
              style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              mamRequestError(_error!, _error.toString()),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.muted, fontSize: 10),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () {
                AppHaptics.lightImpact();
                _loadInvestors();
              },
              icon: const Icon(LucideIcons.refreshCw, size: 14),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final totalBalance = _investors.fold<double>(
      0,
      (sum, item) => sum + _number(item, const ['balance']),
    );
    final totalEquity = _investors.fold<double>(
      0,
      (sum, item) => sum + _number(item, const ['equity', 'balance']),
    );
    final totalProfit = _investors.fold<double>(
      0,
      (sum, item) => sum + _number(item, const ['profit', 'floating_profit']),
    );
    final activeCount = _investors.where(_isCopyEnabled).length;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: MamDecorations.subCard(context, radius: 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _investorMetric(
                      c,
                      'TOTAL INVESTORS',
                      '${_investors.length}',
                    ),
                  ),
                  Expanded(
                    child: _investorMetric(c, 'ACTIVE MIRRORS', '$activeCount'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _investorMetric(
                      c,
                      'POOLED BALANCE',
                      formatMamCurrency(totalBalance),
                    ),
                  ),
                  Expanded(
                    child: _investorMetric(
                      c,
                      'TOTAL EQUITY',
                      formatMamCurrency(totalEquity),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _investorMetric(
                      c,
                      'AGGREGATE FLOATING P/L',
                      '${totalProfit >= 0 ? '+' : '-'}\$${totalProfit.abs().toStringAsFixed(2)}',
                      valueColor: totalProfit >= 0 ? c.green : c.red,
                    ),
                  ),
                  Expanded(
                    child: _investorMetric(
                      c,
                      'ALLOCATION METHOD',
                      widget.master.allocationMethod,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Text(
              'CONNECTED INVESTOR ACCOUNTS',
              style: MamType.label(
                context,
                color: c.muted,
                size: 10,
                weight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              '${_investors.length} accounts',
              style: TextStyle(color: c.muted, fontSize: 10),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _investors.isEmpty
              ? Center(
                  child: Text(
                    'No investor accounts are connected to this MAM node.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.muted, fontSize: 12),
                  ),
                )
              : ListView.builder(
                  padding: EdgeInsets.zero,
                  itemCount: _investors.length,
                  itemBuilder: (context, index) =>
                      _buildInvestorCard(c, _investors[index], index),
                ),
        ),
      ],
    );
  }
}

class _MamRiskSettingsSheet extends StatefulWidget {
  const _MamRiskSettingsSheet({required this.master, required this.onUpdated});

  final MamMasterAccount master;
  final VoidCallback onUpdated;

  @override
  State<_MamRiskSettingsSheet> createState() => _MamRiskSettingsSheetState();
}

class _MamRiskSettingsSheetState extends State<_MamRiskSettingsSheet> {
  static const List<String> _allowed = [
    '50',
    '100',
    '200',
    '300',
    '400',
    '500',
  ];
  late String _current;
  late String _selected;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _current = widget.master.leverage.replaceAll('1:', '').trim();
    _selected = _allowed.contains(_current) ? _current : '500';
  }

  Future<void> _save() async {
    if (_saving) return;
    AppHaptics.mediumImpact();
    setState(() => _saving = true);
    try {
      final response = await AuthApi.instance.updateTradingAccountLeverage(
        accountId: widget.master.login,
        leverage: _selected,
      );
      if (!mounted) return;
      widget.master.leverage = '1:$_selected';
      widget.onUpdated();
      final navigator = Navigator.of(context);
      final feedbackContext = navigator.context;
      navigator.pop();
      AppHaptics.lightImpact();
      if (feedbackContext.mounted) {
        final msg = mamText(response['message']);
        showMamMessage(
          feedbackContext,
          msg.isNotEmpty ? msg : 'Leverage updated successfully.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppHaptics.heavyImpact();
      showMamMessage(
        context,
        mamRequestError(error, 'Could not update MT5 leverage.'),
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);

    return PopScope(
      canPop: !_saving,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: c.border),
        ),
        child: SingleChildScrollView(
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
                  Expanded(
                    child: Text(
                      'Risk & Leverage Configuration',
                      style: MamType.heading(
                        context,
                        size: 17,
                        weight: FontWeight.w800,
                        color: c.text,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _saving
                        ? null
                        : () {
                            AppHaptics.lightImpact();
                            Navigator.pop(context);
                          },
                    icon: Icon(LucideIcons.x, color: c.muted),
                  ),
                ],
              ),
              Text(
                'Master account ${widget.master.login} · Current leverage 1:${_current.isEmpty ? '—' : _current}',
                style: TextStyle(color: c.muted, fontSize: 12),
              ),
              const SizedBox(height: 16),
              Text(
                'SELECT LEVERAGE',
                style: MamType.label(
                  context,
                  size: 11,
                  weight: FontWeight.w700,
                  color: c.muted,
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _selected,
                dropdownColor: c.card,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: c.subCard,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                items: _allowed
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text('1:$value'),
                      ),
                    )
                    .toList(),
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) {
                          AppHaptics.selectionClick();
                          setState(() => _selected = value);
                        }
                      },
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: c.blue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Save Leverage',
                          style: TextStyle(fontWeight: FontWeight.w700),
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

class _MamAccountSettingsSheet extends StatefulWidget {
  const _MamAccountSettingsSheet({
    required this.master,
    required this.onUpdated,
  });

  final MamMasterAccount master;
  final VoidCallback onUpdated;

  @override
  State<_MamAccountSettingsSheet> createState() =>
      _MamAccountSettingsSheetState();
}

class _MamAccountSettingsSheetState extends State<_MamAccountSettingsSheet> {
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _saving = false;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) return;
    final password = _passwordController.text.trim();
    if (password.length < 8) {
      AppHaptics.lightImpact();
      showMamMessage(
        context,
        'Password must be at least 8 characters long.',
        isError: true,
      );
      return;
    }

    AppHaptics.mediumImpact();
    setState(() => _saving = true);
    try {
      final response = await AuthApi.instance.updateTradingAccountPassword(
        accountId: widget.master.login,
        newPassword: password,
      );
      if (!mounted) return;
      widget.onUpdated();
      final navigator = Navigator.of(context);
      final feedbackContext = navigator.context;
      navigator.pop();
      AppHaptics.lightImpact();
      if (feedbackContext.mounted) {
        final msg = mamText(response['message']);
        showMamMessage(
          feedbackContext,
          msg.isNotEmpty ? msg : 'Investor password updated successfully.',
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      AppHaptics.heavyImpact();
      showMamMessage(
        context,
        mamRequestError(error, 'Could not update the MT5 investor password.'),
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);

    return PopScope(
      canPop: !_saving,
      child: Container(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: c.border),
        ),
        child: SingleChildScrollView(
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
                  Expanded(
                    child: Text(
                      'Update Investor Password',
                      style: MamType.heading(
                        context,
                        size: 17,
                        weight: FontWeight.w800,
                        color: c.text,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _saving
                        ? null
                        : () {
                            AppHaptics.lightImpact();
                            Navigator.pop(context);
                          },
                    icon: Icon(LucideIcons.x, color: c.muted),
                  ),
                ],
              ),
              Text(
                'Set a new MT5 investor (read-only) password for master account ${widget.master.login}.',
                style: TextStyle(fontSize: 12, color: c.muted),
              ),
              const SizedBox(height: 16),
              Text(
                'NEW INVESTOR PASSWORD',
                style: MamType.label(
                  context,
                  size: 11,
                  weight: FontWeight.w700,
                  color: c.muted,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _passwordController,
                enabled: !_saving,
                obscureText: _obscurePassword,
                enableSuggestions: false,
                autocorrect: false,
                style: MamType.body(context, size: 14, color: c.text),
                decoration: InputDecoration(
                  hintText: 'Minimum 8 characters',
                  filled: true,
                  fillColor: c.subCard,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? LucideIcons.eyeOff : LucideIcons.eye,
                      size: 18,
                      color: c.muted,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: c.border),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  onPressed: _saving ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: c.navy,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Update MT5 Password',
                          style: TextStyle(fontWeight: FontWeight.w700),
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

class _MamProfitSettlementDialog extends StatefulWidget {
  const _MamProfitSettlementDialog({
    required this.master,
    required this.onTriggerSettlement,
  });

  final MamMasterAccount master;
  final Future<void> Function() onTriggerSettlement;

  @override
  State<_MamProfitSettlementDialog> createState() =>
      _MamProfitSettlementDialogState();
}

class _MamProfitSettlementDialogState
    extends State<_MamProfitSettlementDialog> {
  bool _inProgress = false;

  Future<void> _execute() async {
    if (_inProgress) return;
    AppHaptics.mediumImpact();
    setState(() => _inProgress = true);
    try {
      await widget.onTriggerSettlement();
      if (!mounted) return;
      AppHaptics.lightImpact();
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      setState(() => _inProgress = false);
      AppHaptics.heavyImpact();
      showMamMessage(
        context,
        mamRequestError(error, 'Could not trigger MAM settlement.'),
        isError: true,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final hasPending = widget.master.pendingWallet > 0.00;

    return PopScope(
      canPop: !_inProgress,
      child: AlertDialog(
        backgroundColor: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Icon(LucideIcons.zap, color: c.blue, size: 22),
            const SizedBox(width: 8),
            Text(
              'Trigger Settlement',
              style: MamType.heading(
                context,
                size: 17,
                weight: FontWeight.w800,
                color: c.text,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hasPending
                  ? 'Execute weekly performance fee distribution for node ${widget.master.login}.'
                  : 'No pending performance fees available to settle for node ${widget.master.login}.',
              style: TextStyle(color: c.muted, fontSize: 13),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: MamDecorations.subCard(context, radius: 12),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Pending wallet balance',
                        style: TextStyle(fontSize: 12, color: c.muted),
                      ),
                      Text(
                        formatMamCurrency(widget.master.pendingWallet),
                        style: MamType.figure(
                          context,
                          weight: FontWeight.w800,
                          color: hasPending ? c.blue : c.muted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Master account',
                        style: TextStyle(fontSize: 12, color: c.muted),
                      ),
                      Text(
                        '#${widget.master.login}',
                        style: MamType.figure(
                          context,
                          weight: FontWeight.w700,
                          color: c.text,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _inProgress
                ? null
                : () {
                    AppHaptics.lightImpact();
                    Navigator.pop(context);
                  },
            child: Text('Cancel', style: TextStyle(color: c.muted)),
          ),
          FilledButton(
            onPressed: (!_inProgress && hasPending) ? _execute : null,
            style: FilledButton.styleFrom(
              backgroundColor: c.blue,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: _inProgress
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text(
                    'Execute Now',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ],
      ),
    );
  }
}
