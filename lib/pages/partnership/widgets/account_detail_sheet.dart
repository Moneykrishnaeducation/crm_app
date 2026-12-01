import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../../../app_haptics.dart';
import '../../../services/auth_api.dart';
import '../models/partnership_models.dart';
import 'partnership_theme.dart';

// ============================================================================
// ACCOUNT DETAIL SHEET WITH LIVE POSITIONS
// ============================================================================

class AccountDetailSheet extends StatefulWidget {
  const AccountDetailSheet({
    super.key,
    required this.account,
    this.clientName,
    required this.colors,
  });

  final IbTradingAccount account;
  final String? clientName;
  final PartnershipColors colors;

  @override
  State<AccountDetailSheet> createState() => _AccountDetailSheetState();
}

class _AccountDetailSheetState extends State<AccountDetailSheet> {
  bool _loading = true;
  String? _loadError;
  int _fetchSeq = 0;
  Map<String, dynamic> _details = {};
  List<Map<String, dynamic>> _positions = [];

  @override
  void initState() {
    super.initState();
    _fetchDetails();
  }

  Future<void> _fetchDetails() async {
    final seq = ++_fetchSeq;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      String? errorMsg;
      final results = await Future.wait([
        AuthApi.instance.getAccountDetails(widget.account.accountId).catchError((Object e) {
          errorMsg ??= e is AuthApiException
              ? e.message
              : 'Unable to load account details.';
          return <String, dynamic>{};
        }),
        AuthApi.instance.getOpenPositions(widget.account.accountId).catchError((Object e) {
          errorMsg ??= e is AuthApiException
              ? e.message
              : 'Unable to load open positions.';
          return <Map<String, dynamic>>[];
        }),
      ]);
      if (mounted && seq == _fetchSeq) {
        setState(() {
          _details = results[0] as Map<String, dynamic>;
          _positions = results[1] as List<Map<String, dynamic>>;
          _loadError = errorMsg;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted && seq == _fetchSeq) {
        setState(() {
          _loadError = e is AuthApiException
              ? e.message
              : 'Unable to load account details. Please try again.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final balance = _loading ? '—' : (_details['balance']?.toString() ?? '—');
    final equity = _loading ? '—' : (_details['equity']?.toString() ?? '—');
    final margin = _loading ? '—' : (_details['margin']?.toString() ?? '—');
    final profitRaw = _loading ? null : _details['profit'];
    final profitNum = parseDouble(profitRaw);
    final profitFormatted = _loading || profitRaw == null
        ? '—'
        : '${profitNum < 0 ? '-' : ''}\$${profitNum.abs().toStringAsFixed(2)}';
    final displayedPositions = _positions;

    return SafeArea(
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.9,
        ),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'Account ${widget.account.accountId}',
                            style: TextStyle(color: colors.text, fontSize: 16, fontWeight: FontWeight.w900),
                          ),
                          if (_details['is_connected'] == true) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: colors.green.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'MT5 Connected',
                                style: TextStyle(color: colors.green, fontSize: 9.5, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (widget.clientName != null)
                        Text('Client: ${widget.clientName}', style: TextStyle(color: colors.muted, fontSize: 11.5)),
                    ],
                  ),
                  IconButton(
                    onPressed: _loading
                        ? null
                        : () {
                            AppHaptics.lightImpact();
                            _fetchDetails();
                          },
                    icon: _loading
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: colors.blue),
                          )
                        : Icon(LucideIcons.refreshCw, color: colors.muted, size: 18),
                  ),
                ],
              ),
            ),
            // Metrics row: Balance, Equity, Margin, Floating P/L
            PartnershipSkeletonizer(
              colors: colors,
              enabled: _loading,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    _metricBox(colors, 'Balance', '\$$balance', colors.text),
                    const SizedBox(width: 8),
                    _metricBox(colors, 'Equity', '\$$equity', colors.blue),
                    const SizedBox(width: 8),
                    _metricBox(colors, 'Margin', '\$$margin', colors.muted),
                    const SizedBox(width: 8),
                    _metricBox(colors, 'Floating P/L', profitFormatted, profitNum >= 0 ? colors.green : colors.red),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Divider(color: colors.border, height: 1),
            if (!_loading && _loadError != null && displayedPositions.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
                child: Row(
                  children: [
                    Icon(LucideIcons.alertCircle, color: colors.red, size: 15),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _loadError!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colors.red, fontSize: 10.5),
                      ),
                    ),
                    TextButton(
                      onPressed: _fetchDetails,
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            // Open Positions Section
            Expanded(
              child: PartnershipSkeletonizer(
                colors: colors,
                enabled: _loading,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Open Positions (${_loading ? '—' : displayedPositions.length})',
                            style: TextStyle(color: colors.text, fontSize: 13, fontWeight: FontWeight.w800),
                          ),
                          Text('Real-time snapshot', style: TextStyle(color: colors.muted, fontSize: 10.5)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _loading
                          ? Center(child: CircularProgressIndicator(strokeWidth: 2, color: colors.blue))
                           : (_loadError != null && displayedPositions.isEmpty)
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.triangleAlert, size: 32, color: colors.red),
                                    const SizedBox(height: 8),
                                    Text(
                                      _loadError!,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: colors.text, fontSize: 12.5, fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 12),
                                    FilledButton.icon(
                                      onPressed: _fetchDetails,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: colors.blue,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      icon: const Icon(LucideIcons.refreshCw, size: 14),
                                      label: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w800)),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : displayedPositions.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(LucideIcons.activity, size: 32, color: colors.muted),
                                  const SizedBox(height: 8),
                                  Text(
                                    _loadError == null ? 'No open positions on this account' : 'Positions unavailable',
                                    style: TextStyle(color: colors.muted, fontSize: 12.5),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.all(20),
                              itemCount: displayedPositions.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final pos = displayedPositions[index];
                                final sym = (pos['symbol'] ?? '—').toString();
                                final type = (pos['type'] ?? 'BUY').toString();
                                final isBuy = type.toUpperCase().contains('BUY');
                                final vol = pos['volume']?.toString() ?? '—';
                                final openPrice = pos['open_price']?.toString() ?? '—';
                                final curPrice = pos['current_price']?.toString() ?? '—';
                                final pnl = parseDouble(pos['profit']);

                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: colors.subCard,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: colors.subBorder),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: isBuy
                                                    ? colors.green.withValues(alpha: 0.15)
                                                    : colors.red.withValues(alpha: 0.15),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                isBuy ? 'BUY' : 'SELL',
                                                style: TextStyle(
                                                  color: isBuy ? colors.green : colors.red,
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.w900,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    sym,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(color: colors.text, fontSize: 13, fontWeight: FontWeight.w800),
                                                  ),
                                                  Text(
                                                    '$vol Lots · Open: $openPrice · Current: $curPrice',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(color: colors.muted, fontSize: 10.5),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${pnl >= 0 ? '+' : '-'}\$${pnl.abs().toStringAsFixed(2)}',
                                        style: TextStyle(
                                          color: pnl >= 0 ? colors.green : colors.red,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metricBox(PartnershipColors colors, String label, String value, Color valColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: colors.subCard,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.subBorder),
        ),
        child: Column(
          children: [
            Text(label, style: TextStyle(color: colors.muted, fontSize: 9)),
            const SizedBox(height: 2),
            Text(
              value,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: valColor, fontSize: 11.5, fontWeight: FontWeight.w900),
            ),
          ],
        ),
      ),
    );
  }
}
