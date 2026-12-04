import 'dart:async';

import 'package:crm_app/app_notifications.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:crm_app/widgets/pool_trades_modal.dart';
import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Live position monitor screen for a MAM investor or master account.
class MamInvestorLivePositionsPage extends StatefulWidget {
  const MamInvestorLivePositionsPage({
    super.key,
    required this.accountId,
    required this.accountName,
    this.isMasterScope = false,
  });

  final String accountId;
  final String accountName;
  final bool isMasterScope;

  @override
  State<MamInvestorLivePositionsPage> createState() =>
      _MamInvestorLivePositionsPageState();
}

class _MamInvestorLivePositionsPageState
    extends State<MamInvestorLivePositionsPage> {
  List<PoolOpenPosition> _positions = [];
  bool _loading = true;
  String? _error;
  Timer? _poller;
  Future<void>? _activeFetch;
  bool _activeFetchIsSilent = false;
  int _loadSeq = 0;
  DateTime? _lastUpdated;

  @override
  void initState() {
    super.initState();
    loadPositions();
    _poller = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!_loading) loadPositions(silent: true);
    });
  }

  @override
  void didUpdateWidget(covariant MamInvestorLivePositionsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.accountId != widget.accountId ||
        oldWidget.isMasterScope != widget.isMasterScope) {
      _loadSeq++;
      _activeFetch = null;
      _activeFetchIsSilent = false;
      setState(() {
        _positions = [];
        _loading = true;
        _error = null;
        _lastUpdated = null;
      });
      loadPositions();
    }
  }

  @override
  void dispose() {
    _poller?.cancel();
    super.dispose();
  }

  String _formatPrice(dynamic raw) {
    if (raw == null) return '—';
    if (raw is num) {
      return raw.isFinite ? raw.toString() : '—';
    }
    final text = raw.toString().trim();
    if (text.isEmpty ||
        text == '—' ||
        text == '-' ||
        text.toLowerCase() == 'null') {
      return '—';
    }
    final parsed = double.tryParse(text.replaceAll(',', ''));
    if (parsed == null || !parsed.isFinite) return '—';
    return text;
  }

  Future<void> loadPositions({bool silent = false}) async {
    final inFlight = _activeFetch;
    if (inFlight != null) {
      if (silent || !_activeFetchIsSilent) {
        return inFlight;
      }
      // Await the background poll so RefreshIndicator waits for completion,
      // then run a fresh manual fetch so errors/updates are not masked.
      await inFlight;
      if (!mounted) return;
      if (_activeFetch != null) {
        return _activeFetch!;
      }
    }

    final fetch = _performLoad(silent: silent);
    _activeFetch = fetch;
    _activeFetchIsSilent = silent;
    try {
      await fetch;
    } finally {
      if (identical(_activeFetch, fetch)) {
        _activeFetch = null;
        _activeFetchIsSilent = false;
      }
    }
  }

  Future<void> _performLoad({required bool silent}) async {
    final seq = ++_loadSeq;
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final response = await AuthApi.instance.getPammOpenPositions(
        widget.accountId,
        isManager: widget.isMasterScope,
      );
      if (!mounted || seq != _loadSeq) return;
      dynamic data = response;
      for (var depth = 0; depth < 5 && data is Map; depth++) {
        final map = data.cast<String, dynamic>();
        final rows = map['positions'] ?? map['results'];
        if (rows is List) {
          data = rows;
          break;
        }
        data = map['data'] ?? map['result'] ?? map['payload'];
      }
      if (data is! List) {
        throw AuthApiException(
          widget.isMasterScope
              ? 'Unexpected master positions response.'
              : 'Unexpected investor positions response.',
        );
      }
      final loaded = data
          .whereType<Map>()
          .map((raw) {
            final item = raw.cast<String, dynamic>();
            return PoolOpenPosition(
              ticket: mamText(
                mamFirstValue(item, const ['ticket', 'position', 'id']),
              ),
              symbol: mamText(item['symbol']).isEmpty
                  ? 'Unknown symbol'
                  : mamText(item['symbol']),
              type: mamText(mamFirstValue(item, const ['type', 'side'])).isEmpty
                  ? 'UNKNOWN'
                  : mamText(mamFirstValue(item, const ['type', 'side'])),
              volume: mamDouble(item['volume']).toStringAsFixed(2),
              openPrice: _formatPrice(
                mamFirstValue(item, const ['open_price', 'price']),
              ),
              currentPrice: _formatPrice(
                mamFirstValue(item, const [
                  'current_price',
                  'price',
                  'open_price',
                ]),
              ),
              profit: mamDouble(item['profit']),
              swap: mamDouble(item['swap']).toStringAsFixed(2),
              openTime: mamText(
                mamFirstValue(item, const ['open_time', 'time', 'created_at']),
              ),
              comment: mamText(item['comment']),
            );
          })
          .toList(growable: false);

      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _positions = loaded;
        _loading = false;
        _error = null;
        _lastUpdated = DateTime.now();
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loading = false;
        if (!silent || _positions.isEmpty) {
          _error = mamRequestError(
            e,
            widget.isMasterScope
                ? 'Unable to load master positions.'
                : 'Unable to load investor positions.',
          );
        }
      });
    }
  }

  double get _floating => _positions.fold(0, (sum, item) => sum + item.profit);
  double get _volume =>
      _positions.fold(0, (sum, item) => sum + mamDouble(item.volume));
  int get _buys => _positions.where((item) => item.isBuy).length;
  int get _sells => _positions.length - _buys;

  String get _updatedLabel {
    final value = _lastUpdated;
    if (value == null) return 'Waiting for first update';
    final h = value.hour.toString().padLeft(2, '0');
    final m = value.minute.toString().padLeft(2, '0');
    final sec = value.second.toString().padLeft(2, '0');
    return 'Updated $h:$m:$sec';
  }

  String _cash(double value) =>
      (value >= 0 ? '+' : '-') + r'$' + value.abs().toStringAsFixed(2);

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.card,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () {
            AppHaptics.selectionClick();
            Navigator.of(context).pop();
          },
          icon: Icon(LucideIcons.arrowLeft, color: c.text),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Live Position Monitor',
              style: MamType.heading(
                context,
                size: 16,
                weight: FontWeight.w800,
              ),
            ),
            Text(
              '${widget.accountName} · ${widget.accountId}',
              style: MamType.body(context, size: 10, color: c.muted),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _loading
                ? null
                : () {
                    AppHaptics.selectionClick();
                    loadPositions();
                  },
            icon: Icon(LucideIcons.refreshCw, color: c.muted, size: 19),
            tooltip: 'Refresh positions',
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: c.card,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: c.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    'LIVE FEED',
                    style: MamType.label(
                      context,
                      size: 10,
                      weight: FontWeight.w900,
                      color: c.green,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    _updatedLabel,
                    style: MamType.body(context, size: 10, color: c.muted),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: () {
                  AppHaptics.selectionClick();
                  return loadPositions();
                },
                color: c.blue,
                child: _loading && _positions.isEmpty
                    ? _positionsLoadingSkeleton(c)
                    : _error != null && _positions.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height: MediaQuery.sizeOf(context).height * 0.55,
                            child: _messageState(
                              c,
                              LucideIcons.alertCircle,
                              'Unable to load positions',
                              _error!,
                              retry: true,
                            ),
                          ),
                        ],
                      )
                    : CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _summaryGrid(c),
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      Text(
                                        'OPEN POSITIONS',
                                        style: MamType.label(
                                          context,
                                          size: 10,
                                          weight: FontWeight.w900,
                                          color: c.muted,
                                          letterSpacing: 0.7,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '${_positions.length} positions',
                                        style: MamType.body(
                                          context,
                                          size: 10,
                                          color: c.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 9),
                                  if (_positions.isEmpty)
                                    SizedBox(
                                      height: 280,
                                      child: _messageState(
                                        c,
                                        LucideIcons.layers,
                                        'No Active Open Positions',
                                        'There are currently no open trades for this ${widget.isMasterScope ? 'master' : 'investor'} account.',
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          if (_positions.isNotEmpty)
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                              sliver: SliverList.builder(
                                itemCount: _positions.length,
                                itemBuilder: (context, index) =>
                                    _positionCard(c, _positions[index]),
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

  Widget _positionsLoadingSkeleton(MamColors c) {
    return AppSkeletonizer(
      enabled: true,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        children: [
          _summaryGrid(c),
          const SizedBox(height: 16),
          Text(
            'OPEN POSITIONS',
            style: MamType.label(
              context,
              size: 10,
              weight: FontWeight.w900,
              color: c.muted,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 9),
          for (var index = 0; index < 3; index++) ...[
            _positionLoadingCard(c),
            if (index < 2) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }

  Widget _positionLoadingCard(MamColors c) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Expanded(child: Text('EURUSD')),
              Text('BUY'),
              SizedBox(width: 8),
              Text('+\$0.00'),
            ],
          ),
          const SizedBox(height: 6),
          const Text('Ticket 000000'),
          const SizedBox(height: 12),
          Row(
            children: [
              _detail(c, 'VOLUME', '0.00 lots'),
              _detail(c, 'OPEN PRICE', '1.08450'),
              _detail(c, 'CURRENT PRICE', '1.08510'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryGrid(MamColors c) {
    final metrics = <(String, String, Color)>[
      ('FLOATING P/L', _cash(_floating), _floating >= 0 ? c.green : c.red),
      ('TOTAL VOLUME', '${_volume.toStringAsFixed(2)} Lots', c.blue),
      ('OPEN ORDERS', '${_positions.length} Positions', c.text),
      ('ORDER TYPES', '$_buys BUY · $_sells SELL', c.muted),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: metrics.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 9,
        mainAxisSpacing: 9,
        childAspectRatio: 1.9,
      ),
      itemBuilder: (context, index) {
        final metric = metrics[index];
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                metric.$1,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: MamType.label(
                  context,
                  size: 9,
                  weight: FontWeight.w900,
                  color: c.muted,
                ),
              ),
              const SizedBox(height: 6),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  metric.$2,
                  maxLines: 1,
                  style: MamType.figure(
                    context,
                    size: 14,
                    weight: FontWeight.w900,
                    color: metric.$3,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _positionCard(MamColors c, PoolOpenPosition position) {
    final side = position.isBuy ? c.blue : c.red;
    final pnl = position.isProfit ? c.green : c.red;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  position.symbol,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: MamType.heading(
                    context,
                    size: 14,
                    weight: FontWeight.w900,
                    color: c.text,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: side.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  position.type.toUpperCase(),
                  style: MamType.label(
                    context,
                    size: 9,
                    weight: FontWeight.w900,
                    color: side,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _cash(position.profit),
                style: MamType.figure(
                  context,
                  size: 13,
                  weight: FontWeight.w900,
                  color: pnl,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            position.ticket.isEmpty ? 'Ticket —' : 'Ticket ${position.ticket}',
            style: MamType.mono(context, size: 10, color: c.muted),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _detail(c, 'VOLUME', '${position.volume} lots'),
              _detail(c, 'OPEN PRICE', position.openPrice),
              _detail(
                c,
                'CURRENT PRICE',
                position.currentPrice,
                color: position.currentPrice == '—' ? c.muted : c.blue,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: c.border),
          const SizedBox(height: 9),
          Row(
            children: [
              _detail(c, 'SWAP', position.swap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'OPEN TIME',
                      style: MamType.label(
                        context,
                        size: 8,
                        weight: FontWeight.w800,
                        color: c.muted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      position.openTime.isEmpty ? '—' : position.openTime,
                      textAlign: TextAlign.right,
                      style: MamType.body(
                        context,
                        size: 10,
                        weight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (position.comment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              position.comment,
              style: MamType.body(context, size: 10, color: c.muted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _detail(MamColors c, String label, String value, {Color? color}) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MamType.label(
              context,
              size: 8,
              weight: FontWeight.w800,
              color: c.muted,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: MamType.figure(
              context,
              size: 10,
              weight: FontWeight.w800,
              color: color ?? c.text,
            ),
          ),
        ],
      ),
    );
  }

  Widget _messageState(
    MamColors c,
    IconData icon,
    String title,
    String message, {
    bool retry = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 38, color: c.muted),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: MamType.heading(
                context,
                size: 14,
                weight: FontWeight.w800,
                color: c.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: MamType.body(
                context,
                size: 11,
                color: c.muted,
                height: 1.4,
              ),
            ),
            if (retry) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () {
                  AppHaptics.selectionClick();
                  loadPositions();
                },
                icon: const Icon(LucideIcons.refreshCw, size: 15),
                label: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
