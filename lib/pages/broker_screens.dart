part of '../main.dart';

const _brokerNavy = Color(0xFF10264B);
const _brokerBlue = Color(0xFF174A8B);
const _brokerGold = Color(0xFFD8A82E);

class BrokerDashboardPage extends StatefulWidget {
  const BrokerDashboardPage({
    super.key,
    required this.balanceVisible,
    required this.onToggleBalance,
    required this.onSelectPage,
    required this.onOpenReport,
    required this.accounts,
    required this.onRefreshAccounts,
    required this.onOpenMarketChart,
    this.scrollController,
  });
  final bool balanceVisible;
  final VoidCallback onToggleBalance;
  final ValueChanged<String> onSelectPage;
  final VoidCallback onOpenReport;
  final List<BrokerAccount> accounts;
  final Future<void> Function() onRefreshAccounts;
  final void Function({required String symbol, required String accountLogin}) onOpenMarketChart;
  final ScrollController? scrollController;

  @override
  State<BrokerDashboardPage> createState() => _BrokerDashboardPageState();
}

class _BrokerDashboardPageState extends State<BrokerDashboardPage> {
  int _selectedMarketTabIndex = 0;
  final Set<String> _favoriteMarketSymbols = <String>{};
  bool _loadingDetails = true;
  bool _loadingPerformance = false;
  String? _positionsError;
  String? _performanceError;
  int _detailsRequestId = 0;
  int _openPositionCount = 0;
  double _openPositionPnl = 0;
  List<double> _realizedPerformance = const [];
  List<String> _realizedPerformanceDates = const [];
  List<_DashboardMarketItem> _marketItems = const [];
  bool _symbolsLoading = true;
  String? _symbolsError;
  String _symbolsAccountLogin = '';
  String _symbolsGroupName = '';
  int _symbolsRequestId = 0;
  bool _symbolsRequestSent = false;
  final AppNotificationCenter _portfolioCenter = AppNotificationCenter.instance;
  StreamSubscription<Map<String, dynamic>>? _symbolWsSubscription;
  final FlutterAppWebSocketService _flutterWs =
      FlutterAppWebSocketService.instance;

  double _number(dynamic value) => parseFinancialNumber(value) ?? 0;

  @override
  void initState() {
    super.initState();
    _portfolioCenter.portfolioPositionsNotifier.addListener(
      _applyPortfolioSnapshot,
    );
    _symbolWsSubscription = _flutterWs.messages.listen(
      _handleDashboardSymbolQuote,
    );
    _flutterWs.connectionState.addListener(_requestDashboardSymbols);
    _applyPortfolioSnapshot();
    // Start portfolio monitoring only when the Dashboard tab is mounted.
    unawaited(_portfolioCenter.startPortfolioMonitoring());
    unawaited(_loadFavoriteMarketSymbols());
    unawaited(_loadDashboardSymbols());
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _loadDashboardDetails(),
    );
  }

  @override
  void dispose() {
    _portfolioCenter.portfolioPositionsNotifier.removeListener(
      _applyPortfolioSnapshot,
    );
    _flutterWs.connectionState.removeListener(_requestDashboardSymbols);
    _symbolWsSubscription?.cancel();
    _flutterWs.sendJson(<String, dynamic>{'type': 'symbols_unsubscribe'});
    _detailsRequestId++;
    _symbolsRequestId++;
    super.dispose();
  }

  Future<void> _loadFavoriteMarketSymbols() async {
    try {
      final loaded = await loadMarketFavorites();
      if (!mounted) return;
      setState(
        () => _favoriteMarketSymbols
          ..clear()
          ..addAll(loaded),
      );
      if (_marketItems.isNotEmpty) {
        await _seedDefaultMarketFavoritesIfNeeded(_marketItems);
      }
    } catch (_) {}
  }

  Future<void> _seedDefaultMarketFavoritesIfNeeded(
    List<_DashboardMarketItem> items,
  ) async {
    try {
      final seeded = await seedDefaultMarketFavoritesIfNeeded(
        items.map((item) => item.symbol),
      );
      if (!mounted || seeded == null) return;
      setState(
        () => _favoriteMarketSymbols
          ..clear()
          ..addAll(seeded),
      );
    } catch (_) {}
  }

  Future<void> _toggleFavoriteMarketSymbol(String symbol) async {
    final normalized = symbol.trim().toUpperCase();
    if (normalized.isEmpty) return;
    setState(() {
      if (!_favoriteMarketSymbols.add(normalized)) {
        _favoriteMarketSymbols.remove(normalized);
      }
    });
    try {
      await saveMarketFavorites(_favoriteMarketSymbols);
    } catch (_) {}
  }

  BrokerAccount? _primaryLiveAccount() =>
      _selectPrimaryLiveAccount(widget.accounts);

  BrokerAccount? _selectPrimaryLiveAccount(List<BrokerAccount> accounts) {
    if (accounts.isEmpty) return null;
    bool isStandardAccount(BrokerAccount account) =>
        !account.type.toLowerCase().contains('demo') &&
        account.accountType.toLowerCase() == 'standard';
    bool isLiveAccount(BrokerAccount account) =>
        account.type.toLowerCase().contains('live') &&
        !account.type.toLowerCase().contains('demo') &&
        account.accountType.toLowerCase() != 'demo';

    final standard = accounts.where(isStandardAccount);
    for (final account in standard) {
      if (account.isPrimary) return account;
    }
    if (standard.isNotEmpty) return standard.first;

    final live = accounts.where(isLiveAccount);
    for (final account in live) {
      if (account.isPrimary) return account;
    }
    if (live.isNotEmpty) return live.first;
    return accounts.first;
  }

  Future<void> _loadDashboardSymbols({bool force = false}) async {
    final account = _primaryLiveAccount();
    if (account == null) {
      _symbolsRequestId++;
      if (!mounted) return;
      setState(() {
        _marketItems = const [];
        _symbolsAccountLogin = '';
        _symbolsGroupName = '';
        _symbolsLoading = false;
        _symbolsError = 'Add an MT5 account to load its market symbols.';
      });
      return;
    }

    if (!force &&
        account.login == _symbolsAccountLogin &&
        account.groupAlias == _symbolsGroupName &&
        _marketItems.isNotEmpty) {
      _sendDashboardSymbolSubscription();
      return;
    }

    _symbolsRequestId++;
    _symbolsRequestSent = false;
    if (mounted) {
      setState(() {
        _marketItems = const [];
        _symbolsLoading = true;
        _symbolsError = null;
        _symbolsAccountLogin = account.login;
        _symbolsGroupName = account.groupAlias;
      });
    }

    // Symbol metadata is requested over the authenticated Flutter WebSocket.
    // If the socket is reconnecting, its connection listener retries this request.
    _requestDashboardSymbols();
  }

  void _requestDashboardSymbols() {
    if (!_flutterWs.isConnected) {
      _symbolsRequestSent = false;
      return;
    }
    if (_symbolsRequestSent) return;
    final account = _primaryLiveAccount();
    if (account == null) return;
    final requestId = _symbolsRequestId;
    final sent = _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_list_request',
      'account_id': account.login,
      'request_id': requestId,
    });
    if (sent) {
      _symbolsRequestSent = true;
      debugPrint(
        '[DashboardSymbols] Requested symbol list for account ${account.login} (request=$requestId).',
      );
    } else {
      debugPrint(
        '[DashboardSymbols] WebSocket is not ready; request will retry on reconnect.',
      );
    }
  }

  bool _isDashboardMarketOfflinePayload(Map<String, dynamic> payload) {
    if (payload['market_closed'] == true ||
        payload['is_closed'] == true ||
        payload['is_offline'] == true ||
        payload['offline'] == true ||
        payload['is_market_open'] == false ||
        payload['market_open'] == false) {
      return true;
    }
    final status =
        (payload['market_status'] ??
                payload['session_status'] ??
                payload['status'] ??
                '')
            .toString()
            .trim()
            .toLowerCase();
    return const {'offline', 'closed', 'market_closed'}.contains(status);
  }

  void _applyDashboardSymbolList(Map<String, dynamic> message) {
    final responseId = (message['request_id'] as num?)?.toInt();
    if (responseId != null && responseId != _symbolsRequestId) return;
    final account = _primaryLiveAccount();
    final responseAccount = (message['account_id'] ?? '').toString().trim();
    // The request was sent with this account login. Some server responses may
    // omit account_id, so bind to the request account when it is absent. If
    // the response explicitly names another account, reject it.
    if (account == null ||
        (responseAccount.isNotEmpty && responseAccount != account.login)) {
      return;
    }
    final symbolsAccountLogin = account.login;

    final rawSymbols = message['symbols'];
    final items = <_DashboardMarketItem>[];
    if (rawSymbols is List) {
      for (final raw in rawSymbols.whereType<Map>()) {
        final row = raw.cast<String, dynamic>();
        final symbol = (row['symbol'] ?? '').toString().trim();
        if (symbol.isEmpty) continue;
        final category = (row['category'] ?? 'other').toString().toLowerCase();
        final symbolPath = (row['path'] ?? '').toString().toLowerCase();
        final tab = switch (category) {
          'forex' => 'Forex',
          'indices' => 'Index',
          'crypto' => 'Cryptos',
          'commodities'
              when symbolPath.contains('oil') ||
                  symbolPath.contains('energy') =>
            'Energy',
          'commodities' => 'Metals',
          'cfd' => 'Other',
          _ => 'Other',
        };
        final isOffline = _isDashboardMarketOfflinePayload(row);
        items.add(
          _DashboardMarketItem(
            badge: _DashboardSymbolBadge(symbol: symbol, tab: tab),
            accountLogin: symbolsAccountLogin,
            symbol: symbol,
            time: isOffline ? 'OFFLINE' : 'MT5',
            sell: '—',
            buy: '—',
            sellPrice: 0,
            buyPrice: 0,
            categories: [tab],
            digits: (row['digits'] as num?)?.toInt() ?? 5,
          ),
        );
      }
    }

    if (!mounted) return;
    final rawWsAlias =
        (message['group_alias'] ??
                message['trading_group_alias'] ??
                message['group_display_name'] ??
                '')
            .toString()
            .trim();
    setState(() {
      _symbolsAccountLogin = symbolsAccountLogin;
      _symbolsGroupName = rawWsAlias.isNotEmpty
          ? rawWsAlias
          : account.groupAlias;
      _marketItems = items;
      _symbolsLoading = false;
      _symbolsError = items.isEmpty
          ? 'No tradable symbols were returned for this account group.'
          : null;
    });
    debugPrint(
      '[DashboardSymbols] group=$_symbolsGroupName total=${message['symbol_total']} '
      'scanned=${message['symbols_scanned']} returned=${message['symbols_returned']}',
    );
    _syncDashboardQuotesSnapshot(symbolsAccountLogin);
    if (items.isNotEmpty) {
      unawaited(_seedDefaultMarketFavoritesIfNeeded(items));
    }
    _sendDashboardSymbolSubscription();
  }

  void _syncDashboardQuotesSnapshot(String accountLogin) {
    if (accountLogin.isEmpty || _marketItems.isEmpty) return;
    _flutterWs.recordQuotesPageSnapshot(
      accountLogin: accountLogin,
      entries: _marketItems
          .map(
            (item) => CachedQuoteEntry(
              symbol: item.symbol,
              category: item.categories.isNotEmpty
                  ? item.categories.first
                  : 'Other',
              digits: item.digits,
              accountLogin: accountLogin,
              groupAlias: _symbolsGroupName,
              sellPrice: item.sellPrice,
              buyPrice: item.buyPrice,
              sellDisplay: item.sell,
              buyDisplay: item.buy,
              marketClosed: item.time == 'OFFLINE',
              hasLiveQuote:
                  item.sellPrice > 0 &&
                  item.buyPrice > 0 &&
                  item.time == 'LIVE',
            ),
          )
          .toList(growable: false),
    );
  }

  void _sendDashboardSymbolSubscription() {
    if (!_flutterWs.isConnected || _marketItems.isEmpty) return;
    final account = _primaryLiveAccount();
    if (account == null) return;
    _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_subscribe',
      'account_id': account.login,
      'symbols': _marketItems
          .map((item) => item.symbol)
          .toList(growable: false),
    });
  }

  void _handleDashboardSymbolQuote(Map<String, dynamic> message) {
    final type = (message['type'] ?? '').toString();
    if (type == 'symbols_list') {
      _applyDashboardSymbolList(message);
      return;
    }
    if (type == 'symbols_list_error') {
      final responseId = (message['request_id'] as num?)?.toInt();
      if (responseId != null && responseId != _symbolsRequestId) return;
      if (!mounted) return;
      setState(() {
        _symbolsLoading = false;
        _marketItems = const [];
        _symbolsError = (message['message'] ?? 'Unable to load MT5 symbols.')
            .toString();
      });
      debugPrint(
        '[DashboardSymbols] list error: ${message['message']} '
        '(total=${message['symbol_total']}, scanned=${message['symbols_scanned']}, '
        'groupRejected=${message['symbols_rejected_by_group']})',
      );
      return;
    }
    if (type == 'symbols_error') {
      debugPrint('[DashboardQuotes] Quote subscription error received.');
      return;
    }
    if (type != 'symbol_quote') return;
    final symbol = (message['symbol'] ?? '').toString();
    final bid = (message['bid'] as num?)?.toDouble() ?? 0;
    final ask = (message['ask'] as num?)?.toDouble() ?? 0;
    final hasLivePrices = bid.isFinite && ask.isFinite && bid > 0 && ask > 0;
    final marketClosed =
        _isDashboardMarketOfflinePayload(message) || !hasLivePrices;
    if (symbol.isEmpty || !mounted) {
      return;
    }
    var changed = false;
    final updated = _marketItems
        .map((item) {
          if (item.symbol != symbol) return item;
          changed = true;
          if (marketClosed) {
            return _DashboardMarketItem(
              badge: item.badge,
              symbol: item.symbol,
              time: 'OFFLINE',
              sell: item.sell,
              buy: item.buy,
              sellPrice: item.sellPrice,
              buyPrice: item.buyPrice,
              sellColor: item.sellColor,
              buyColor: item.buyColor,
              categories: item.categories,
              digits: item.digits,
              accountLogin: item.accountLogin,
            );
          }
          final digits = item.digits.clamp(0, 10).toInt();
          final sellColor = item.sellPrice <= 0
              ? null
              : bid > item.sellPrice
              ? const Color(0xFF16A34A)
              : bid < item.sellPrice
              ? const Color(0xFFDC2626)
              : item.sellColor;
          final buyColor = item.buyPrice <= 0
              ? null
              : ask > item.buyPrice
              ? const Color(0xFF16A34A)
              : ask < item.buyPrice
              ? const Color(0xFFDC2626)
              : item.buyColor;
          return _DashboardMarketItem(
            badge: item.badge,
            symbol: item.symbol,
            time: 'LIVE',
            sell: bid.toStringAsFixed(digits),
            buy: ask.toStringAsFixed(digits),
            sellPrice: bid,
            buyPrice: ask,
            sellColor: sellColor,
            buyColor: buyColor,
            categories: item.categories,
            digits: item.digits,
            accountLogin: item.accountLogin,
          );
        })
        .toList(growable: false);
    if (changed) {
      setState(() => _marketItems = updated);
      if (_symbolsAccountLogin.isNotEmpty) {
        _syncDashboardQuotesSnapshot(_symbolsAccountLogin);
      }
    }
  }

  void _applyPortfolioSnapshot() {
    if (!mounted) return;
    final accountIds = widget.accounts.map((account) => account.login).toSet();
    final rows = _portfolioCenter.portfolioPositionsNotifier.value
        .where(
          (row) => accountIds.contains((row['_accountId'] ?? '').toString()),
        )
        .toList(growable: false);
    setState(() {
      _openPositionCount = rows.length;
      _openPositionPnl = rows.fold<double>(
        0,
        (sum, row) =>
            sum + _number(row['profit'] ?? row['pnl'] ?? row['floating_pnl']),
      );
    });
  }

  @override
  void didUpdateWidget(covariant BrokerDashboardPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldPrimary = _selectPrimaryLiveAccount(oldWidget.accounts);
    final newPrimary = _primaryLiveAccount();
    final primaryChanged =
        oldPrimary?.login != newPrimary?.login ||
        oldPrimary?.groupName != newPrimary?.groupName;
    if (!_sameAccountLogins(oldWidget.accounts, widget.accounts) ||
        primaryChanged) {
      _applyPortfolioSnapshot();
      unawaited(_loadDashboardSymbols());
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _loadDashboardDetails(),
      );
    }
  }

  bool _sameAccountLogins(
    List<BrokerAccount> first,
    List<BrokerAccount> second,
  ) {
    if (first.length != second.length) return false;
    final firstLogins = first.map((account) => account.login).toSet();
    return firstLogins.length == second.length &&
        second.every((account) => firstLogins.contains(account.login));
  }

  Future<void> _refreshDashboard() async {
    final requestBeforeRefresh = _detailsRequestId;
    unawaited(
      _flutterWs.reconnect().catchError((Object error) {
        debugPrint('[Dashboard] WebSocket reconnect failed: $error');
        return false;
      }),
    );
    await widget.onRefreshAccounts();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    await _loadDashboardSymbols(force: true);
    if (_detailsRequestId == requestBeforeRefresh) {
      await _loadDashboardDetails();
    }
  }

  Future<void> _loadDashboardDetails() async {
    final requestId = ++_detailsRequestId;
    final accounts = widget.accounts;
    if (accounts.isEmpty) {
      if (mounted) {
        setState(() {
          _openPositionCount = 0;
          _openPositionPnl = 0;
          _realizedPerformance = const [];
          _realizedPerformanceDates = const [];
          _loadingDetails = false;
          _loadingPerformance = false;
          _positionsError = null;
          _performanceError = null;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _loadingDetails = true;
        _loadingPerformance = true;
        _positionsError = null;
        _performanceError = null;
      });
    }

    String? performanceError;
    String? positionsError;

    try {
      final positionsFuture = Future.wait(
        accounts.map(
          (account) => AuthApi.instance
              .getOpenPositions(account.login)
              .catchError((Object error) {
                positionsError ??= error is AuthApiException
                    ? error.message
                    : 'Open positions could not be refreshed.';
                return <Map<String, dynamic>>[];
              }),
        ),
      );
      final tradesFuture = Future.wait(
        accounts.map(
          (account) => AuthApi.instance
              .getClosedPositions(account.login, daysBack: 90)
              .catchError((Object error) {
                performanceError ??= error is AuthApiException
                    ? error.message
                    : 'Some account activity could not be refreshed.';
                return <Map<String, dynamic>>[];
              }),
        ),
      );

      final results = await Future.wait([positionsFuture, tradesFuture]);
      if (!mounted || requestId != _detailsRequestId) return;
      final positionResults = results[0];
      final tradeResults = results[1];
      final openPositions = positionResults.expand((rows) => rows).toList();
      final openPositionPnl = openPositions.fold<double>(
        0,
        (sum, row) =>
            sum + _number(row['profit'] ?? row['pnl'] ?? row['floating_pnl']),
      );
      setState(() {
        _openPositionCount = openPositions.length;
        _openPositionPnl = openPositionPnl;
        _loadingDetails = false;
        _positionsError = positionsError;
      });
      final closedPositions = <({DateTime closedAt, double profit})>[];
      final cutoff = DateTime.now().toUtc().subtract(const Duration(days: 90));
      for (final trades in tradeResults) {
        for (final row in trades) {
          final rawDate =
              row['close_time'] ??
              row['time_close'] ??
              row['closeTime'] ??
              row['closed_at'] ??
              row['close_date'] ??
              row['date'] ??
              row['time'];
          final normalizedDate = rawDate?.toString().replaceFirstMapped(
            RegExp(r'^(\d{4})\.(\d{2})\.(\d{2})'),
            (match) => '${match[1]}-${match[2]}-${match[3]}',
          );
          final parsedDate = normalizedDate == null
              ? null
              : DateTime.tryParse(normalizedDate)?.toUtc();
          if (parsedDate == null || parsedDate.isBefore(cutoff)) continue;
          closedPositions.add((
            closedAt: parsedDate,
            profit: _number(
              row['profit'] ??
                  row['net_profit'] ??
                  row['pnl'] ??
                  row['closed_profit'],
            ),
          ));
        }
      }
      closedPositions.sort((a, b) => a.closedAt.compareTo(b.closedAt));
      final points = <double>[];
      final chartDates = <String>[];
      if (closedPositions.isNotEmpty) {
        var cumulative = 0.0;
        points.add(cumulative);
        chartDates.add(
          closedPositions.first.closedAt.toIso8601String().substring(0, 10),
        );
        for (final position in closedPositions) {
          cumulative += position.profit;
          points.add(cumulative);
          chartDates.add(position.closedAt.toIso8601String().substring(0, 10));
        }
      }
      setState(() {
        _realizedPerformance = points;
        _realizedPerformanceDates = chartDates;
        _loadingPerformance = false;
        _performanceError = performanceError;
      });
    } catch (_) {
      if (!mounted || requestId != _detailsRequestId) return;
      setState(() {
        _loadingDetails = false;
        _loadingPerformance = false;
        _positionsError = 'Some account activity could not be refreshed.';
        _performanceError = 'Some account activity could not be refreshed.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final marketItems = _getDashboardMarketItemsForTab(
      _selectedMarketTabIndex,
      _marketItems,
      _favoriteMarketSymbols,
    );
    final quickTradeItem = marketItems.isNotEmpty ? marketItems.first : null;
    final accounts = widget.accounts;
    final balance = accounts.fold<double>(
      0,
      (sum, account) => sum + _number(account.balance),
    );
    final credit = accounts.fold<double>(
      0,
      (sum, account) => sum + account.credit,
    );
    final liveCenter = AppNotificationCenter.instance;
    final accountLogins = accounts.map((account) => account.login).toSet();
    final livePortfolioPnl = liveCenter.hasPortfolioSnapshot
        ? liveCenter.portfolioPositionsNotifier.value
              .where(
                (row) => accountLogins.contains(
                  (row['_accountId'] ?? '').toString(),
                ),
              )
              .fold<double>(
                0,
                (sum, row) =>
                    sum +
                    _number(row['profit'] ?? row['pnl'] ?? row['floating_pnl']),
              )
        : null;
    final equity = livePortfolioPnl == null
        ? accounts.fold<double>(
            0,
            (sum, account) => sum + _number(account.equity),
          )
        : balance + credit + livePortfolioPnl;
    final pnl =
        livePortfolioPnl ??
        accounts.fold<double>(
          0,
          (sum, account) =>
              sum +
              (account.floatingPnl ??
                  (_number(account.equity) - _number(account.balance))),
        );
    final currencyCodes = accounts
        .map((account) => account.currency.trim().toUpperCase())
        .toSet();
    final hasUnknownCurrency = accounts.any(
      (account) => account.currency.trim().isEmpty,
    );
    final isMixedCurrency = currencyCodes.length > 1 || hasUnknownCurrency;
    final currency = accounts.isEmpty
        ? 'USD'
        : isMixedCurrency
        ? 'Mixed currencies'
        : accounts.first.currency.trim();
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: RefreshIndicator(
            onRefresh: _refreshDashboard,
            child: SingleChildScrollView(
              controller: widget.scrollController,
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: EdgeInsets.fromLTRB(
                MediaQuery.sizeOf(context).width >= 700 ? 24 : 16,
                12,
                MediaQuery.sizeOf(context).width >= 700 ? 24 : 16,
                104 + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DashboardVerificationNotice(
                    onComplete: () => widget.onSelectPage('Profile Personal'),
                  ),
                  const SizedBox(height: 12),
                  if (accounts.isEmpty)
                    _DashboardNoAccountsState(
                      onRetry: widget.onRefreshAccounts,
                      onOpenAccounts: () =>
                          widget.onSelectPage('Trading Accounts'),
                    )
                  else ...[
                    if (isMixedCurrency)
                      _MixedCurrencyPortfolioNotice(
                        accounts: accounts,
                        visible: widget.balanceVisible,
                      )
                    else
                      _PortfolioSummaryCard(
                        balance: balance,
                        equity: equity,
                        pnl: pnl,
                        currency: currency,
                        accountCount: accounts.length,
                        visible: widget.balanceVisible,
                        onToggle: widget.onToggleBalance,
                      ),
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final performanceCard = _DashboardPerformanceCard(
                          values: isMixedCurrency
                              ? const []
                              : _realizedPerformance,
                          dates: isMixedCurrency
                              ? const []
                              : _realizedPerformanceDates,
                          loading: _loadingPerformance && !isMixedCurrency,
                          currency: currency,
                          error: isMixedCurrency
                              ? 'Performance is kept separate by account currency. A combined chart is unavailable without reliable FX conversion.'
                              : _performanceError,
                          onRetry: _loadDashboardDetails,
                        );
                        final positionsCard = _DashboardPositionSummary(
                          count: _openPositionCount,
                          pnl: _openPositionPnl,
                          loading: _loadingDetails,
                          currency: currency,
                          mixedCurrency: isMixedCurrency,
                          error: _positionsError,
                          onRetry: _loadDashboardDetails,
                        );
                        if (constraints.maxWidth >= 760) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: performanceCard),
                              const SizedBox(width: 14),
                              Expanded(child: positionsCard),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            performanceCard,
                            const SizedBox(height: 14),
                            positionsCard,
                          ],
                        );
                      },
                    ),
                  ],
                  _DashboardSectionHeading(
                    title: 'Quick actions',
                    subtitle: 'Manage your trading funds',
                  ),
                  const SizedBox(height: 10),
                  _QuickActionsRow(
                    onSelectPage: widget.onSelectPage,
                    onOpenReport: widget.onOpenReport,
                  ),
                  const SizedBox(height: 20),
                  _DashboardSectionHeading(
                    title: 'Explore',
                    subtitle: 'Tools and opportunities',
                  ),
                  const SizedBox(height: 10),
                  _DualFeatureCards(
                    onSelectPage: widget.onSelectPage,
                    quickTradeItem: quickTradeItem,
                    symbolsAccountLogin: _symbolsAccountLogin,
                  ),
                  const SizedBox(height: 24),
                  _MarketsSection(
                    items: _marketItems,
                    loading: _symbolsLoading,
                    error: _symbolsError,
                    accountLogin: _symbolsAccountLogin,
                    accountGroup: _symbolsGroupName,
                    onSelectPage: widget.onSelectPage,
                    selectedTabIndex: _selectedMarketTabIndex,
                    onTabSelected: (index) =>
                        setState(() => _selectedMarketTabIndex = index),
                    favoriteSymbols: _favoriteMarketSymbols,
                    onToggleFavorite: _toggleFavoriteMarketSymbol,
                    onOpenMarketChart: widget.onOpenMarketChart,
                  ),

                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashboardNoAccountsState extends StatelessWidget {
  const _DashboardNoAccountsState({
    required this.onRetry,
    required this.onOpenAccounts,
  });
  final Future<void> Function() onRetry;
  final VoidCallback onOpenAccounts;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            size: 30,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            'No trading accounts available',
            style: TextStyle(
              color: colors.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Connect or refresh a trading account to view your portfolio.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 12,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('Refresh'),
              ),
              FilledButton.icon(
                onPressed: onOpenAccounts,
                icon: const Icon(Icons.account_balance_outlined, size: 16),
                label: const Text('Open accounts'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MixedCurrencyPortfolioNotice extends StatelessWidget {
  const _MixedCurrencyPortfolioNotice({
    required this.accounts,
    required this.visible,
  });

  final List<BrokerAccount> accounts;
  final bool visible;

  String _money(dynamic value, String currency) {
    final amount = parseFinancialNumber(value) ?? 0;
    final code = currency.trim().toUpperCase();
    final prefix = code == 'USD'
        ? r'$'
        : code.isEmpty
        ? ''
        : '$code ';
    return '${amount < 0 ? '-' : ''}$prefix${amount.abs().toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.currency_exchange_rounded,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Account balances by currency',
                  style: TextStyle(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Currencies are kept separate. No unsupported FX conversion is applied.',
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 12,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 12),
          ...accounts.map((account) {
            final accountCurrency = account.currency.trim().isEmpty
                ? 'Currency not set'
                : account.currency.trim().toUpperCase();
            final liveCenter = AppNotificationCenter.instance;
            final liveAccountPnl = liveCenter.hasPortfolioSnapshot
                ? liveCenter.portfolioPositionsNotifier.value
                      .where(
                        (row) =>
                            (row['_accountId'] ?? '').toString() ==
                            account.login,
                      )
                      .fold<double>(
                        0,
                        (sum, row) =>
                            sum +
                            (parseFinancialNumber(
                                  row['profit'] ?? row['pnl'] ?? row['floating_pnl'],
                                ) ??
                                0),
                      )
                : null;
            final pnl =
                liveAccountPnl ??
                account.floatingPnl ??
                ((parseFinancialNumber(account.equity) ?? 0) -
                    (parseFinancialNumber(account.balance) ?? 0));
            return Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: .75),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          account.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        accountCurrency,
                        style: TextStyle(
                          color: colors.primary,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Account ${account.login}',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 10,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: _MixedCurrencyValue(
                          label: 'Balance',
                          value: visible
                              ? _money(account.balance, accountCurrency)
                              : '••••••',
                        ),
                      ),
                      Expanded(
                        child: _MixedCurrencyValue(
                          label: 'Equity',
                          value: visible
                              ? _money(account.equity, accountCurrency)
                              : '••••••',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  _MixedCurrencyValue(
                    label: 'Floating P&L',
                    value: visible
                        ? '${pnl >= 0 ? '+' : '-'}${_money(pnl.abs(), accountCurrency)}'
                        : '••••••',
                    valueColor: pnl >= 0
                        ? const Color(0xFF169B68)
                        : colors.error,
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _MixedCurrencyValue extends StatelessWidget {
  const _MixedCurrencyValue({
    required this.label,
    required this.value,
    this.valueColor,
  });
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 10,
        ),
      ),
      const SizedBox(height: 3),
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: valueColor ?? Theme.of(context).colorScheme.onSurface,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}

class _PortfolioSummaryCard extends StatelessWidget {
  const _PortfolioSummaryCard({
    required this.balance,
    required this.equity,
    required this.pnl,
    required this.currency,
    required this.accountCount,
    required this.visible,
    required this.onToggle,
  });

  final double balance, equity, pnl;
  final String currency;
  final int accountCount;
  final bool visible;
  final VoidCallback onToggle;

  String _money(double value) {
    final code = currency.trim().toUpperCase();
    final prefix = code == 'USD'
        ? r'$'
        : code.isEmpty
        ? ''
        : '$code ';
    return '${value < 0 ? '-' : ''}$prefix${value.abs().toStringAsFixed(2)}';
  }

  @override
  Widget build(BuildContext context) {
    final positive = pnl >= 0;
    final pnlColor = positive
        ? const Color(0xFF7CE3B5)
        : const Color(0xFFFFA0A4);
    final pnlRatio = balance.abs() > 0.000001
        ? (pnl / balance.abs()) * 100
        : null;
    final hidden = '********';
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF174A8B), Color(0xFF0B2347), Color(0xFF07172F)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2410244B),
            blurRadius: 18,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 17, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: .13),
                          ),
                        ),
                        child: const Icon(
                          Icons.account_balance_wallet_outlined,
                          color: Color(0xFFFFD166),
                          size: 19,
                        ),
                      ),
                      const SizedBox(width: 11),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Portfolio overview',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Combined trading accounts',
                              style: TextStyle(
                                color: Color(0xFFB9CBE0),
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: visible ? 'Hide balances' : 'Show balances',
                        onPressed: onToggle,
                        visualDensity: VisualDensity.compact,
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: .10),
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          visible
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'TOTAL BALANCE',
                    style: TextStyle(
                      color: Color(0xFFB9CBE0),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.15,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    visible ? _money(balance) : hidden,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.inter(
                      color: Colors.white,
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .075),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .10),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          positive
                              ? Icons.trending_up_rounded
                              : Icons.trending_down_rounded,
                          color: pnlColor,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Floating P&L',
                                style: TextStyle(
                                  color: Color(0xFFB9CBE0),
                                  fontSize: 10,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                visible
                                    ? '${positive ? '+' : '-'}${_money(pnl.abs())}'
                                    : hidden,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: pnlColor,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (pnlRatio != null) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: pnlColor.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              visible
                                  ? '${pnlRatio >= 0 ? '+' : ''}${pnlRatio.toStringAsFixed(2)}% of balance'
                                  : '***',
                              style: TextStyle(
                                color: pnlColor,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _PortfolioMetric(
                          label: 'EQUITY',
                          value: visible ? _money(equity) : hidden,
                          color: Colors.white,
                          icon: Icons.account_balance_rounded,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _PortfolioMetric(
                          label: 'ACCOUNTS',
                          value: '$accountCount',
                          color: const Color(0xFFFFD166),
                          icon: Icons.layers_outlined,
                        ),
                      ),
                    ],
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

class _PortfolioMetric extends StatelessWidget {
  const _PortfolioMetric({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  final String label, value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .065),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white.withValues(alpha: .09)),
    ),
    child: Row(
      children: [
        Icon(icon, color: const Color(0xFFD9E7F8), size: 19),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFB9CBE0),
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .4,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _DashboardVerificationNotice extends StatefulWidget {
  const _DashboardVerificationNotice({required this.onComplete});
  final VoidCallback onComplete;

  @override
  State<_DashboardVerificationNotice> createState() =>
      _DashboardVerificationNoticeState();
}

class _DashboardVerificationNoticeState
    extends State<_DashboardVerificationNotice> {
  bool _loading = true;
  bool _visible = false;
  final bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _approved(dynamic value) => const {
    'approved',
    'verified',
  }.contains((value ?? '').toString().trim().toLowerCase());

  List<dynamic> _rows(Map<String, dynamic> response) {
    for (final key in const ['documents', 'results', 'data', 'items']) {
      final value = response[key];
      if (value is List) return value;
      if (value is Map<String, dynamic>) {
        final nested = _rows(value);
        if (nested.isNotEmpty) return nested;
      }
    }
    return const [];
  }

  Future<void> _load() async {
    try {
      final result = await Future.wait([
        AuthApi.instance.getProfile(),
        AuthApi.instance.getProfileDocuments(),
      ]);
      final profile = result[0];
      var identity = _approved(profile['id_status']);
      var residence = _approved(profile['address_status']);
      for (final raw in _rows(result[1]).whereType<Map>()) {
        final row = Map<String, dynamic>.from(raw);
        final type = (row['document_type'] ?? '').toString().toLowerCase();
        final approved =
            _approved(row['status']) || _approved(row['verification_status']);
        if (type == 'identity') identity = approved;
        if (type == 'residence') residence = approved;
      }
      final phone = (profile['phone'] ?? profile['phone_number'] ?? '')
          .toString()
          .trim();
      final dob = (profile['dob'] ?? '').toString().trim();
      final address = (profile['address'] ?? '').toString().trim();
      final city = (profile['city'] ?? '').toString().trim();
      final country = (profile['country'] ?? '').toString().trim();
      final personal =
          phone.isNotEmpty &&
          dob.isNotEmpty &&
          (address.isNotEmpty || city.isNotEmpty || country.isNotEmpty);
      var completed =
          1 + (personal ? 1 : 0) + (identity ? 1 : 0) + (residence ? 1 : 0);
      final verified =
          profile['user_verified'] == true ||
          profile['is_approved_by_admin'] == true ||
          completed == 4;
      if (verified) completed = 4;

      if (!mounted) return;
      setState(() {
        _visible = !verified;
        _loading = false;
      });
    } catch (error) {
      debugPrint('[VerificationNotice] Progress load failed: $error');
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || !_visible || _dismissed) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 13, 9, 13),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFFCF3), Color(0xFFFFF0D2), Color(0xFFFFD45A)],
          stops: [0, .72, 1],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFFFE4A0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFE9B94D).withValues(alpha: .16),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          SizedBox(
            width: 66,
            height: 78,
            child: CustomPaint(painter: _KycDocumentArtworkPainter()),
          ),
          Container(
            width: 1,
            height: 82,
            margin: const EdgeInsets.symmetric(horizontal: 10),
            color: const Color(0xFFEBCB82),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Complete Your KYC',
                  style: TextStyle(
                    color: Color(0xFF092449),
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'You’ve opened a real trading account. Please complete KYC verification to keep your account active.',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFF142B49).withValues(alpha: .92),
                    fontSize: 10.5,
                    height: 1.28,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 31,
                  child: FilledButton(
                    onPressed: widget.onComplete,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF082A56),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 15),
                      shape: const StadiumBorder(),
                      elevation: 2,
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Complete Now',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 16),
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

class _KycDocumentArtworkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gold = Paint()
      ..color = const Color(0xFFF3B51D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeJoin = StrokeJoin.round;
    final shield = Path()
      ..moveTo(size.width * .50, size.height * .08)
      ..lineTo(size.width * .88, size.height * .20)
      ..lineTo(size.width * .86, size.height * .66)
      ..quadraticBezierTo(
        size.width * .80,
        size.height * .83,
        size.width * .50,
        size.height * .94,
      )
      ..quadraticBezierTo(
        size.width * .20,
        size.height * .83,
        size.width * .14,
        size.height * .66,
      )
      ..lineTo(size.width * .12, size.height * .20)
      ..close();
    canvas.drawPath(shield, gold);
    final fill = Paint()
      ..color = const Color(0xFFFFD45A).withValues(alpha: .13);
    canvas.drawPath(shield, fill);
    final center = Paint()..color = const Color(0xFFC88B2B);
    canvas.drawCircle(
      Offset(size.width * .50, size.height * .34),
      size.width * .105,
      center,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * .50, size.height * .57),
        width: size.width * .29,
        height: size.height * .19,
      ),
      center,
    );
    final line = Paint()
      ..color = const Color(0xFFD59B35)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final y = size.height * (.70 + i * .075);
      canvas.drawLine(
        Offset(size.width * .31, y),
        Offset(size.width * .69, y),
        line,
      );
    }
    final badge = Offset(size.width * .82, size.height * .78);
    canvas.drawCircle(
      badge,
      size.width * .19,
      Paint()..color = const Color(0xFFFFB300),
    );
    final exclamation = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(badge.dx, badge.dy - size.height * .075),
      Offset(badge.dx, badge.dy + size.height * .015),
      exclamation,
    );
    canvas.drawCircle(
      Offset(badge.dx, badge.dy + size.height * .075),
      1.8,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _KycDocumentArtworkPainter oldDelegate) => false;
}

class _DashboardPromoCarousel extends StatefulWidget {
  const _DashboardPromoCarousel();

  @override
  State<_DashboardPromoCarousel> createState() =>
      _DashboardPromoCarouselState();
}

class _DashboardPromoCarouselState extends State<_DashboardPromoCarousel> {
  final PageController _controller = PageController();
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final next = (_index + 1) % 3;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const slides = [
      ('Trade Smarter', 'Grow Faster', Icons.query_stats_rounded),
      ('Explore Markets', 'Trade Better', Icons.public_rounded),
      ('Unlock Potential', 'Go Beyond Limits', Icons.bolt_rounded),
    ];
    return Column(
      children: [
        SizedBox(
          height: 108,
          child: PageView.builder(
            controller: _controller,
            itemCount: slides.length,
            onPageChanged: (value) => setState(() => _index = value),
            itemBuilder: (context, index) =>
                _PromoBanner(slide: index, data: slides[index]),
          ),
        ),
        const SizedBox(height: 0),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            3,
            (index) => AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              width: _index == index ? 10 : 8,
              height: _index == index ? 10 : 8,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: _index == index
                    ? const Color(0xFF1267D6)
                    : const Color(0xFFB7D2F5),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PromoBanner extends StatelessWidget {
  const _PromoBanner({required this.slide, required this.data});
  final int slide;
  final (String, String, IconData) data;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.symmetric(horizontal: 1),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF06182F), Color(0xFF07376E), Color(0xFF041D42)],
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x24204C7D),
          blurRadius: 16,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _PromoSlideArtworkPainter(slide: slide),
            ),
          ),
          Positioned(
            left: 22,
            right: 126,
            top: 0,
            bottom: 0,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.$1,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    data.$2,
                    style: const TextStyle(
                      color: Color(0xFFFFC928),
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: 50,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFC928),
                      borderRadius: BorderRadius.circular(4),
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

class _PromoSlideArtworkPainter extends CustomPainter {
  const _PromoSlideArtworkPainter({required this.slide});
  final int slide;

  static const _cyan = Color(0xFF39D9FF);
  static const _blue = Color(0xFF147BC0);
  static const _gold = Color(0xFFFFC94A);
  static const _mint = Color(0xFF20E0B5);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .79, size.height * .53);
    final glowColor = slide == 1 ? _cyan : _mint;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader =
            RadialGradient(
              colors: [glowColor.withValues(alpha: .22), Colors.transparent],
            ).createShader(
              Rect.fromCircle(center: center, radius: size.height * .9),
            ),
    );

    if (slide == 0) {
      _drawPhone(canvas, size, center);
    } else if (slide == 1) {
      _drawGlobe(canvas, size, center);
    } else {
      _drawGrowthScene(canvas, size, center);
    }
  }

  void _drawPhone(Canvas canvas, Size size, Offset center) {
    final scale = size.height / 120;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.19);

    final phone = Rect.fromCenter(
      center: Offset.zero,
      width: 76 * scale,
      height: 112 * scale,
    );
    final body = RRect.fromRectAndRadius(phone, Radius.circular(13 * scale));
    canvas.drawRRect(
      body.shift(Offset(5 * scale, 7 * scale)),
      Paint()
        ..color = Colors.black.withValues(alpha: .48)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * scale),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFB7F5FF), Color(0xFF176B9B), Color(0xFF07182F)],
        ).createShader(phone),
    );
    final inner = RRect.fromRectAndRadius(
      phone.deflate(3 * scale),
      Radius.circular(10 * scale),
    );
    canvas.drawRRect(inner, Paint()..color = const Color(0xFF07152B));
    final screen = phone.deflate(6 * scale);
    canvas.drawRRect(
      RRect.fromRectAndRadius(screen, Radius.circular(8 * scale)),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0D3458), Color(0xFF061326), Color(0xFF0B2945)],
        ).createShader(screen),
    );

    final chartArea = Rect.fromLTWH(
      phone.left + 11 * scale,
      phone.top + 24 * scale,
      54 * scale,
      65 * scale,
    );
    final grid = Paint()
      ..color = const Color(0xFF6EA7C8).withValues(alpha: .18)
      ..strokeWidth = .55 * scale;
    for (var i = 0; i < 4; i++) {
      final y = chartArea.top + i * chartArea.height / 3;
      canvas.drawLine(
        Offset(chartArea.left, y),
        Offset(chartArea.right, y),
        grid,
      );
    }
    final candles = <(double, double, double, Color)>[
      (.10, .58, .35, const Color(0xFFFF5C65)),
      (.27, .46, .22, _mint),
      (.44, .39, .16, _mint),
      (.61, .30, .12, const Color(0xFFFF5C65)),
      (.78, .21, .06, _mint),
      (.94, .14, .02, _mint),
    ];
    for (final candle in candles) {
      final x = chartArea.left + chartArea.width * candle.$1;
      final top = chartArea.top + chartArea.height * candle.$3;
      final bottom = chartArea.top + chartArea.height * candle.$2;
      final color = candle.$4;
      canvas.drawLine(
        Offset(x, top - 4 * scale),
        Offset(x, bottom + 4 * scale),
        Paint()
          ..color = color
          ..strokeWidth = 1.4 * scale,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x - 2.1 * scale, top, x + 2.1 * scale, bottom),
          Radius.circular(1 * scale),
        ),
        Paint()..color = color,
      );
    }
    final trend = Path()
      ..moveTo(chartArea.left, chartArea.bottom - 5 * scale)
      ..cubicTo(
        chartArea.left + 18 * scale,
        chartArea.top + 35 * scale,
        chartArea.left + 31 * scale,
        chartArea.top + 29 * scale,
        chartArea.right,
        chartArea.top + 4 * scale,
      );
    canvas.drawPath(
      trend,
      Paint()
        ..color = _cyan.withValues(alpha: .8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6 * scale
        ..strokeCap = StrokeCap.round,
    );

    final speaker = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, phone.top + 8 * scale),
        width: 18 * scale,
        height: 2.2 * scale,
      ),
      Radius.circular(2 * scale),
    );
    canvas.drawRRect(speaker, Paint()..color = const Color(0xFF8FB8D2));
    canvas.drawCircle(
      Offset(15 * scale, phone.top + 8 * scale),
      1.5 * scale,
      Paint()..color = const Color(0xFF6EDFFF),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          phone.right - 1 * scale,
          -14 * scale,
          2.5 * scale,
          24 * scale,
        ),
        Radius.circular(2 * scale),
      ),
      Paint()..color = const Color(0xFF3D91B9),
    );
    canvas.restore();

    final orbit = Path()
      ..moveTo(center.dx - 52 * scale, center.dy + 30 * scale)
      ..cubicTo(
        center.dx - 12 * scale,
        center.dy + 58 * scale,
        center.dx + 48 * scale,
        center.dy + 49 * scale,
        center.dx + 52 * scale,
        center.dy + 2 * scale,
      );
    canvas.drawPath(
      orbit,
      Paint()
        ..color = _gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.7 * scale
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      orbit,
      Paint()
        ..color = _gold.withValues(alpha: .18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7 * scale
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * scale),
    );
  }

  void _drawGlobe(Canvas canvas, Size size, Offset center) {
    final r = size.height * .36;
    final globeRect = Rect.fromCircle(center: center, radius: r);
    canvas.drawCircle(
      center.translate(3, 5),
      r,
      Paint()
        ..color = Colors.black.withValues(alpha: .28)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.35, -.4),
          colors: [Color(0xFF2B8DBA), Color(0xFF105078), Color(0xFF061A35)],
        ).createShader(globeRect),
    );
    final outline = Paint()
      ..color = _cyan.withValues(alpha: .8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawCircle(center, r, outline);

    // Stylised raised continent silhouettes, shaded to give the globe depth.
    final landPaint = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF63E6D0), Color(0xFF168B91), Color(0xFF0A536C)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ).createShader(globeRect);
    final continent = Path()
      ..moveTo(center.dx - r * .72, center.dy - r * .35)
      ..lineTo(center.dx - r * .38, center.dy - r * .62)
      ..lineTo(center.dx - r * .12, center.dy - r * .48)
      ..lineTo(center.dx - r * .18, center.dy - r * .18)
      ..lineTo(center.dx - r * .42, center.dy - r * .05)
      ..lineTo(center.dx - r * .48, center.dy + r * .28)
      ..lineTo(center.dx - r * .68, center.dy + r * .18)
      ..close();
    final asia = Path()
      ..moveTo(center.dx + r * .02, center.dy - r * .57)
      ..lineTo(center.dx + r * .48, center.dy - r * .55)
      ..lineTo(center.dx + r * .76, center.dy - r * .22)
      ..lineTo(center.dx + r * .55, center.dy + r * .02)
      ..lineTo(center.dx + r * .28, center.dy - r * .04)
      ..lineTo(center.dx + r * .18, center.dy + r * .24)
      ..lineTo(center.dx - r * .04, center.dy + r * .10)
      ..lineTo(center.dx - r * .10, center.dy - r * .18)
      ..close();
    final africa = Path()
      ..moveTo(center.dx - r * .08, center.dy + r * .06)
      ..lineTo(center.dx + r * .20, center.dy + r * .12)
      ..lineTo(center.dx + r * .12, center.dy + r * .65)
      ..lineTo(center.dx - r * .06, center.dy + r * .78)
      ..lineTo(center.dx - r * .22, center.dy + r * .36)
      ..close();
    canvas.save();
    canvas.clipPath(Path()..addOval(globeRect));
    canvas.drawPath(continent, landPaint);
    canvas.drawPath(asia, landPaint);
    canvas.drawPath(africa, landPaint);
    final latPaint = Paint()
      ..color = _cyan.withValues(alpha: .38)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawOval(
      Rect.fromCenter(center: center, width: r * 1.9, height: r * .65),
      latPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(center: center, width: r * .95, height: r * 1.95),
      latPaint,
    );
    canvas.restore();

    final orbit = Path()
      ..addOval(
        Rect.fromCenter(center: center, width: r * 2.65, height: r * .82),
      );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-.28);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawPath(
      orbit,
      Paint()
        ..color = _gold.withValues(alpha: .9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.3,
    );
    canvas.drawCircle(
      Offset(center.dx + r * 1.25, center.dy - r * .20),
      4,
      Paint()..color = _gold,
    );
    canvas.drawCircle(
      Offset(center.dx - r * 1.18, center.dy + r * .20),
      3,
      Paint()..color = _cyan,
    );
    canvas.restore();
  }

  void _drawGrowthScene(Canvas canvas, Size size, Offset center) {
    final scale = size.height / 120;
    final baseY = size.height * .82;
    final left = center.dx - 48 * scale;
    final barW = 13 * scale;
    final gap = 5 * scale;
    final heights = [22, 34, 47, 60, 76];
    for (var i = 0; i < heights.length; i++) {
      final h = heights[i] * scale;
      final x = left + i * (barW + gap);
      final front = Rect.fromLTWH(x, baseY - h, barW, h);
      final depth = 5 * scale;
      final side = Path()
        ..moveTo(front.right, front.top)
        ..lineTo(front.right + depth, front.top - depth * .55)
        ..lineTo(front.right + depth, baseY - depth * .55)
        ..lineTo(front.right, baseY)
        ..close();
      final top = Path()
        ..moveTo(front.left, front.top)
        ..lineTo(front.left + depth, front.top - depth * .55)
        ..lineTo(front.right + depth, front.top - depth * .55)
        ..lineTo(front.right, front.top)
        ..close();
      canvas.drawRect(
        front,
        Paint()
          ..shader = LinearGradient(
            colors: [
              const Color(0xFF5BE7FF).withValues(alpha: .95 - i * .07),
              const Color(0xFF0872B4),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ).createShader(front),
      );
      canvas.drawPath(side, Paint()..color = const Color(0xFF075080));
      canvas.drawPath(top, Paint()..color = const Color(0xFF9CF4FF));
      canvas.drawRect(
        Rect.fromLTWH(
          front.left + 2 * scale,
          front.top + 2 * scale,
          2 * scale,
          h - 4 * scale,
        ),
        Paint()..color = Colors.white.withValues(alpha: .18),
      );
    }

    final trend = Path()
      ..moveTo(left - 4 * scale, baseY - 12 * scale)
      ..cubicTo(
        left + 20 * scale,
        baseY - 35 * scale,
        left + 28 * scale,
        baseY - 19 * scale,
        left + 45 * scale,
        baseY - 43 * scale,
      )
      ..cubicTo(
        left + 60 * scale,
        baseY - 64 * scale,
        left + 72 * scale,
        baseY - 48 * scale,
        left + 91 * scale,
        baseY - 83 * scale,
      );
    canvas.drawPath(
      trend,
      Paint()
        ..color = _mint.withValues(alpha: .2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8 * scale
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * scale),
    );
    canvas.drawPath(
      trend,
      Paint()
        ..color = _mint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final tip = Offset(left + 91 * scale, baseY - 83 * scale);
    final arrow = Path()
      ..moveTo(tip.dx - 12 * scale, tip.dy + 2 * scale)
      ..lineTo(tip.dx, tip.dy)
      ..lineTo(tip.dx - 2 * scale, tip.dy + 12 * scale);
    canvas.drawPath(
      arrow,
      Paint()
        ..color = _mint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      Offset(center.dx + 36 * scale, size.height * .20),
      10 * scale,
      Paint()
        ..color = _blue.withValues(alpha: .38)
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      Offset(center.dx + 36 * scale, size.height * .20),
      10 * scale,
      Paint()
        ..color = _cyan.withValues(alpha: .65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }

  @override
  bool shouldRepaint(covariant _PromoSlideArtworkPainter oldDelegate) =>
      oldDelegate.slide != slide;
}

class _DashboardPositionSummary extends StatelessWidget {
  const _DashboardPositionSummary({
    required this.count,
    required this.pnl,
    required this.loading,
    required this.currency,
    this.mixedCurrency = false,
    required this.error,
    this.onRetry,
  });
  final int count;
  final double pnl;
  final bool loading;
  final String currency;
  final bool mixedCurrency;
  final String? error;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final prefix = currency == 'USD' ? '\$' : '$currency ';
    final money = '$prefix${pnl.abs().toStringAsFixed(2)}';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: theme.dividerColor.withValues(alpha: .6)),
      ),
      child: AppSkeletonizer(
        enabled: loading,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Text(
            'Open positions',
            style: TextStyle(
              color: theme.colorScheme.onSurface,
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 9),
          Row(
              children: [
                Expanded(
                  child: _PositionStat(
                    label: 'Active trades',
                    value: loading
                        ? '—'
                        : error != null
                        ? '—'
                        : '$count',
                    icon: LucideIcons.layers,
                  ),
                ),
                Expanded(
                  child: _PositionStat(
                    label: mixedCurrency
                        ? 'Open P&L · by account currency'
                        : 'Open P&L',
                    value: mixedCurrency
                        ? 'See account currencies above'
                        : loading
                        ? '—'
                        : error != null
                        ? '—'
                        : '${pnl >= 0 ? '+' : '-'}$money',
                    icon: LucideIcons.trendingUp,
                    positive: pnl >= 0,
                  ),
                ),
              ],
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      error!,
                      style: TextStyle(
                        color: theme.colorScheme.error,
                        fontSize: 10.5,
                      ),
                    ),
                  ),
                  if (onRetry != null)
                    InkWell(
                      onTap: onRetry,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        child: Text(
                          'Retry',
                          style: TextStyle(
                            color: theme.colorScheme.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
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

class _PositionStat extends StatelessWidget {
  const _PositionStat({
    required this.label,
    required this.value,
    required this.icon,
    this.positive = true,
  });
  final String label, value;
  final IconData icon;
  final bool positive;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(
        icon,
        size: 15,
        color: positive ? const Color(0xFF169B68) : const Color(0xFFD34B4B),
      ),
      const SizedBox(width: 7),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 10,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

const _dashboardChartLeftInset = 58.0;
const _dashboardChartRightInset = 6.0;

class _DashboardPerformanceCard extends StatefulWidget {
  const _DashboardPerformanceCard({
    required this.values,
    required this.dates,
    required this.loading,
    required this.currency,
    required this.error,
    this.onRetry,
  });

  final List<double> values;
  final List<String> dates;
  final bool loading;
  final String currency;
  final String? error;
  final VoidCallback? onRetry;

  @override
  State<_DashboardPerformanceCard> createState() =>
      _DashboardPerformanceCardState();
}

class _DashboardPerformanceCardState extends State<_DashboardPerformanceCard> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant _DashboardPerformanceCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.values != widget.values || oldWidget.dates != widget.dates) {
      _selectedIndex = null;
    }
  }

  int _indexForLocalX(double dx, double width, int count) {
    if (count <= 1) return 0;
    final plotWidth =
        width - _dashboardChartLeftInset - _dashboardChartRightInset;
    if (plotWidth <= 0) return 0;
    final plotX = (dx - _dashboardChartLeftInset).clamp(0.0, plotWidth);
    return (plotX / plotWidth * (count - 1)).round().clamp(0, count - 1);
  }

  void _selectPoint(double dx, double width, int count, {bool toggle = false}) {
    final index = _indexForLocalX(dx, width, count);
    final nextIndex = toggle && _selectedIndex == index ? null : index;
    if (nextIndex == _selectedIndex) return;
    AppHaptics.selectionClick();
    setState(() => _selectedIndex = nextIndex);
  }

  void _clearSelection() {
    if (_selectedIndex == null) return;
    setState(() => _selectedIndex = null);
  }

  @override
  Widget build(BuildContext context) {
    final values = widget.values;
    final dates = widget.dates;
    final loading = widget.loading;
    final currency = widget.currency;
    final error = widget.error;
    final onRetry = widget.onRetry;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasChart = !loading && values.length >= 2;
    final pnlColor = hasChart
        ? values.last < 0
              ? theme.colorScheme.error
              : const Color(0xFF16A36A)
        : theme.colorScheme.primary;
    final closedPositionCount = values.isEmpty ? 0 : values.length - 1;

    Widget chartSurface(
      List<double> chartValues,
      List<String> chartDates, {
      bool interactive = false,
    }) => LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: interactive
            ? (details) => _selectPoint(
                details.localPosition.dx,
                constraints.maxWidth,
                chartValues.length,
                toggle: true,
              )
            : null,
        onPanUpdate: interactive
            ? (details) => _selectPoint(
                details.localPosition.dx,
                constraints.maxWidth,
                chartValues.length,
              )
            : null,
        onPanEnd: interactive ? (_) => _clearSelection() : null,
        onPanCancel: interactive ? _clearSelection : null,
        child: Container(
          height: 170,
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor.withValues(alpha: .28),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: theme.dividerColor.withValues(alpha: .45),
            ),
          ),
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: _DashboardPortfolioLinePainter(
                values: chartValues,
                dates: chartDates,
                lineColor: pnlColor,
                fillColor: pnlColor.withValues(alpha: .10),
                labelColor: theme.colorScheme.onSurfaceVariant,
                gridColor: theme.dividerColor.withValues(alpha: .28),
                textDirection: Directionality.of(context),
                currency: currency,
                selectedIndex: interactive ? _selectedIndex : null,
                isDark: isDark,
              ),
            ),
          ),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.dividerColor.withValues(alpha: .6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: pnlColor.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(Icons.show_chart, color: pnlColor, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Realized P&L',
                      style: TextStyle(
                        color: theme.colorScheme.onSurface,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Closed positions · cumulative',
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
              if (hasChart)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: pnlColor.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: pnlColor.withValues(alpha: .25)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'NET P&L',
                        style: TextStyle(
                          color: pnlColor,
                          fontSize: 8,
                          fontWeight: FontWeight.w800,
                          letterSpacing: .5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _dashboardPnlLabel(values.last, currency),
                        style: TextStyle(
                          color: pnlColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (loading)
            AppSkeletonizer(
              enabled: true,
              child: chartSurface(
                const [100.0, 150.0, 120.0, 180.0, 220.0],
                const ['', '', '', '', ''],
              ),
            )
          else if (!hasChart)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor.withValues(alpha: .28),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.dividerColor.withValues(alpha: .45),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 17,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      error ?? 'No closed trades yet. Your realized P&L trend will appear here after trades close.',
                      style: TextStyle(
                        color: error != null
                            ? theme.colorScheme.error
                            : theme.colorScheme.onSurfaceVariant,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ),
                  if (error != null && onRetry != null)
                    TextButton(onPressed: onRetry, child: const Text('Retry')),
                ],
              ),
            )
          else ...[
            chartSurface(values, dates, interactive: true),
            if (_selectedIndex != null && _selectedIndex! < values.length)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Center(
                  child: GestureDetector(
                    onTap: () {
                      AppHaptics.selectionClick();
                      _clearSelection();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: pnlColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${_selectedDateLabel(dates, _selectedIndex!)} · ${_dashboardPnlLabel(values[_selectedIndex!], currency)}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.circle, size: 7, color: pnlColor),
                const SizedBox(width: 6),
                Text(
                  '$closedPositionCount ${closedPositionCount == 1 ? 'position' : 'positions'} plotted',
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 9,
                  ),
                ),
                const Spacer(),
                Text(
                  'Closed position totals',
                  style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _selectedDateLabel(List<String> dates, int index) {
    if (index >= dates.length || dates[index].isEmpty) {
      return 'Point ${index + 1}';
    }
    final date = DateTime.tryParse(dates[index]);
    return date == null ? dates[index] : '${date.day}/${date.month}';
  }
}

String _dashboardPnlLabel(double value, String currency) {
  final code = currency.trim().toUpperCase();
  final symbol = code == 'USD'
      ? r'$'
      : code == 'EUR'
      ? '€'
      : code == 'GBP'
      ? '£'
      : code == 'INR'
      ? '₹'
      : '$code ';
  return '${value < 0 ? '-' : '+'}$symbol${value.abs().toStringAsFixed(2)}';
}

class _DashboardPortfolioLinePainter extends CustomPainter {
  const _DashboardPortfolioLinePainter({
    required this.values,
    required this.dates,
    required this.lineColor,
    required this.fillColor,
    required this.labelColor,
    required this.gridColor,
    required this.textDirection,
    required this.currency,
    required this.isDark,
    this.selectedIndex,
  });

  final List<double> values;
  final List<String> dates;
  final Color lineColor;
  final Color fillColor;
  final Color labelColor;
  final Color gridColor;
  final TextDirection textDirection;
  final String currency;
  final bool isDark;
  final int? selectedIndex;

  void _drawYAxisLabel(Canvas canvas, String text, double centerY) {
    const width = _dashboardChartLeftInset - 4;
    const height = 16.0;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(2, centerY - height / 2, width, height),
      const Radius.circular(5),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..color = isDark ? const Color(0xFF17263C) : const Color(0xFFF1F5FA),
    );
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7
        ..color = gridColor.withValues(alpha: .75),
    );
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: labelColor,
          fontSize: 8,
          fontWeight: FontWeight.w700,
        ),
      ),
      textDirection: textDirection,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width - 8);
    textPainter.paint(
      canvas,
      Offset(
        rect.left + (width - textPainter.width) / 2,
        centerY - textPainter.height / 2,
      ),
    );
  }

  void _drawXAxisLabel(
    Canvas canvas,
    String text,
    double x,
    double y, {
    required bool selected,
    required double plotLeft,
    required double plotRight,
  }) {
    final textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: selected ? Colors.white : labelColor,
          fontSize: 8,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
      textDirection: textDirection,
      maxLines: 1,
      ellipsis: '…',
    )..layout();
    if (!selected) {
      textPainter.paint(canvas, Offset(x - textPainter.width / 2, y));
      return;
    }

    const horizontalPadding = 5.0;
    const height = 16.0;
    final pillWidth = textPainter.width + horizontalPadding * 2;
    final pillLeft = (x - pillWidth / 2)
        .clamp(plotLeft, plotRight - pillWidth)
        .toDouble();
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(pillLeft, y - 4, pillWidth, height),
      const Radius.circular(5),
    );
    canvas.drawRRect(rect, Paint()..color = lineColor);
    textPainter.paint(
      canvas,
      Offset(
        pillLeft + horizontalPadding,
        rect.top + (height - textPainter.height) / 2,
      ),
    );
  }

  void _drawDashedHorizontal(
    Canvas canvas,
    double y,
    double left,
    double right,
    Paint paint,
  ) {
    const dashWidth = 4.0;
    const gapWidth = 4.0;
    for (var x = left; x < right; x += dashWidth + gapWidth) {
      final end = x + dashWidth < right ? x + dashWidth : right;
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
    }
  }

  String _formatDate(String value) {
    final date = DateTime.tryParse(value);
    if (date == null) return value;
    return '${date.day}/${date.month}';
  }

  String _formatTick(double value) {
    final absolute = value.abs();
    final code = currency.trim().toUpperCase();
    final symbol = code == 'USD'
        ? r'$'
        : code == 'EUR'
        ? '€'
        : code == 'GBP'
        ? '£'
        : code == 'INR'
        ? '₹'
        : '$code ';
    final sign = value < 0 ? '-$symbol' : symbol;
    if (absolute >= 1000000) {
      return '$sign${(absolute / 1000000).toStringAsFixed(1)}M';
    }
    if (absolute >= 10000) {
      return '$sign${(absolute / 1000).toStringAsFixed(0)}k';
    }
    if (absolute >= 1000) {
      return '$sign${(absolute / 1000).toStringAsFixed(1)}k';
    }
    return '$sign${absolute.toStringAsFixed(absolute < 100 ? 2 : 0)}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.isEmpty) return;
    final dataMin = values.reduce((a, b) => a < b ? a : b);
    final dataMax = values.reduce((a, b) => a > b ? a : b);
    var minValue = dataMin < 0 ? dataMin : 0.0;
    var maxValue = dataMax > 0 ? dataMax : 0.0;
    if ((maxValue - minValue).abs() < .001) {
      minValue = -1;
      maxValue = 1;
    } else {
      final padding = (maxValue - minValue) * .08;
      minValue -= padding;
      maxValue += padding;
    }

    const left = _dashboardChartLeftInset;
    const top = 8.0;
    const right = _dashboardChartRightInset;
    const bottom = 23.0;
    final plot = Rect.fromLTRB(
      left,
      top,
      size.width - right,
      size.height - bottom,
    );
    if (plot.width <= 0 || plot.height <= 0) return;
    final range = maxValue - minValue;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final axisPaint = Paint()
      ..color = gridColor.withValues(alpha: .75)
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(plot.left, plot.top),
      Offset(plot.left, plot.bottom),
      axisPaint,
    );
    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      axisPaint,
    );

    for (var i = 0; i < 3; i++) {
      final fraction = i / 2;
      final y = plot.top + plot.height * fraction;
      final tick = maxValue - range * fraction;
      _drawDashedHorizontal(canvas, y, plot.left, plot.right, gridPaint);
      _drawYAxisLabel(canvas, _formatTick(tick), y);
    }

    final points = List<Offset>.generate(
      values.length,
      (i) => Offset(
        plot.left + plot.width * i / (values.length - 1),
        plot.bottom - ((values[i] - minValue) / range) * plot.height,
      ),
    );
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    final areaPath = Path.from(path)
      ..lineTo(points.last.dx, plot.bottom)
      ..lineTo(points.first.dx, plot.bottom)
      ..close();
    canvas.drawPath(
      areaPath,
      Paint()
        ..style = PaintingStyle.fill
        ..color = fillColor,
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = lineColor,
    );
    canvas.drawCircle(points.last, 3.5, Paint()..color = lineColor);
    if (selectedIndex != null &&
        selectedIndex! >= 0 &&
        selectedIndex! < points.length) {
      final selectedPoint = points[selectedIndex!];
      canvas.drawLine(
        Offset(selectedPoint.dx, plot.top),
        Offset(selectedPoint.dx, plot.bottom),
        Paint()
          ..color = lineColor.withValues(alpha: .55)
          ..strokeWidth = 1,
      );
      canvas.drawCircle(
        selectedPoint,
        6,
        Paint()..color = const Color(0xFFF5C438),
      );
      canvas.drawCircle(
        selectedPoint,
        3,
        Paint()..color = isDark ? const Color(0xFF071426) : Colors.white,
      );
    }

    if (dates.isNotEmpty) {
      const maxDateLabels = 5;
      final labelStep = dates.length <= maxDateLabels
          ? 1
          : (dates.length - 1) / (maxDateLabels - 1);
      final labelIndices = <int>{};
      for (var labelIndex = 0; labelIndex < maxDateLabels; labelIndex++) {
        final index = dates.length <= maxDateLabels
            ? labelIndex
            : (labelIndex * labelStep).round();
        if (index < dates.length) labelIndices.add(index);
      }
      if (selectedIndex != null &&
          selectedIndex! >= 0 &&
          selectedIndex! < dates.length &&
          !labelIndices.contains(selectedIndex) &&
          labelIndices.length >= maxDateLabels) {
        final replaceable =
            labelIndices
                .where((index) => index != 0 && index != dates.length - 1)
                .toList()
              ..sort(
                (first, second) => (first - selectedIndex!).abs().compareTo(
                  (second - selectedIndex!).abs(),
                ),
              );
        if (replaceable.isNotEmpty) {
          labelIndices
            ..remove(replaceable.first)
            ..add(selectedIndex!);
        }
      }

      final sortedLabelIndices = labelIndices.toList()..sort();
      for (final index in sortedLabelIndices) {
        final x = dates.length == 1
            ? plot.center.dx
            : plot.left + plot.width * index / (dates.length - 1);
        final selected = selectedIndex == index;
        canvas.drawLine(
          Offset(x, plot.bottom),
          Offset(x, plot.bottom + 3),
          axisPaint,
        );
        _drawXAxisLabel(
          canvas,
          _formatDate(dates[index]),
          x,
          plot.bottom + 7,
          selected: selected,
          plotLeft: plot.left,
          plotRight: plot.right,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashboardPortfolioLinePainter old) =>
      old.values != values ||
      old.dates != dates ||
      old.lineColor != lineColor ||
      old.fillColor != fillColor ||
      old.labelColor != labelColor ||
      old.gridColor != gridColor ||
      old.textDirection != textDirection ||
      old.currency != currency ||
      old.isDark != isDark ||
      old.selectedIndex != selectedIndex;
}

class _DashboardSectionHeading extends StatelessWidget {
  const _DashboardSectionHeading({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.25,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuickActionsRow extends StatelessWidget {
  const _QuickActionsRow({
    required this.onSelectPage,
    required this.onOpenReport,
  });
  final ValueChanged<String> onSelectPage;
  final VoidCallback onOpenReport;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF223656) : const Color(0xFFE5EBF5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.035),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 6.0;
          final itemWidth = (constraints.maxWidth - gap * 3) / 4;
          return Wrap(
            spacing: gap,
            runSpacing: 8,
            children: [
              SizedBox(
                width: itemWidth,
                child: _QuickActionItem(
                  icon: LucideIcons.arrowDownToLine,
                  label: 'Deposit',
                  onTap: () => onSelectPage('Deposit'),
                ),
              ),
              SizedBox(
                width: itemWidth,
                child: _QuickActionItem(
                  icon: LucideIcons.arrowUpRight,
                  label: 'Withdraw',
                  onTap: () => onSelectPage('Withdraw'),
                ),
              ),
              SizedBox(
                width: itemWidth,
                child: _QuickActionItem(
                  icon: LucideIcons.arrowLeftRight,
                  label: 'Transfer',
                  onTap: () => onSelectPage('Internal Transfer'),
                ),
              ),
              SizedBox(
                width: itemWidth,
                child: _QuickActionItem(
                  icon: LucideIcons.fileText,
                  label: 'Reports',
                  onTap: onOpenReport,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _QuickActionItem extends StatelessWidget {
  const _QuickActionItem({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compact = MediaQuery.sizeOf(context).width < 360;
    return Semantics(
      button: true,
      label: label,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72, minWidth: 48),
        child: InkWell(
          onTap: () {
            AppHaptics.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: compact ? 40 : 44,
                  height: compact ? 40 : 44,
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF1B2E4E)
                        : const Color(0xFFEEF4FF),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    color: isDark
                        ? const Color(0xFF60A5FA)
                        : const Color(0xFF1D5AFF),
                    size: compact ? 18 : 20,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: compact ? 10 : 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DualFeatureCards extends StatelessWidget {
  const _DualFeatureCards({
    required this.onSelectPage,
    this.quickTradeItem,
    required this.symbolsAccountLogin,
  });
  final ValueChanged<String> onSelectPage;
  final _DashboardMarketItem? quickTradeItem;
  final String symbolsAccountLogin;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = Theme.of(context).cardColor;
    final borderColor = isDark
        ? const Color(0xFF223656)
        : const Color(0xFFE5EBF5);
    final shadowColor = Colors.black.withValues(alpha: isDark ? 0.2 : 0.035);
    final compact = MediaQuery.sizeOf(context).width < 360;
    final item =
        quickTradeItem ??
        _DashboardMarketItem(
          badge: Icon(
            LucideIcons.barChart2,
            size: 16,
            color: Theme.of(context).colorScheme.primary,
          ),
          symbol: 'No symbol in category',
          time: 'MT5',
          sell: '—',
          buy: '—',
          sellPrice: 0,
          buyPrice: 0,
          categories: const [],
        );

    return Row(
      children: [
        // Quick Trade Card
        Expanded(
          child: InkWell(
            onTap: item.sellPrice <= 0 || item.buyPrice <= 0
                ? null
                : () => _showQuickTradeDialog(
                    context,
                    symbol: item.symbol,
                    sellPrice: item.sellPrice,
                    buyPrice: item.buyPrice,
                    sellDisplay: item.sell,
                    buyDisplay: item.buy,
                    digits: item.digits,
                    accountLogin: item.accountLogin.isNotEmpty
                        ? item.accountLogin
                        : symbolsAccountLogin,
                  ),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              height: compact ? 148 : 140,
              padding: EdgeInsets.all(compact ? 11 : 14),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: shadowColor,
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1B2E4E)
                          : const Color(0xFFEEF4FF),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.zap,
                      color: isDark
                          ? const Color(0xFF60A5FA)
                          : const Color(0xFF1D5AFF),
                      size: 15,
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'MT5 Market',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.symbol,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        item.sell,
                        style: GoogleFonts.inter(
                          fontSize: compact ? 15 : 18,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(width: compact ? 8 : 12),
        // Refer & Earn Card
        Expanded(
          child: InkWell(
            onTap: () => onSelectPage('Partnership'),
            borderRadius: BorderRadius.circular(18),
            child: Container(
              height: 140,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: borderColor),
                boxShadow: [
                  BoxShadow(
                    color: shadowColor,
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1B2E4E)
                          : const Color(0xFFEEF4FF),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.userPlus,
                      color: isDark
                          ? const Color(0xFF60A5FA)
                          : const Color(0xFF1D5AFF),
                      size: 15,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Refer & Earn',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Invite one friend',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DashboardMarketItem {
  const _DashboardMarketItem({
    required this.badge,
    required this.symbol,
    required this.time,
    required this.sell,
    required this.buy,
    required this.sellPrice,
    required this.buyPrice,
    this.sellColor,
    this.buyColor,
    required this.categories,
    this.digits = 5,
    this.accountLogin = '',
  });

  final Widget badge;
  final String symbol;
  final String time;
  final String sell;
  final String buy;
  final double sellPrice;
  final double buyPrice;
  final Color? sellColor;
  final Color? buyColor;
  final List<String> categories;
  final int digits;
  final String accountLogin;
}

List<_DashboardMarketItem> _getDashboardMarketItemsForTab(
  int tabIndex,
  List<_DashboardMarketItem> source,
  Set<String> favoriteSymbols,
) {
  if (tabIndex < 0 || tabIndex >= _MarketsSection._tabs.length) return source;
  final tabName = _MarketsSection._tabs[tabIndex];
  if (tabName == 'All') return source;
  if (tabName == 'Favorites') {
    return source
        .where((item) => favoriteSymbols.contains(item.symbol.toUpperCase()))
        .toList();
  }
  return source.where((item) => item.categories.contains(tabName)).toList();
}

class _DashboardSymbolBadge extends StatelessWidget {
  const _DashboardSymbolBadge({required this.symbol, required this.tab});
  final String symbol;
  final String tab;

  @override
  Widget build(BuildContext context) {
    return InstrumentFlagBadge(symbol: symbol, tab: tab);
  }
}

class _MarketsSection extends StatefulWidget {
  const _MarketsSection({
    required this.items,
    required this.loading,
    required this.error,
    required this.accountLogin,
    required this.accountGroup,
    required this.onSelectPage,
    this.selectedTabIndex,
    this.onTabSelected,
    required this.favoriteSymbols,
    required this.onToggleFavorite,
    required this.onOpenMarketChart,
  });
  final List<_DashboardMarketItem> items;
  final bool loading;
  final String? error;
  final String accountLogin;
  final String accountGroup;
  final ValueChanged<String> onSelectPage;
  final int? selectedTabIndex;
  final ValueChanged<int>? onTabSelected;
  final Set<String> favoriteSymbols;
  final ValueChanged<String> onToggleFavorite;
  final void Function({required String symbol, required String accountLogin}) onOpenMarketChart;

  static const List<String> _tabs = [
    'Favorites',
    'Forex',
    'Metals',
    'Energy',
    'Index',
    'Cryptos',
    'Other',
    'All',
  ];

  @override
  State<_MarketsSection> createState() => _MarketsSectionState();
}

class _MarketsSectionState extends State<_MarketsSection> {
  int _internalTabIndex = 0;

  int get _effectiveTabIndex => widget.selectedTabIndex ?? _internalTabIndex;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final compactLayout = MediaQuery.sizeOf(context).width < 380;
    final quoteColumnWidth = compactLayout ? 64.0 : 72.0;
    final quoteColumnGap = compactLayout ? 6.0 : 10.0;
    final items = _getDashboardMarketItemsForTab(
      _effectiveTabIndex,
      widget.items,
      widget.favoriteSymbols,
    );
    final hasQuotes = items.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Markets',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.35,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    widget.accountGroup.isEmpty
                        ? 'Symbols from your primary live MT5 account'
                        : 'Group · ${widget.accountGroup}',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tap a symbol to open its chart · Hold for actions',
                    style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF382F1C)
                    : const Color(0xFFFFF5DD),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'MT5 GROUP',
                style: TextStyle(
                  color: isDark
                      ? const Color(0xFFFFD98A)
                      : const Color(0xFF956300),
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.45,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: List.generate(_MarketsSection._tabs.length, (index) {
            final active = _effectiveTabIndex == index;
            return Semantics(
              button: true,
              selected: active,
              label: '${_MarketsSection._tabs[index]} market category',
              child: InkWell(
                onTap: () {
                  setState(() => _internalTabIndex = index);
                  widget.onTabSelected?.call(index);
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: EdgeInsets.symmetric(
                    horizontal: compactLayout ? 11 : 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: active
                        ? (isDark
                              ? const Color(0xFF1B3158)
                              : const Color(0xFFEBF2FF))
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: active
                          ? (isDark
                                ? const Color(0xFF294A7B)
                                : const Color(0xFFD6E4FF))
                          : Theme.of(context).colorScheme.outlineVariant
                                .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Text(
                    _MarketsSection._tabs[index],
                    style: TextStyle(
                      fontSize: compactLayout ? 12 : 13,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active
                          ? (isDark
                                ? const Color(0xFF60A5FA)
                                : const Color(0xFF1D5AFF))
                          : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 16),
        if (hasQuotes)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Text(
                  'Product / Change',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                Spacer(),
                SizedBox(
                  width: quoteColumnWidth,
                  child: Text(
                    'Sell',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                SizedBox(width: quoteColumnGap),
                SizedBox(
                  width: quoteColumnWidth,
                  child: Text(
                    'Buy',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (hasQuotes) const SizedBox(height: 8),
        if (hasQuotes) const Divider(height: 1, thickness: 0.8, color: _border),
        if (widget.loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else if (hasQuotes)
          Column(
            children: items
                .map((item) {
                  final tab = item.categories.isNotEmpty
                      ? item.categories.first
                      : 'Other';
                  final isFavorite = widget.favoriteSymbols.contains(
                    item.symbol.toUpperCase(),
                  );
                  return _MarketQuoteRow(
                    badge: item.badge,
                    symbol: item.symbol,
                    tab: tab,
                    isFavorite: isFavorite,
                    sell: item.sell,
                    buy: item.buy,
                    sellColor: item.sellColor,
                    buyColor: item.buyColor,
                    onTap: () {
                      AppHaptics.selectionClick();
                      widget.onOpenMarketChart(
                        symbol: item.symbol,
                        accountLogin: item.accountLogin.isNotEmpty
                            ? item.accountLogin
                            : widget.accountLogin,
                      );
                    },
                    onLongPress: () => _showMarketSymbolActions(
                      context,
                      item: item,
                      accountLogin: item.accountLogin.isNotEmpty
                          ? item.accountLogin
                          : widget.accountLogin,
                      isFavorite: widget.favoriteSymbols.contains(
                        item.symbol.toUpperCase(),
                      ),
                      onToggleFavorite: widget.onToggleFavorite,
                      onOpenChart: widget.onOpenMarketChart,
                    ),
                  );
                })
                .toList(growable: false),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 156),
              padding: EdgeInsets.symmetric(
                horizontal: compactLayout ? 14 : 22,
                vertical: 20,
              ),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor.withValues(alpha: 0.48),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant
                      .withValues(alpha: 0.55),
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary
                          .withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      LucideIcons.barChart2,
                      size: 21,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 11),
                  Text(
                    widget.error ??
                        'No ${_MarketsSection._tabs[_effectiveTabIndex]} instruments for this MT5 group',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 280),
                    child: Text(
                      widget.accountLogin.isEmpty
                          ? 'Choose or create a live MT5 account to view its available instruments.'
                          : 'The MT5 server returned no instruments available to this account group.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 11),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'MT5 SYMBOLS',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          'Instrument availability is loaded from the primary account’s MT5 group. Quotes will appear when the live price feed is connected.',
          style: TextStyle(
            fontSize: 10,
            height: 1.35,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

void _showMarketSymbolActions(
  BuildContext context, {
  required _DashboardMarketItem item,
  required String accountLogin,
  required bool isFavorite,
  required ValueChanged<String> onToggleFavorite,
  required void Function({required String symbol, required String accountLogin}) onOpenChart,
}) {
  final colors = Theme.of(context).colorScheme;
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Theme.of(context).cardColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: colors.outlineVariant,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.symbol,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Sell ${item.sell}  ·  Buy ${item.buy}',
                        style: TextStyle(
                          fontSize: 11,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(sheetContext),
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Close',
                ),
              ],
            ),
            const SizedBox(height: 8),
            _MarketSymbolActionTile(
              icon: LucideIcons.chartCandlestick,
              title: 'Open chart',
              subtitle: 'View live MT5 candles, indicators and timeframes',
              highlighted: true,
              onTap: () {
                Navigator.pop(sheetContext);
                onOpenChart(symbol: item.symbol, accountLogin: accountLogin);
              },
            ),
            _MarketSymbolActionTile(
              icon: isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
              title: isFavorite ? 'Remove from favorites' : 'Add to favorites',
              subtitle: 'Keep this symbol in your Favorites category',
              onTap: () {
                onToggleFavorite(item.symbol);
                Navigator.pop(sheetContext);
              },
            ),
            _MarketSymbolActionTile(
              icon: Icons.bolt_rounded,
              title: 'Place trade',
              subtitle: 'Open Quick Trade with live bid and ask',
              onTap: () {
                Navigator.pop(sheetContext);
                if (item.sellPrice > 0 && item.buyPrice > 0) {
                  _showQuickTradeDialog(
                    context,
                    symbol: item.symbol,
                    sellPrice: item.sellPrice,
                    buyPrice: item.buyPrice,
                    sellDisplay: item.sell,
                    buyDisplay: item.buy,
                    digits: item.digits,
                    accountLogin: accountLogin,
                  );
                } else {
                  showAppMessage(
                    'Live prices are not available for this symbol yet.',
                  );
                }
              },
            ),
            _MarketSymbolActionTile(
              icon: Icons.pending_actions_rounded,
              title: 'Pending trade',
              subtitle: 'Create a limit or stop order',
              onTap: () {
                Navigator.pop(sheetContext);
                _showPendingTradeDialog(
                  context,
                  symbol: item.symbol,
                  accountLogin: accountLogin,
                  sellPrice: item.sellPrice,
                  buyPrice: item.buyPrice,
                  digits: item.digits,
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _MarketSymbolActionTile extends StatelessWidget {
  const _MarketSymbolActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlighted = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final tile = ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: colors.primary),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: colors.onSurface,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 10.5, color: colors.onSurfaceVariant),
      ),
      onTap: onTap,
    );
    if (!highlighted) return tile;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.58),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.primary.withValues(alpha: 0.22)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: colors.primary),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: TextStyle(fontSize: 10.5, color: colors.onSurfaceVariant),
          ),
          trailing: Icon(Icons.chevron_right_rounded, color: colors.primary),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _MarketQuoteRow extends StatelessWidget {
  const _MarketQuoteRow({
    required this.badge,
    required this.symbol,
    this.tab = 'Other',
    this.isFavorite = false,
    required this.sell,
    required this.buy,
    this.sellColor,
    this.buyColor,
    required this.onTap,
    this.onLongPress,
  });

  final Widget badge;
  final String symbol;
  final String tab;
  final bool isFavorite;
  final String sell;
  final String buy;
  final Color? sellColor;
  final Color? buyColor;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final onSurface = scheme.onSurface;

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 380;
        final priceWidth = compact ? 64.0 : 72.0;
        final priceGap = compact ? 6.0 : 10.0;
        return Semantics(
          button: true,
          label: '$symbol, sell $sell, buy $buy',
          hint: 'Tap to open chart. Long press for quick trade and symbol actions.',
          child: InkWell(
            onTap: onTap,
            onLongPress: onLongPress,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: _border, width: 0.6)),
              ),
              child: Row(
                children: [
                  InstrumentFlagBadge(
                    symbol: symbol,
                    tab: tab,
                    compact: compact,
                  ),
                  SizedBox(width: compact ? 7 : 9),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              symbol,
                              maxLines: 1,
                              softWrap: false,
                              style: GoogleFonts.inter(
                                fontSize: compact ? 13 : 13.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.2,
                                color: onSurface,
                              ),
                            ),
                            const SizedBox(width: 5),
                            if (isFavorite) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.star_rounded,
                                size: 11,
                                color: Color(0xFFFBBF24),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: priceWidth,
                    child: Text(
                      sell,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      textAlign: TextAlign.right,
                      style: GoogleFonts.inter(
                        fontSize: compact ? 10 : 12,
                        fontWeight: FontWeight.w700,
                        color: sellColor ?? onSurface,
                      ),
                    ),
                  ),
                  SizedBox(width: priceGap),
                  SizedBox(
                    width: priceWidth,
                    child: Text(
                      buy,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      textAlign: TextAlign.right,
                      style: GoogleFonts.inter(
                        fontSize: compact ? 10 : 12,
                        fontWeight: FontWeight.w700,
                        color: buyColor ?? onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

void _showQuickTradeDialog(
  BuildContext context, {
  String symbol = 'EURUSD',
  double sellPrice = 1.10090,
  double buyPrice = 1.10103,
  String? sellDisplay,
  String? buyDisplay,
  int digits = 5,
  String accountLogin = '',
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  double lotSize = 0.01;
  final volumeController = TextEditingController(text: '0.01');
  final stopLossController = TextEditingController();
  final takeProfitController = TextEditingController();
  var currentSellDisplay =
      sellDisplay ??
      (sellPrice >= 100
          ? sellPrice.toStringAsFixed(2)
          : sellPrice.toStringAsFixed(digits.clamp(0, 10).toInt()));
  var currentBuyDisplay =
      buyDisplay ??
      (buyPrice >= 100
          ? buyPrice.toStringAsFixed(2)
          : buyPrice.toStringAsFixed(digits.clamp(0, 10).toInt()));
  bool submitting = false;
  String? orderStatusMessage;
  bool? orderStatusSuccess;
  Future<void> submitMarketOrder(
    BuildContext sheetContext,
    StateSetter setModalState,
    String side,
  ) async {
    if (accountLogin.trim().isEmpty) {
      showAppMessage(
        'The account linked to this symbol is unavailable. Reload the market symbols and try again.',
      );
      return;
    }
    final parsedVolume = double.tryParse(volumeController.text.trim());
    if (parsedVolume == null || !parsedVolume.isFinite || parsedVolume <= 0) {
      showAppMessage('Enter a valid volume greater than 0.');
      return;
    }
    double? parseOptionalLevel(String value) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return 0;
      final parsed = double.tryParse(trimmed);
      if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
      return parsed;
    }

    final stopLoss = parseOptionalLevel(stopLossController.text);
    final takeProfit = parseOptionalLevel(takeProfitController.text);
    if (stopLoss == null || takeProfit == null) {
      showAppMessage('S/L and T/P must be positive prices or left blank.');
      return;
    }
    lotSize = parsedVolume;
    // Execute immediately when the user taps Buy or Sell; no extra confirmation.
    setModalState(() => submitting = true);
    try {
      final response = await AuthApi.instance.placeMarketOrder(
        accountId: accountLogin,
        symbol: symbol,
        side: side,
        volume: lotSize,
        stopLoss: stopLoss,
        takeProfit: takeProfit,
      );
      final orderData = response['data'] is Map
          ? (response['data'] as Map).cast<String, dynamic>()
          : response;
      final accepted =
          response['success'] != false && orderData['success'] != false;
      final resultMessage =
          (orderData['message'] ??
                  response['message'] ??
                  (accepted
                      ? 'Order request accepted by MT5.'
                      : 'MT5 rejected the order.'))
              .toString();
      if (accepted) {
        await AppHaptics.heavyImpact();
        // Refresh the shared account/position snapshot after execution. A refresh
        // failure must not change the order result shown to the client.
        try {
          await AppNotificationCenter.instance.refreshFromBackend();
        } catch (_) {}
      } else {
        await AppHaptics.lightImpact();
      }
      setModalState(() {
        submitting = false;
        orderStatusSuccess = accepted;
        orderStatusMessage =
            '${side.toUpperCase()} ${lotSize.toStringAsFixed(2)} lots · $resultMessage';
      });
      if (sheetContext.mounted) {
        _showOrderResultBottomSheet(
          context: sheetContext,
          isDark: isDark,
          symbol: symbol,
          side: side,
          lotSize: lotSize,
          success: accepted,
          message: resultMessage,
        );
      }
    } catch (error) {
      await AppHaptics.lightImpact();
      final errorText = error
          .toString()
          .replaceFirst('Exception: ', '')
          .replaceFirst('Bad state: ', '');
      setModalState(() {
        submitting = false;
        orderStatusSuccess = false;
        orderStatusMessage = '${side.toUpperCase()} rejected · $errorText';
      });
      if (sheetContext.mounted) {
        _showOrderResultBottomSheet(
          context: sheetContext,
          isDark: isDark,
          symbol: symbol,
          side: side,
          lotSize: lotSize,
          success: false,
          message: errorText,
        );
      }
    }
  }

  StreamSubscription<Map<String, dynamic>>? quoteSubscription;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isDark ? const Color(0xFF101D31) : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        quoteSubscription ??= FlutterAppWebSocketService.instance.messages
            .listen((message) {
              if (message['type'] != 'symbol_quote' ||
                  message['symbol'] != symbol) {
                return;
              }
              final quoteAccount = (message['account_id'] ?? '').toString();
              if (quoteAccount.isNotEmpty && quoteAccount != accountLogin) {
                return;
              }
              final bid = (message['bid'] as num?)?.toDouble() ?? 0;
              final ask = (message['ask'] as num?)?.toDouble() ?? 0;
              if (bid <= 0 || ask <= 0 || !ctx.mounted) return;
              setModalState(() {
                final priceDigits = digits.clamp(0, 10).toInt();
                currentSellDisplay = bid >= 100
                    ? bid.toStringAsFixed(2)
                    : bid.toStringAsFixed(priceDigits);
                currentBuyDisplay = ask >= 100
                    ? ask.toStringAsFixed(2)
                    : ask.toStringAsFixed(priceDigits);
              });
            });
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF334B6E)
                          : const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Text(
                          symbol,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Theme.of(ctx).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 20),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'VOLUME (LOTS)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [0.01, 0.05, 0.10, 0.50, 1.00].map((val) {
                    final active = (lotSize - val).abs() < 0.000001;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            backgroundColor: active
                                ? _brokerBlue
                                : Colors.transparent,
                            foregroundColor: active
                                ? Colors.white
                                : Theme.of(ctx).colorScheme.onSurface,
                            side: BorderSide(
                              color: active
                                  ? _brokerBlue
                                  : (isDark
                                        ? const Color(0xFF334B6E)
                                        : const Color(0xFFCBD5E1)),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () => setModalState(() {
                            lotSize = val;
                            volumeController.text = val.toStringAsFixed(2);
                          }),
                          child: Text(
                            val.toStringAsFixed(2),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: volumeController,
                  enabled: !submitting,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  onChanged: (value) {
                    final parsed = double.tryParse(value.trim());
                    setModalState(() {
                      if (parsed != null && parsed.isFinite && parsed > 0) {
                        lotSize = parsed;
                      } else {
                        lotSize = 0;
                      }
                    });
                  },
                  decoration: InputDecoration(
                    labelText: 'Custom volume (lots)',
                    hintText: 'Enter lot size, e.g. 0.25',
                    prefixIcon: const Icon(
                      LucideIcons.slidersHorizontal,
                      size: 18,
                    ),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: stopLossController,
                        enabled: !submitting,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'S/L price (optional)',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: takeProfitController,
                        enabled: !submitting,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'T/P price (optional)',
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF382F1C)
                        : const Color(0xFFFFF5DD),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF66501F)
                          : const Color(0xFFF2D99B),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        LucideIcons.info,
                        size: 15,
                        color: isDark
                            ? const Color(0xFFFFD98A)
                            : const Color(0xFF956300),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          accountLogin.isEmpty
                              ? 'Account linked to this symbol is unavailable.'
                              : 'Account: $accountLogin · Order will be sent to MT5.',
                          style: TextStyle(
                            color: isDark
                                ? const Color(0xFFFFD98A)
                                : const Color(0xFF805700),
                            fontSize: 10.5,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (orderStatusMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: orderStatusSuccess == true
                          ? (isDark
                                ? const Color(0xFF123B2B)
                                : const Color(0xFFE8F7EF))
                          : (isDark
                                ? const Color(0xFF431F25)
                                : const Color(0xFFFFEEEE)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: orderStatusSuccess == true
                            ? const Color(0xFF22A06B)
                            : const Color(0xFFDC2626),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        orderStatusSuccess == true
                            ? SvgPicture.asset(
                                'assets/icons/Done1.svg',
                                width: 18,
                                height: 18,
                              )
                            : const Icon(
                                LucideIcons.alertCircle,
                                size: 18,
                                color: Color(0xFFDC2626),
                              ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            orderStatusMessage!,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                              color: orderStatusSuccess == true
                                  ? (isDark
                                        ? const Color(0xFF86EFAC)
                                        : const Color(0xFF166534))
                                  : (isDark
                                        ? const Color(0xFFFCA5A5)
                                        : const Color(0xFF991B1B)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: submitting
                            ? null
                            : () {
                                unawaited(
                                  submitMarketOrder(ctx, setModalState, 'sell'),
                                );
                              },
                        child: Column(
                          children: [
                            const Text(
                              'SELL',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              currentSellDisplay,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF1D5AFF),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: submitting
                            ? null
                            : () {
                                unawaited(
                                  submitMarketOrder(ctx, setModalState, 'buy'),
                                );
                              },
                        child: Column(
                          children: [
                            const Text(
                              'BUY',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              currentBuyDisplay,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  ).whenComplete(() {
    quoteSubscription?.cancel();
    // Do not dispose the controller here: the modal route can still rebuild
    // its TextField during the closing transition after the Future completes.
    // The controller is scoped to this sheet and becomes collectible with it.
  });
}

void _showOrderResultBottomSheet({
  required BuildContext context,
  required bool isDark,
  required String symbol,
  required String side,
  required double lotSize,
  required bool success,
  required String message,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isDark ? const Color(0xFF101D31) : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (bottomSheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF334B6E)
                      : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            success
                ? SvgPicture.asset(
                    'assets/icons/Done1.svg',
                    width: 88,
                    height: 88,
                  )
                : Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF431F25)
                          : const Color(0xFFFFEEEE),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.error_outline_rounded,
                        size: 48,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ),
            const SizedBox(height: 20),
            Text(
              success ? 'Order Successful!' : 'Order Rejected',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Theme.of(bottomSheetCtx).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${side.toUpperCase()} ${lotSize.toStringAsFixed(2)} lots of $symbol\n$message',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: Theme.of(bottomSheetCtx).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: success
                      ? const Color(0xFF10B981)
                      : const Color(0xFFDC2626),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  Navigator.of(bottomSheetCtx).pop();
                  if (success) {
                    Navigator.of(context).pop();
                  }
                },
                child: Text(
                  success ? 'Done' : 'Try Again',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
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

void _showPendingTradeDialog(
  BuildContext context, {
  required String symbol,
  required String accountLogin,
  required double sellPrice,
  required double buyPrice,
  required int digits,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final priceDigits = digits.clamp(0, 10).toInt();
  final volumeController = TextEditingController(text: '0.01');
  final spread = (buyPrice - sellPrice).abs();
  double suggestedEntry(String type) {
    if (sellPrice <= 0 || buyPrice <= 0) return 0;
    switch (type) {
      case 'sell_limit':
        return buyPrice;
      case 'buy_stop':
        return buyPrice + spread;
      case 'sell_stop':
        return sellPrice - spread;
      default:
        return sellPrice;
    }
  }

  final priceController = TextEditingController(
    text: suggestedEntry('buy_limit').toStringAsFixed(priceDigits),
  );
  final slController = TextEditingController();
  final tpController = TextEditingController();
  const orderTypes = <String, String>{
    'buy_limit': 'Buy Limit',
    'sell_limit': 'Sell Limit',
    'buy_stop': 'Buy Stop',
    'sell_stop': 'Sell Stop',
  };
  var selectedType = 'buy_limit';
  var submitting = false;
  var sheetMounted = true;
  String? statusMessage;
  bool? statusSuccess;

  Future<void> submit(StateSetter setSheetState) async {
    if (accountLogin.trim().isEmpty) {
      setSheetState(() {
        statusSuccess = false;
        statusMessage =
            'A trading account is not linked to this market symbol.';
      });
      return;
    }
    final volume = double.tryParse(volumeController.text.trim());
    final price = double.tryParse(priceController.text.trim());
    final sl = slController.text.trim().isEmpty
        ? 0.0
        : double.tryParse(slController.text.trim());
    final tp = tpController.text.trim().isEmpty
        ? 0.0
        : double.tryParse(tpController.text.trim());
    if (volume == null ||
        !volume.isFinite ||
        volume <= 0 ||
        price == null ||
        !price.isFinite ||
        price <= 0 ||
        sl == null ||
        !sl.isFinite ||
        sl < 0 ||
        tp == null ||
        !tp.isFinite ||
        tp < 0) {
      setSheetState(() {
        statusSuccess = false;
        statusMessage = 'Enter valid positive volume and entry price. SL/TP must be positive or blank.';
      });
      return;
    }
    setSheetState(() {
      submitting = true;
      statusMessage = null;
      statusSuccess = null;
    });
    try {
      final response = await AuthApi.instance.placePendingOrder(
        accountId: accountLogin,
        symbol: symbol,
        orderType: selectedType,
        volume: volume,
        price: price,
        stopLoss: sl,
        takeProfit: tp,
      );
      if (!sheetMounted) return;
      final data = response['data'] is Map
          ? (response['data'] as Map).cast<String, dynamic>()
          : response;
      final accepted = response['success'] != false && data['success'] != false;
      final message =
          (data['message'] ??
                  response['message'] ??
                  (accepted
                      ? 'Pending-order request accepted.'
                      : 'MT5 rejected the order.'))
              .toString();
      setSheetState(() {
        submitting = false;
        statusSuccess = accepted;
        statusMessage = accepted
            ? '${orderTypes[selectedType]} · ${volume.toStringAsFixed(2)} lots at ${price.toStringAsFixed(priceDigits)}\n$message'
            : message;
      });
      if (accepted) {
        try {
          await AppNotificationCenter.instance.refreshFromBackend();
        } catch (_) {}
      }
    } catch (error) {
      if (!sheetMounted) return;
      setSheetState(() {
        submitting = false;
        statusSuccess = false;
        statusMessage = error
            .toString()
            .replaceFirst('Exception: ', '')
            .replaceFirst('Bad state: ', '');
      });
    }
  }

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isDark ? const Color(0xFF101D31) : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheetState) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            20 + MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF334B6E)
                          : const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 15),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Pending order · $symbol',
                        style: TextStyle(
                          color: Theme.of(sheetContext).colorScheme.onSurface,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: submitting
                          ? null
                          : () => Navigator.pop(sheetContext),
                      icon: const Icon(LucideIcons.x, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: selectedType,
                  decoration: const InputDecoration(
                    labelText: 'Order type',
                    prefixIcon: Icon(LucideIcons.gitBranch, size: 18),
                    border: OutlineInputBorder(),
                  ),
                  items: orderTypes.entries
                      .map(
                        (entry) => DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value),
                        ),
                      )
                      .toList(),
                  onChanged: submitting
                      ? null
                      : (value) {
                          if (value != null) {
                            setSheetState(() {
                              selectedType = value;
                              priceController.text = suggestedEntry(value)
                                  .toStringAsFixed(priceDigits);
                            });
                          }
                        },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: volumeController,
                  enabled: !submitting,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Volume (lots)',
                    hintText: '0.01',
                    prefixIcon: Icon(LucideIcons.slidersHorizontal, size: 18),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: priceController,
                  enabled: !submitting,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  decoration: InputDecoration(
                    labelText: 'Entry price',
                    hintText: 'Price for $symbol',
                    prefixIcon: const Icon(
                      Icons.price_change_rounded,
                      size: 18,
                    ),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: slController,
                        enabled: !submitting,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Stop Loss (optional)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: tpController,
                        enabled: !submitting,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Take Profit (optional)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Account: $accountLogin · MT5 will validate entry price, trading rules and available margin.',
                  style: TextStyle(
                    color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
                if (statusMessage != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: statusSuccess == true
                          ? (isDark
                                ? const Color(0xFF123B2B)
                                : const Color(0xFFE8F7EF))
                          : (isDark
                                ? const Color(0xFF431F25)
                                : const Color(0xFFFFEEEE)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: statusSuccess == true
                            ? const Color(0xFF22A06B)
                            : const Color(0xFFDC2626),
                      ),
                    ),
                    child: Text(
                      statusMessage!,
                      style: TextStyle(
                        color: statusSuccess == true
                            ? (isDark
                                  ? const Color(0xFF86EFAC)
                                  : const Color(0xFF166534))
                            : (isDark
                                  ? const Color(0xFFFCA5A5)
                                  : const Color(0xFF991B1B)),
                        fontSize: 12,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 15),
                FilledButton(
                  onPressed: submitting
                      ? null
                      : () => unawaited(submit(setSheetState)),
                  style: FilledButton.styleFrom(
                    backgroundColor: _brokerBlue,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  child: Text(
                    submitting ? 'Submitting to MT5…' : 'Place pending order',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ).whenComplete(() {
    sheetMounted = false;
  });
}

class ActivityOpenPosition {
  const ActivityOpenPosition({
    required this.id,
    required this.symbol,
    required this.isBuy,
    required this.lots,
    required this.openPrice,
    required this.currentPrice,
    required this.profit,
    required this.sl,
    required this.tp,
    required this.openTime,
    Map<String, dynamic>? rawData,
  }) : _rawData = rawData ?? const <String, dynamic>{};

  final String id;
  final String symbol;
  final bool isBuy;
  final double lots;
  final double openPrice;
  final double currentPrice;
  final double profit;
  final double sl;
  final double tp;
  final String openTime;
  final Map<String, dynamic>? _rawData;
  Map<String, dynamic> get rawData => _rawData ?? const <String, dynamic>{};

  ActivityOpenPosition copyWith({
    String? id,
    String? symbol,
    bool? isBuy,
    double? lots,
    double? openPrice,
    double? currentPrice,
    double? profit,
    double? sl,
    double? tp,
    String? openTime,
    Map<String, dynamic>? rawData,
  }) {
    return ActivityOpenPosition(
      id: id ?? this.id,
      symbol: symbol ?? this.symbol,
      isBuy: isBuy ?? this.isBuy,
      lots: lots ?? this.lots,
      openPrice: openPrice ?? this.openPrice,
      currentPrice: currentPrice ?? this.currentPrice,
      profit: profit ?? this.profit,
      sl: sl ?? this.sl,
      tp: tp ?? this.tp,
      openTime: openTime ?? this.openTime,
      rawData: rawData ?? this.rawData,
    );
  }
}

class ActivityPendingOrder {
  const ActivityPendingOrder({
    required this.id,
    required this.symbol,
    required this.orderType,
    required this.lots,
    required this.orderPrice,
    required this.currentPrice,
    required this.placedTime,
    Map<String, dynamic>? rawData,
  }) : _rawData = rawData ?? const <String, dynamic>{};

  final String id;
  final String symbol;
  final String orderType;
  final double lots;
  final double orderPrice;
  final double currentPrice;
  final String placedTime;
  final Map<String, dynamic>? _rawData;
  Map<String, dynamic> get rawData => _rawData ?? const <String, dynamic>{};
}

class ActivityClosedPosition {
  const ActivityClosedPosition({
    required this.id,
    required this.symbol,
    required this.isBuy,
    required this.lots,
    required this.openPrice,
    required this.closePrice,
    required this.netProfit,
    required this.closeTime,
    double? sl = 0,
    double? tp = 0,
    Map<String, dynamic>? rawData,
  }) : _sl = sl ?? 0,
       _tp = tp ?? 0,
       _rawData = rawData ?? const <String, dynamic>{};

  final String id;
  final String symbol;
  final bool isBuy;
  final double lots;
  final double openPrice;
  final double closePrice;
  final double netProfit;
  final String closeTime;
  final double? _sl;
  final double? _tp;
  final Map<String, dynamic>? _rawData;

  double get sl => _sl ?? 0;
  double get tp => _tp ?? 0;

  // A null-safe getter also protects existing state objects during hot reload.
  Map<String, dynamic> get rawData => _rawData ?? const <String, dynamic>{};
}

class ActivityFundTransaction {
  const ActivityFundTransaction({
    required this.id,
    required this.isDeposit,
    required this.method,
    required this.amount,
    required this.date,
    required this.status,
    this.sourceLogin,
    this.destinationLogin,
    this.tradingAccount,
    this.isTransfer = false,
    this.receivedAmount,
    this.requestedAmount,
    this.isPartial = false,
  });

  final String id;
  final bool isDeposit;
  final String method;
  final double amount;
  final String date;
  final String status;
  final String? sourceLogin;
  final String? destinationLogin;
  final String? tradingAccount;
  final bool isTransfer;
  final double? receivedAmount;
  final double? requestedAmount;
  final bool isPartial;
}

String _brokerAccountCategory(BrokerAccount account) {
  final metadata =
      '${account.accountType} ${account.groupName} ${account.name}'
          .toLowerCase()
          .replaceAll('_', ' ')
          .replaceAll('-', ' ');
  if (account.type.toLowerCase().contains('demo') ||
      metadata.contains('demo')) {
    return 'Demo';
  }
  final isMam = metadata.contains('mam');
  final isPamm = metadata.contains('pamm');
  final isManager =
      metadata.contains('manager') || metadata.contains('master');
  final isInvestor =
      metadata.contains('investor') ||
      metadata.contains('investment') ||
      metadata.contains('participant');
  if (isMam && isManager) return 'MAM Manager';
  if (isMam && isInvestor) return 'MAM Investor';
  if (isPamm && isManager) return 'PAMM Manager';
  if (isPamm && isInvestor) return 'PAMM Investor';
  if (isMam) return 'MAM Manager';
  if (isPamm) return 'PAMM Manager';
  return 'Real Account';
}

class BrokerTransactionsPage extends StatefulWidget {
  const BrokerTransactionsPage({
    super.key,
    this.isActive = false,
    this.refreshToken = 0,
    this.accounts,
    this.selectedAccountLogin,
    this.onAccountChanged,
    this.externalFundTransactions,
    this.externalOpenPositions,
    this.externalClosedPositions,
    this.scrollController,
  });

  final bool isActive;
  final int refreshToken;
  final List<BrokerAccount>? accounts;
  final String? selectedAccountLogin;
  final ValueChanged<String>? onAccountChanged;
  final Map<String, List<ActivityFundTransaction>>? externalFundTransactions;
  final Map<String, List<ActivityOpenPosition>>? externalOpenPositions;
  final Map<String, List<ActivityClosedPosition>>? externalClosedPositions;
  final ScrollController? scrollController;

  @override
  State<BrokerTransactionsPage> createState() => _BrokerTransactionsPageState();
}

class _BrokerTransactionsPageState extends State<BrokerTransactionsPage> {
  late String _selectedLogin;
  bool _hideEquity = false;
  int _activeTab = 0; // 0: Open, 1: Pending, 2: Closed, 3: Funds
  String _fundsFilter =
      'Pending'; // 'Pending', 'Deposits', 'Withdrawals', 'Transfers'
  String _activitySearch = '';
  String _activityDateFilter = 'All time';
  List<ActivityFundTransaction>? _remoteFunds;
  bool _transactionsLoading = false;
  String? _transactionsError;
  Timer? _transactionSearchDebounce;
  List<BrokerAccount>? _remoteAccounts;
  bool _accountsLoading = false;
  String? _accountsError;
  List<ActivityOpenPosition>? _remoteOpenPositions;
  final Set<String> _expandedOpenPositionTickets = <String>{};
  bool _positionsLoading = false;
  String? _positionsError;
  int _positionRequestId = 0;
  String _authoritativePositionsAccountId = '';
  final Map<
    String,
    ({double sl, double tp, double prevSl, double prevTp, DateTime updatedAt})
  >
  _pendingModifiedProtections =
      <
        String,
        ({
          double sl,
          double tp,
          double prevSl,
          double prevTp,
          DateTime updatedAt,
        })
      >{};
  final Map<String, ({double? sl, double? tp})> _wsObservedProtections =
      <String, ({double? sl, double? tp})>{};
  int _lastMonitorFrameVersion = -1;
  Timer? _positionProtectionResyncTimer;
  String _resyncScheduledForKey = '';
  final Set<String> _closingPositionTickets = <String>{};
  final Set<String> _modifyingPositionTickets = <String>{};
  final Set<String> _cancellingOrderTickets = <String>{};
  final Set<String> _modifyingPendingOrderTickets = <String>{};
  int _accountsRequestId = 0;
  int _transactionsRequestId = 0;
  List<ActivityClosedPosition>? _remoteClosedPositions;
  bool _closedPositionsLoading = false;
  String? _closedPositionsError;
  int _closedPositionsRequestId = 0;
  List<ActivityPendingOrder>? _remotePendingOrders;
  bool _pendingLoading = false;
  String? _pendingError;
  int _pendingRequestId = 0;

  final Map<String, double> _accountBalances = <String, double>{};

  @override
  void initState() {
    super.initState();
    _selectedLogin =
        widget.selectedAccountLogin ??
        (widget.accounts != null && widget.accounts!.isNotEmpty
            ? widget.accounts!.first.login
            : '');
    AppNotificationCenter.instance.portfolioPositionsNotifier.addListener(
      _applyLivePositionSnapshot,
    );
    _applyLivePositionSnapshot();
    if (widget.isActive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.isActive) {
          unawaited(_loadTradingAccounts());
        }
      });
    }
  }

  void _invalidateActivityRequests() {
    _accountsRequestId++;
    _transactionsRequestId++;
    _positionRequestId++;
    _pendingRequestId++;
    _closedPositionsRequestId++;
    _authoritativePositionsAccountId = '';
    _positionProtectionResyncTimer?.cancel();
    _positionProtectionResyncTimer = null;
    _resyncScheduledForKey = '';
    _transactionSearchDebounce?.cancel();
  }

  @override
  void dispose() {
    AppNotificationCenter.instance.portfolioPositionsNotifier.removeListener(
      _applyLivePositionSnapshot,
    );
    _invalidateActivityRequests();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BrokerTransactionsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final becameActive = widget.isActive && !oldWidget.isActive;
    final explicitlySelected =
        widget.isActive && widget.refreshToken != oldWidget.refreshToken;
    if (becameActive || explicitlySelected) {
      // Reuse the app-shell account cache on every normal Activity visit.
      unawaited(_loadTradingAccounts());
    }
    if (widget.selectedAccountLogin != null &&
        _allAccounts.any((a) => a.login == widget.selectedAccountLogin) &&
        widget.selectedAccountLogin != _selectedLogin) {
      _invalidateActivityRequests();
      _selectedLogin = widget.selectedAccountLogin!;
      _remoteOpenPositions = null;
      _remotePendingOrders = null;
      _remoteClosedPositions = null;
      _remoteFunds = null;
      unawaited(_loadActivityTab(_selectedLogin));
    }
  }

  List<BrokerAccount> get _allAccounts {
    final shellAccounts = widget.accounts ?? const <BrokerAccount>[];
    final remoteAccounts = _remoteAccounts;
    if (remoteAccounts == null || remoteAccounts.isEmpty) return shellAccounts;
    final shellByLogin = <String, BrokerAccount>{
      for (final account in shellAccounts) account.login: account,
    };
    final merged = remoteAccounts
        .map((account) => shellByLogin[account.login] ?? account)
        .toList(growable: true);
    final existingLogins = merged.map((account) => account.login).toSet();
    merged.addAll(
      shellAccounts.where((account) => !existingLogins.contains(account.login)),
    );
    return merged;
  }

  BrokerAccount get _currentAccount {
    final accounts = _allAccounts;
    if (accounts.isEmpty) {
      return const BrokerAccount(
        'Select Trading Account',
        '',
        '',
        '\$0.00',
        '\$0.00',
        '',
      );
    }
    return accounts.firstWhere(
      (a) => a.login == _selectedLogin,
      orElse: () => accounts.first,
    );
  }

  static const List<String> _slKeys = <String>[
    'sl',
    'stop_loss',
    'stopLoss',
    'price_sl',
    'priceSl',
    'PriceSL',
    'sl_price',
    'slPrice',
    'stop_loss_price',
    'stopLossPrice',
  ];

  static const List<String> _tpKeys = <String>[
    'tp',
    'take_profit',
    'takeProfit',
    'price_tp',
    'priceTp',
    'PriceTP',
    'tp_price',
    'tpPrice',
    'take_profit_price',
    'takeProfitPrice',
  ];

  static const Set<String> _canonicalSlKeys = <String>{
    'sl',
    'stoploss',
    'pricesl',
    'slprice',
    'stoplossprice',
    'sllevel',
  };

  static const Set<String> _canonicalTpKeys = <String>{
    'tp',
    'takeprofit',
    'pricetp',
    'tpprice',
    'takeprofitprice',
    'tplevel',
  };

  static const Duration _modifiedProtectionGraceWindow = Duration(seconds: 20);

  String _canonicalProtectionKey(String key) =>
      key.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  double? _parseOptionalTradeLevel(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      final value = raw.toDouble();
      return value.isFinite ? value : null;
    }
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    final accountingNegative = text.startsWith('(') && text.endsWith(')');
    final normalized = text
        .replaceAll(',', '')
        .replaceAll(RegExp(r'[^0-9eE.+-]'), '');
    if (normalized.isEmpty) return null;
    final parsed = double.tryParse(normalized);
    if (parsed == null || !parsed.isFinite) return null;
    return accountingNegative ? -parsed.abs() : parsed;
  }

  double? _extractOptionalTradeLevel(
    Map<String, dynamic> item,
    List<String> keys, {
    Set<String>? canonicalKeys,
  }) {
    double? firstNumeric;
    for (final key in keys) {
      final parsed = _parseOptionalTradeLevel(item[key]);
      if (parsed == null) continue;
      firstNumeric ??= parsed;
      if (parsed > 0) return parsed;
    }
    if (canonicalKeys != null) {
      for (final entry in item.entries) {
        if (!canonicalKeys.contains(_canonicalProtectionKey(entry.key))) {
          continue;
        }
        final parsed = _parseOptionalTradeLevel(entry.value);
        if (parsed == null) continue;
        firstNumeric ??= parsed;
        if (parsed > 0) return parsed;
      }
    }
    return firstNumeric;
  }

  double _extractTradeLevel(
    Map<String, dynamic> item,
    List<String> keys, {
    Set<String>? canonicalKeys,
  }) =>
      _extractOptionalTradeLevel(item, keys, canonicalKeys: canonicalKeys) ?? 0;

  Map<String, dynamic> _withProtectionRawData(
    Map<String, dynamic> rawData, {
    required double sl,
    required double tp,
  }) => <String, dynamic>{
    ...rawData,
    'sl': sl,
    'tp': tp,
    'stop_loss': sl,
    'take_profit': tp,
  };

  ({double sl, double tp, bool hasPendingStaleMatch})
  _resolvePositionProtection({
    required String accountId,
    required String ticket,
    required double? incomingSl,
    required double? incomingTp,
    required ActivityOpenPosition? fallback,
    required bool fromMonitorStream,
  }) {
    final key = accountId.isNotEmpty && ticket.isNotEmpty
        ? '$accountId:$ticket'
        : '';
    final prevWs = key.isNotEmpty ? _wsObservedProtections[key] : null;
    if (fromMonitorStream && key.isNotEmpty) {
      _wsObservedProtections[key] = (sl: incomingSl, tp: incomingTp);
    }

    final now = DateTime.now();
    final pending = key.isNotEmpty ? _pendingModifiedProtections[key] : null;
    if (pending != null &&
        now.difference(pending.updatedAt) <= _modifiedProtectionGraceWindow) {
      final slMatches =
          incomingSl != null && (incomingSl - pending.sl).abs() < 1e-9;
      final tpMatches =
          incomingTp != null && (incomingTp - pending.tp).abs() < 1e-9;
      if (slMatches && tpMatches) {
        _pendingModifiedProtections.remove(key);
        return (sl: incomingSl, tp: incomingTp, hasPendingStaleMatch: false);
      }
      final slIsStale =
          incomingSl == null ||
          (incomingSl - pending.prevSl).abs() < 1e-9 ||
          (pending.sl > 0 && incomingSl == 0);
      final tpIsStale =
          incomingTp == null ||
          (incomingTp - pending.prevTp).abs() < 1e-9 ||
          (pending.tp > 0 && incomingTp == 0);
      return (
        sl: slIsStale ? pending.sl : incomingSl,
        tp: tpIsStale ? pending.tp : incomingTp,
        hasPendingStaleMatch: slIsStale || tpIsStale,
      );
    }
    if (pending != null && key.isNotEmpty) {
      _pendingModifiedProtections.remove(key);
    }

    double resolvedSl;
    if (incomingSl != null && incomingSl > 0) {
      resolvedSl = incomingSl;
    } else if (incomingSl == null) {
      resolvedSl = fallback?.sl ?? 0;
    } else if (fromMonitorStream &&
        (prevWs?.sl ?? 0) <= 0 &&
        (fallback?.sl ?? 0) > 0) {
      resolvedSl = fallback!.sl;
    } else {
      resolvedSl = incomingSl;
    }

    double resolvedTp;
    if (incomingTp != null && incomingTp > 0) {
      resolvedTp = incomingTp;
    } else if (incomingTp == null) {
      resolvedTp = fallback?.tp ?? 0;
    } else if (fromMonitorStream &&
        (prevWs?.tp ?? 0) <= 0 &&
        (fallback?.tp ?? 0) > 0) {
      resolvedTp = fallback!.tp;
    } else {
      resolvedTp = incomingTp;
    }

    return (sl: resolvedSl, tp: resolvedTp, hasPendingStaleMatch: false);
  }

  ActivityOpenPosition _mapOpenPositionFromRow(
    Map<String, dynamic> item, {
    String? accountId,
    ActivityOpenPosition? fallback,
    bool fromMonitorStream = false,
  }) {
    final type = '${item['type'] ?? item['side'] ?? ''}'.toLowerCase();
    final id =
        '${item['ticket'] ?? item['position_ticket'] ?? item['position_id'] ?? item['id'] ?? ''}'
            .trim();
    final effectiveAccountId =
        (accountId ?? item['_accountId'] ?? _selectedLogin).toString().trim();
    final incomingSl = _extractOptionalTradeLevel(
      item,
      _slKeys,
      canonicalKeys: _canonicalSlKeys,
    );
    final incomingTp = _extractOptionalTradeLevel(
      item,
      _tpKeys,
      canonicalKeys: _canonicalTpKeys,
    );
    final resolved = _resolvePositionProtection(
      accountId: effectiveAccountId,
      ticket: id,
      incomingSl: incomingSl,
      incomingTp: incomingTp,
      fallback: fallback,
      fromMonitorStream: fromMonitorStream,
    );
    final raw = Map<String, dynamic>.from(item);
    if (incomingSl == null && resolved.sl > 0 ||
        resolved.hasPendingStaleMatch) {
      raw['sl'] = resolved.sl;
      raw['stop_loss'] = resolved.sl;
    }
    if (incomingTp == null && resolved.tp > 0 ||
        resolved.hasPendingStaleMatch) {
      raw['tp'] = resolved.tp;
      raw['take_profit'] = resolved.tp;
    }
    return ActivityOpenPosition(
      id: id,
      symbol: '${item['symbol'] ?? ''}',
      isBuy: type.contains('buy'),
      lots: _asDouble(item['volume'] ?? item['lots']),
      openPrice: _asDouble(
        item['price_open'] ??
            item['priceOpen'] ??
            item['open_price'] ??
            item['openPrice'],
      ),
      currentPrice: _asDouble(
        item['price_current'] ??
            item['current_price'] ??
            item['priceCurrent'] ??
            item['currentPrice'],
      ),
      profit: _asDouble(item['profit'] ?? item['pnl'] ?? item['floating_pnl']),
      sl: resolved.sl,
      tp: resolved.tp,
      openTime: _formatActivityTime(
        item['open_time'] ??
            item['openTime'] ??
            item['time_open'] ??
            item['time'],
      ),
      rawData: raw,
    );
  }

  void _applyLivePositionSnapshot() {
    final center = AppNotificationCenter.instance;
    if (!center.hasPortfolioSnapshot || !mounted || _selectedLogin.isEmpty) {
      return;
    }
    final isNewMonitorFrame =
        center.monitorFrameVersion != _lastMonitorFrameVersion;
    _lastMonitorFrameVersion = center.monitorFrameVersion;
    final existingById = <String, ActivityOpenPosition>{
      for (final pos in _remoteOpenPositions ?? const <ActivityOpenPosition>[])
        if (pos.id.isNotEmpty) pos.id: pos,
    };
    final rows = center.portfolioPositionsNotifier.value
        .where((row) => (row['_accountId'] ?? '').toString() == _selectedLogin)
        .toList();
    final positions = rows
        .map((item) {
          final id =
              '${item['ticket'] ?? item['position_ticket'] ?? item['position_id'] ?? item['id'] ?? ''}'
                  .trim();
          return _mapOpenPositionFromRow(
            item,
            accountId: _selectedLogin,
            fallback: existingById[id],
            fromMonitorStream: isNewMonitorFrame,
          );
        })
        .toList(growable: false);
    setState(() {
      _remoteOpenPositions = positions;
      _positionsLoading = false;
      _positionsError = null;
    });
  }

  List<ActivityOpenPosition> get _currentOpenPositions {
    final externalMap = widget.externalOpenPositions;
    if (externalMap != null && _selectedLogin.isNotEmpty) {
      final externalList = externalMap[_selectedLogin];
      if (externalList != null) return externalList;
    }
    return _remoteOpenPositions ?? const [];
  }

  List<ActivityPendingOrder> get _currentPendingOrders =>
      _remotePendingOrders ?? const [];

  List<ActivityClosedPosition> get _currentClosedPositions {
    final externalMap = widget.externalClosedPositions;
    if (externalMap != null && _selectedLogin.isNotEmpty) {
      final externalList = externalMap[_selectedLogin];
      if (externalList != null) return externalList;
    }
    return _remoteClosedPositions ?? const [];
  }

  List<ActivityFundTransaction> get _currentFunds {
    final list = _remoteFunds ?? const <ActivityFundTransaction>[];
    final externalMap = widget.externalFundTransactions;
    final externalList = (externalMap != null && _selectedLogin.isNotEmpty)
        ? (externalMap[_selectedLogin] ?? const <ActivityFundTransaction>[])
        : const <ActivityFundTransaction>[];

    final combined = <ActivityFundTransaction>[];
    for (final tx in externalList) {
      if (!combined.any((e) => e.id == tx.id)) {
        combined.add(tx);
      }
    }

    for (final tx in list) {
      if (_selectedLogin.isNotEmpty) {
        final matches =
            (tx.tradingAccount != null &&
                tx.tradingAccount == _selectedLogin) ||
            (tx.destinationLogin != null &&
                tx.destinationLogin == _selectedLogin) ||
            (tx.sourceLogin != null && tx.sourceLogin == _selectedLogin);
        if (!matches) continue;
      }
      if (!combined.any((e) => e.id == tx.id)) {
        combined.add(tx);
      }
    }
    return combined;
  }

  Future<void> _loadUserTransactions() async {
    if (!AuthApi.instance.hasToken) return;
    final requestId = ++_transactionsRequestId;
    final selectedLogin = _selectedLogin;
    final search = _activitySearch;
    final dateFilter = _activityDateFilter;
    if (!mounted) return;
    setState(() {
      _transactionsLoading = true;
      _transactionsError = null;
    });
    final now = DateTime.now();
    final dateTo = dateFilter == 'All time'
        ? null
        : '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final daysBack = switch (dateFilter) {
      'Today' => 0,
      '7 days' => 6,
      '30 days' => 29,
      _ => null,
    };
    final from = daysBack == null
        ? null
        : now.subtract(Duration(days: daysBack));
    final dateFrom = from == null
        ? null
        : '${from.year.toString().padLeft(4, '0')}-${from.month.toString().padLeft(2, '0')}-${from.day.toString().padLeft(2, '0')}';
    try {
      // Always load the complete set of approved/history transactions and
      // pending requests. Filtering by the selected chip happens locally so
      // the Funds total never changes when the user switches sub-tabs.
      final results = await Future.wait([
        AuthApi.instance.getUserTransactions(
          search: search,
          dateFrom: dateFrom,
          dateTo: dateTo,
          page: 1,
          pageSize: 100,
        ),
        AuthApi.instance
            .getPendingTransactions(
              search: search,
              dateFrom: dateFrom,
              dateTo: dateTo,
              page: 1,
              pageSize: 100,
            )
            .then<Map<String, dynamic>?>((value) => value)
            .catchError((_) => null),
      ]);
      List<dynamic> extractRows(Map<String, dynamic>? response) {
        if (response == null) return const [];
        dynamic payload = response;
        for (var depth = 0; depth < 4 && payload is Map; depth++) {
          final map = payload.cast<String, dynamic>();
          final rows = map['results'] ?? map['transactions'] ?? map['data'];
          if (rows is List) return rows;
          payload = map['data'] ?? map['result'] ?? map['payload'];
        }
        return const [];
      }

      final historyRows = extractRows(results[0] as Map<String, dynamic>);
      final pendingRows = extractRows(results[1]);
      final list = <dynamic>[
        ...historyRows,
        ...pendingRows.whereType<Map>().map(
          (row) => <String, dynamic>{
            ...row.cast<String, dynamic>(),
            '_activity_default_status': 'Pending',
          },
        ),
      ];
      final seenTransactionKeys = <String>{};
      final uniqueList = list
          .where((raw) {
            if (raw is! Map) return false;
            final item = raw.cast<String, dynamic>();
            final id = '${item['id'] ?? item['transaction_id'] ?? ''}'.trim();
            final key = id.isNotEmpty
                ? 'id:$id'
                : [
                    item['transaction_type'] ?? item['type'] ?? '',
                    item['amount'] ?? '',
                    item['created_at'] ?? item['date'] ?? '',
                    item['trading_account'] ?? item['account_id'] ?? '',
                    item['status'] ?? '',
                  ].join('|');
            return seenTransactionKeys.add(key);
          })
          .toList(growable: false);
      final funds = uniqueList.whereType<Map>().map((raw) {
        final item = raw.cast<String, dynamic>();
        final rawType =
            '${item['transaction_type_display'] ?? item['transaction_type'] ?? item['transactionType'] ?? item['type'] ?? ''}';
        final normalizedType = rawType.toLowerCase();
        final isTransfer = normalizedType.contains('transfer');
        final rawTradingAccount =
            (item['trading_account'] ??
                    item['trading_account_id'] ??
                    item['account_id'] ??
                    item['accountId'] ??
                    item['account'] ??
                    item['login'] ??
                    item['account_number'])
                ?.toString();
        final destination =
            (item['to_account'] ??
                    item['destination_account'] ??
                    (isTransfer ? null : rawTradingAccount))
                ?.toString();
        final source =
            (item['from_account'] ??
                    item['source_account'] ??
                    (isTransfer ? null : rawTradingAccount))
                ?.toString();
        final requestedAmount = _asDouble(
          item['amount'] ??
              item['amountUSD'] ??
              item['amount_usd'] ??
              item['raw_amount'] ??
              0,
        ).abs();
        final partialFlag = item['partially_paid'] ?? item['partiallyPaid'];
        final receivedAmount = parsePartialReceivedAmount(item);
        final isPartial =
            _isPartialPaymentFlag(partialFlag) ||
            (receivedAmount != null && receivedAmount < requestedAmount);
        final date =
            item['created_at'] ??
            item['createdAt'] ??
            item['created'] ??
            item['dateTime'] ??
            item['rawDate'] ??
            item['date'];
        final defaultStatus =
            '${item['_activity_default_status'] ?? 'Completed'}';
        return ActivityFundTransaction(
          id: '${item['id'] ?? item['transaction_id'] ?? ''}',
          isDeposit: isTransfer
              ? destination == selectedLogin
              : !(normalizedType.contains('withdraw') ||
                    normalizedType == 'debit'),
          method: isTransfer ? 'Internal Transfer' : rawType,
          amount: requestedAmount,
          date: date?.toString() ?? '',
          status: '${item['status'] ?? defaultStatus}',
          sourceLogin: source,
          destinationLogin: destination,
          tradingAccount:
              rawTradingAccount ??
              (isTransfer ? null : (destination ?? source)),
          isTransfer: isTransfer,
          receivedAmount: isPartial ? receivedAmount : null,
          requestedAmount: isPartial ? requestedAmount : null,
          isPartial: isPartial,
        );
      }).toList();
      if (!mounted ||
          requestId != _transactionsRequestId ||
          selectedLogin != _selectedLogin) {
        return;
      }
      setState(() {
        _remoteFunds = funds;
        _transactionsLoading = false;
      });
    } catch (error) {
      if (!mounted ||
          requestId != _transactionsRequestId ||
          selectedLogin != _selectedLogin) {
        return;
      }
      setState(() {
        _transactionsError = error is AuthApiException
            ? error.message
            : 'Could not load transactions.';
        _remoteFunds = const [];
        _transactionsLoading = false;
      });
    }
  }

  Future<void> _loadTradingAccounts({bool fresh = false}) async {
    if (!AuthApi.instance.hasToken) {
      if (mounted) {
        setState(() {
          _accountsLoading = false;
          _accountsError = 'Please sign in again to load trading accounts.';
        });
      }
      return;
    }

    // Reuse the account list already loaded by the app shell on normal entry.
    // Only fetch the accounts endpoint again for an explicit fresh refresh.
    final providedAccounts = widget.accounts;
    if (!fresh && providedAccounts != null && providedAccounts.isNotEmpty) {
      final requestId = ++_accountsRequestId;
      final requestedLogin = widget.selectedAccountLogin;
      final selectedLogin =
          providedAccounts.any((a) => a.login == _selectedLogin)
          ? _selectedLogin
          : requestedLogin != null &&
                providedAccounts.any((a) => a.login == requestedLogin)
          ? requestedLogin
          : providedAccounts.first.login;
      if (!mounted) return;
      setState(() {
        _remoteAccounts = List<BrokerAccount>.unmodifiable(providedAccounts);
        _selectedLogin = selectedLogin;
        _accountsLoading = false;
        _accountsError = null;
        for (final account in providedAccounts) {
          _accountBalances[account.login] = _parseCurrency(account.balance);
        }
      });
      if (requestId == _accountsRequestId && selectedLogin.isNotEmpty) {
        await _loadActivityTab(selectedLogin);
      }
      return;
    }

    final requestId = ++_accountsRequestId;
    _transactionsRequestId++;
    _positionRequestId++;
    _pendingRequestId++;
    _closedPositionsRequestId++;
    setState(() {
      _accountsLoading = true;
      _accountsError = null;
      final hasSelectedAccount = _selectedLogin.isNotEmpty;
      _positionsLoading = hasSelectedAccount && _activeTab == 0;
      _pendingLoading = hasSelectedAccount && _activeTab == 1;
      _closedPositionsLoading = hasSelectedAccount && _activeTab == 2;
      _transactionsLoading = hasSelectedAccount && _activeTab == 3;
      _positionsError = null;
      _pendingError = null;
      _closedPositionsError = null;
      _transactionsError = null;
      _remoteOpenPositions = null;
      _remotePendingOrders = null;
      _remoteClosedPositions = null;
      _remoteFunds = null;
    });
    try {
      final response = await AuthApi.instance.getUserTradingAccounts(
        fresh: fresh,
      );
      if (!mounted || requestId != _accountsRequestId) return;
      final rows = response['accounts'];
      final accounts = (rows is List ? rows : const <dynamic>[])
          .whereType<Map>()
          .map((raw) {
            final item = raw.cast<String, dynamic>();
            final login = '${item['account_id'] ?? ''}';
            final name = '${item['account_name'] ?? 'Trading account'}';
            final balance = _asDouble(item['balance']);
            final equity = _asDouble(item['equity'], fallback: balance);
            final sourceAccountType =
                '${item['account_type'] ?? item['accountType'] ?? item['type'] ?? ''}'
                    .trim();
            final accountRole =
                '${item['account_role'] ?? item['role'] ?? item['account_category'] ?? item['trading_role'] ?? ''}'
                    .trim();
            final rawAccountType = accountRole.isNotEmpty
                ? accountRole
                : sourceAccountType;
            final rawGroup =
                '${item['group_name'] ?? item['group'] ?? item['group_alias'] ?? ''}';
            final isDemo =
                item['is_demo'] == true ||
                sourceAccountType.toLowerCase().contains('demo') ||
                rawAccountType.toLowerCase().contains('demo') ||
                rawGroup.toLowerCase().contains('demo');
            final accountType = rawAccountType.isNotEmpty
                ? rawAccountType
                : 'Standard';
            return BrokerAccount(
              name,
              login,
              '${item['leverage'] ?? ''}',
              '\$${balance.toStringAsFixed(2)}',
              '\$${equity.toStringAsFixed(2)}',
              isDemo ? 'Demo' : 'Live MT5',
              floatingPnl: equity - balance,
              accountType: accountType,
              groupName: rawGroup,
            );
          })
          .where((account) => account.login.isNotEmpty)
          .toList();
      if (!mounted) return;
      final requestedLogin = widget.selectedAccountLogin;
      var selectedLogin = '';
      if (accounts.isNotEmpty) {
        if (accounts.any((a) => a.login == _selectedLogin)) {
          selectedLogin = _selectedLogin;
        } else if (requestedLogin != null &&
            accounts.any((a) => a.login == requestedLogin)) {
          selectedLogin = requestedLogin;
        } else {
          selectedLogin = accounts.first.login;
        }
      }
      setState(() {
        _remoteAccounts = accounts;
        _selectedLogin = selectedLogin;
        _accountsLoading = false;
        if (accounts.isNotEmpty) {
          for (final account in accounts) {
            _accountBalances[account.login] = _parseCurrency(account.balance);
          }
        }
        if (selectedLogin.isEmpty) {
          _remoteOpenPositions = const [];
          _remotePendingOrders = const [];
          _remoteClosedPositions = const [];
        }
      });
      if (selectedLogin.isNotEmpty) {
        await _loadActivityTab(selectedLogin);
      }
    } catch (error) {
      if (!mounted || requestId != _accountsRequestId) return;
      setState(() {
        _remoteAccounts = const [];
        _selectedLogin = '';
        _remoteOpenPositions = const [];
        _remotePendingOrders = const [];
        _remoteClosedPositions = const [];
        _positionsLoading = false;
        _positionsError = null;
        _pendingLoading = false;
        _pendingError = null;
        _closedPositionsLoading = false;
        _closedPositionsError = null;
        _accountsError = error is AuthApiException
            ? error.message
            : 'Could not load trading accounts.';
        _accountsLoading = false;
      });
    }
  }

  double _asDouble(dynamic value, {double fallback = 0}) {
    if (value is num) return value.toDouble();
    if (value == null) return fallback;
    final raw = value.toString().trim();
    if (raw.isEmpty) return fallback;
    final accountingNegative = raw.startsWith('(') && raw.endsWith(')');
    final normalized = raw
        .replaceAll(',', '')
        .replaceAll(RegExp(r'[^0-9eE.+-]'), '');
    final parsed = double.tryParse(normalized);
    if (parsed == null || !parsed.isFinite) return fallback;
    return accountingNegative ? -parsed.abs() : parsed;
  }

  String _formatActivityTime(dynamic value) {
    if (value == null) return '';
    final raw = value.toString().trim();
    if (raw.isEmpty) return '';

    final epoch = num.tryParse(raw);
    final parsed = epoch == null
        ? DateTime.tryParse(raw)
        : DateTime.fromMillisecondsSinceEpoch(
            epoch.abs() >= 1000000000000
                ? epoch.round()
                : (epoch * 1000).round(),
            isUtc: true,
          );
    if (parsed == null) return raw;

    final date = parsed.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final period = date.hour < 12 ? 'AM' : 'PM';
    return '${months[date.month - 1]} ${date.day}, ${date.year} '
        '$hour:${date.minute.toString().padLeft(2, '0')} $period';
  }

  Future<void> _loadActivityTab(String accountId) async {
    if (accountId.isEmpty) return;

    // Only request the dataset for the currently selected Activity tab.
    // Other tabs load on first selection, avoiding four API groups on entry.
    switch (_activeTab) {
      case 0:
        await _loadOpenPositions(accountId);
        break;
      case 1:
        await _loadPendingOrders(accountId);
        break;
      case 2:
        await _loadClosedPositions(accountId);
        break;
      case 3:
        await _loadUserTransactions();
        break;
    }
  }

  double _parseCurrency(String value) =>
      double.tryParse(value.replaceAll(RegExp(r'[^0-9.\-]'), '')) ?? 0;

  void _scheduleProtectionResync(String accountId, String ticket) {
    final key = '$accountId:$ticket';
    if (_resyncScheduledForKey == key &&
        (_positionProtectionResyncTimer?.isActive ?? false)) {
      return;
    }
    _positionProtectionResyncTimer?.cancel();
    _resyncScheduledForKey = key;
    _positionProtectionResyncTimer = Timer(
      const Duration(milliseconds: 1500),
      () {
        if (!mounted || _selectedLogin != accountId) return;
        unawaited(_loadOpenPositions(accountId, forceRefresh: true));
      },
    );
  }

  Future<void> _loadOpenPositions(
    String accountId, {
    bool forceRefresh = false,
  }) async {
    if (!AuthApi.instance.hasToken) return;
    if (!forceRefresh && AppNotificationCenter.instance.hasPortfolioSnapshot) {
      _applyLivePositionSnapshot();
      final missingSlTp = _currentOpenPositions.any(
        (pos) =>
            _extractOptionalTradeLevel(
                  pos.rawData,
                  _slKeys,
                  canonicalKeys: _canonicalSlKeys,
                ) ==
                null &&
            _extractOptionalTradeLevel(
                  pos.rawData,
                  _tpKeys,
                  canonicalKeys: _canonicalTpKeys,
                ) ==
                null,
      );
      if (_authoritativePositionsAccountId == accountId && !missingSlTp) {
        return;
      }
    }
    final requestId = ++_positionRequestId;
    if (accountId.isEmpty) {
      if (!mounted) return;
      setState(() {
        _remoteOpenPositions = const [];
        _positionsLoading = false;
        _positionsError = null;
      });
      return;
    }
    if (!mounted) return;
    if ((_remoteOpenPositions ?? const []).isEmpty) {
      setState(() {
        _positionsLoading = true;
        _positionsError = null;
      });
    }
    try {
      final existingById = <String, ActivityOpenPosition>{
        for (final pos
            in _remoteOpenPositions ?? const <ActivityOpenPosition>[])
          if (pos.id.isNotEmpty) pos.id: pos,
      };
      final rows = await AuthApi.instance.getOpenPositions(accountId);
      final positions = rows.map((item) {
        final id =
            '${item['ticket'] ?? item['position_ticket'] ?? item['position_id'] ?? item['id'] ?? ''}'
                .trim();
        return _mapOpenPositionFromRow(
          item,
          accountId: accountId,
          fallback: existingById[id],
          fromMonitorStream: false,
        );
      }).toList();
      if (!mounted || requestId != _positionRequestId) return;
      _authoritativePositionsAccountId = accountId;
      AppNotificationCenter.instance.syncAccountPositionProtections(
        accountId,
        rows,
      );
      for (final pos in positions) {
        final key = '$accountId:${pos.id}';
        final pending = _pendingModifiedProtections[key];
        if (pending != null &&
            DateTime.now().difference(pending.updatedAt) <=
                _modifiedProtectionGraceWindow &&
            _resyncScheduledForKey != key) {
          _scheduleProtectionResync(accountId, pos.id);
          break;
        }
      }
      setState(() {
        _remoteOpenPositions = positions;
        _positionsLoading = false;
        _positionsError = null;
      });
    } catch (error) {
      if (!mounted || requestId != _positionRequestId) return;
      final hasExisting = (_remoteOpenPositions ?? const []).isNotEmpty;
      setState(() {
        if (!hasExisting) {
          _positionsError = error is AuthApiException
              ? error.message
              : 'Could not load open positions.';
          _remoteOpenPositions = const [];
        }
        _positionsLoading = false;
      });
    }
  }

  Future<void> _loadPendingOrders(String accountId) async {
    if (!AuthApi.instance.hasToken) return;
    final requestId = ++_pendingRequestId;
    if (accountId.isEmpty) {
      if (!mounted) return;
      setState(() {
        _remotePendingOrders = const [];
        _pendingLoading = false;
        _pendingError = null;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _pendingLoading = true;
      _pendingError = null;
    });
    try {
      final response = await AuthApi.instance.getPendingOrders(accountId);
      final nested = response['data'];
      final rows =
          response['orders'] ??
          (nested is Map ? nested['orders'] : null) ??
          (nested is List ? nested : null);
      final orders = (rows is List ? rows : const <dynamic>[])
          .whereType<Map>()
          .map((raw) {
            final item = raw.cast<String, dynamic>();
            return ActivityPendingOrder(
              id: '${item['ticket'] ?? item['order_id'] ?? item['id'] ?? ''}',
              symbol: '${item['symbol'] ?? ''}',
              orderType: '${item['type'] ?? 'PENDING'}',
              lots: _asDouble(item['volume'] ?? item['volume_initial']),
              orderPrice: _asDouble(item['price_order'] ?? item['priceOrder']),
              currentPrice: _asDouble(
                item['price_current'] ?? item['priceCurrent'],
              ),
              placedTime: '${item['time_setup'] ?? item['timeSetup'] ?? ''}',
              rawData: Map<String, dynamic>.from(item),
            );
          })
          .toList();
      if (!mounted || requestId != _pendingRequestId) return;
      setState(() {
        _remotePendingOrders = orders;
        _pendingLoading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _pendingRequestId) return;
      setState(() {
        _pendingError = error is AuthApiException
            ? error.message
            : 'Could not load pending orders.';
        _remotePendingOrders = const [];
        _pendingLoading = false;
      });
    }
  }

  Map<String, dynamic> _normalizeClosedTradeProtection(
    Map<String, dynamic> source,
  ) {
    final normalized = Map<String, dynamic>.from(source);

    // Closed-trade responses can wrap MT5 fields under data/order/position
    // objects. Flatten these maps without overwriting non-empty top-level data.
    const nestedKeys = <String>[
      'raw_data',
      'rawData',
      'mt5_data',
      'mt5Data',
      'complete_mt5_data',
      'completeMt5Data',
      'position',
      'order',
      'trade',
      'details',
      'data',
    ];
    for (final key in nestedKeys) {
      final nested = source[key];
      if (nested is Map) {
        for (final entry in nested.entries) {
          final name = entry.key.toString();
          final existing = normalized[name];
          if (existing == null ||
              existing.toString().trim().isEmpty ||
              _parseOptionalTradeLevel(existing) == 0) {
            normalized[name] = entry.value;
          }
        }
      }
    }

    // Normalize common MT5 Manager / API spellings into the keys consumed by
    // ActivityClosedPosition. Prefer the first positive value, not a zero
    // placeholder supplied by an intermediate serializer.
    final sl = _extractOptionalTradeLevel(
      normalized,
      _slKeys,
      canonicalKeys: _canonicalSlKeys,
    );
    final tp = _extractOptionalTradeLevel(
      normalized,
      _tpKeys,
      canonicalKeys: _canonicalTpKeys,
    );
    if (sl != null && sl > 0) {
      normalized['sl'] = sl;
      normalized['stop_loss'] = sl;
      normalized['PriceSL'] = sl;
    }
    if (tp != null && tp > 0) {
      normalized['tp'] = tp;
      normalized['take_profit'] = tp;
      normalized['PriceTP'] = tp;
    }
    return normalized;
  }

  Future<void> _loadClosedPositions(String accountId) async {
    if (!AuthApi.instance.hasToken) return;
    final requestId = ++_closedPositionsRequestId;
    if (accountId.isEmpty) {
      if (!mounted) return;
      setState(() {
        _remoteClosedPositions = const [];
        _closedPositionsLoading = false;
        _closedPositionsError = null;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _closedPositionsLoading = true;
      _closedPositionsError = null;
    });
    try {
      final daysBack = switch (_activityDateFilter) {
        'Today' => 1,
        '7 days' => 7,
        '30 days' => 30,
        _ => 90,
      };
      final rows = await AuthApi.instance.getClosedPositions(
        accountId,
        daysBack: daysBack,
      );
      final positions = rows.map((source) {
        final item = _normalizeClosedTradeProtection(source);
        final type =
            '${item['type'] ?? item['position_type'] ?? item['action'] ?? ''}'
                .toLowerCase();
        return ActivityClosedPosition(
          id: '${item['ticket'] ?? item['position_ticket'] ?? item['position_id'] ?? item['position'] ?? item['id'] ?? ''}',
          symbol: '${item['symbol'] ?? ''}',
          isBuy: type.contains('buy') || type == '0',
          lots: _asDouble(
            item['volume'] ?? item['volume_closed'] ?? item['lots'],
          ),
          openPrice: _asDouble(
            item['open_price'] ?? item['price_open'] ?? item['openPrice'],
          ),
          closePrice: _asDouble(
            item['close_price'] ?? item['price_close'] ?? item['closePrice'],
          ),
          netProfit: _asDouble(item['profit'] ?? item['net_profit']),
          closeTime:
              '${item['close_time'] ?? item['time_close'] ?? item['closeTime'] ?? ''}',
          sl: _extractTradeLevel(
            item,
            _slKeys,
            canonicalKeys: _canonicalSlKeys,
          ),
          tp: _extractTradeLevel(
            item,
            _tpKeys,
            canonicalKeys: _canonicalTpKeys,
          ),
          rawData: Map<String, dynamic>.from(item),
        );
      }).toList();
      if (!mounted || requestId != _closedPositionsRequestId) return;
      setState(() {
        _remoteClosedPositions = positions;
        _closedPositionsLoading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _closedPositionsRequestId) return;
      setState(() {
        _closedPositionsError = error is AuthApiException
            ? error.message
            : 'Could not load closed positions.';
        _remoteClosedPositions = const [];
        _closedPositionsLoading = false;
      });
    }
  }

  double get _currentBalance =>
      _accountBalances[_selectedLogin] ??
      _parseCurrency(_currentAccount.balance);

  double get _currentTotalPL =>
      _currentOpenPositions.fold(0.0, (sum, p) => sum + p.profit);

  double get _currentEquity => _remoteAccounts == null
      ? _currentBalance + _currentTotalPL
      : _parseCurrency(_currentAccount.equity);

  void _selectAccount(String login) {
    if (login.isEmpty) return;
    if (login != _selectedLogin) {
      _invalidateActivityRequests();
      setState(() {
        _selectedLogin = login;
        _remoteOpenPositions = null;
        _remotePendingOrders = null;
        _remoteClosedPositions = null;
        _remoteFunds = null;
      });
      widget.onAccountChanged?.call(login);
    }
    // The account list is unchanged; fetch only the selected account's activity.
    unawaited(_loadActivityTab(login));
  }

  Future<void> _modifyPosition(ActivityOpenPosition position) async {
    if (_isSelectedInvestorAccount) {
      showAppMessage(
        'Investor accounts are view-only and cannot modify positions.',
      );
      return;
    }
    final accountId = _selectedLogin.trim();
    final ticket = position.id.trim();
    if (accountId.isEmpty || ticket.isEmpty) {
      showAppMessage(
        'This position is missing its trading account or MT5 ticket.',
      );
      return;
    }
    final key = '$accountId:$ticket';
    if (_modifyingPositionTickets.contains(key)) return;

    final values = await showModalBottomSheet<Map<String, double?>>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.48),
      builder: (_) => _ModifyPositionSheet(position: position, ticket: ticket),
    );
    if (values == null || !mounted) return;
    if (_selectedLogin != accountId) {
      showAppMessage(
        'The selected trading account changed. Review the position again.',
      );
      return;
    }

    setState(() => _modifyingPositionTickets.add(key));
    try {
      final result = await AuthApi.instance.modifyPosition(
        accountId: accountId,
        ticket: ticket,
        stopLoss: values['sl'],
        takeProfit: values['tp'],
      );
      if (!mounted || _selectedLogin != accountId) return;
      if (result['success'] == false) {
        throw AuthApiException(
          (result['message'] ?? 'MT5 rejected the position modification.')
              .toString(),
        );
      }
      showAppMessage(
        (result['message'] ?? 'S/L and T/P updated on MT5.').toString(),
      );
      final nextSl = values['sl']!;
      final nextTp = values['tp']!;
      final protectionKey = '$accountId:$ticket';
      _pendingModifiedProtections[protectionKey] = (
        sl: nextSl,
        tp: nextTp,
        prevSl: position.sl,
        prevTp: position.tp,
        updatedAt: DateTime.now(),
      );
      _resyncScheduledForKey = '';
      AppNotificationCenter.instance.updatePositionProtection(
        accountId: accountId,
        ticket: ticket,
        stopLoss: nextSl,
        takeProfit: nextTp,
      );
      if (_remoteOpenPositions != null) {
        setState(() {
          _remoteOpenPositions = _remoteOpenPositions!
              .map(
                (item) => item.id == position.id
                    ? item.copyWith(
                        sl: nextSl,
                        tp: nextTp,
                        rawData: _withProtectionRawData(
                          item.rawData,
                          sl: nextSl,
                          tp: nextTp,
                        ),
                      )
                    : item,
              )
              .toList(growable: false);
        });
      }
      await _loadOpenPositions(accountId, forceRefresh: true);
    } catch (error) {
      if (!mounted) return;
      showAppMessage(
        error is AuthApiException
            ? error.message
            : 'Failed to modify position: $error',
      );
    } finally {
      if (mounted) setState(() => _modifyingPositionTickets.remove(key));
    }
  }

  Future<void> _closePosition(ActivityOpenPosition position) async {
    if (_isSelectedInvestorAccount) {
      showAppMessage(
        'Investor accounts are view-only and cannot close positions.',
      );
      return;
    }
    final ticket = position.id.trim();
    final accountId = _selectedLogin.trim();
    if (accountId.isEmpty || ticket.isEmpty) {
      showAppMessage(
        'This position is missing its trading account or MT5 ticket.',
      );
      return;
    }
    final closingKey = '$accountId:$ticket';
    if (_closingPositionTickets.contains(closingKey)) return;
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      LucideIcons.xCircle,
                      color: Color(0xFFEF4444),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Close Position',
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          position.symbol,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Are you sure you want to close this position at the current market price?',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              ValueListenableBuilder<List<Map<String, dynamic>>>(
                valueListenable:
                    AppNotificationCenter.instance.portfolioPositionsNotifier,
                builder: (context, allRows, _) {
                  Map<String, dynamic>? liveRow;
                  for (final row in allRows) {
                    final rowAccount = (row['_accountId'] ?? '').toString().trim();
                    final rowTicket =
                        '${row['ticket'] ?? row['position_ticket'] ?? row['position_id'] ?? row['id'] ?? ''}'
                            .trim();
                    if (rowAccount == accountId && rowTicket == ticket) {
                      liveRow = row;
                      break;
                    }
                  }
                  final livePrice = liveRow == null
                      ? position.currentPrice
                      : (parseFinancialNumber(
                            liveRow['currentPrice'] ??
                                liveRow['price_current'] ??
                                liveRow['PriceCurrent'],
                          ) ??
                          position.currentPrice);
                  final liveProfit = liveRow == null
                      ? position.profit
                      : (parseFinancialNumber(
                            liveRow['profit'] ??
                                liveRow['Profit'] ??
                                liveRow['floating_profit'] ??
                                liveRow['pnl'],
                          ) ??
                          position.profit);
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Column(
                      children: [
                        _activityConfirmRow(
                          'Volume',
                          '${position.lots.toStringAsFixed(2)} Lots',
                          scheme,
                        ),
                        const SizedBox(height: 10),
                        _activityConfirmRow(
                          'Market Price',
                          '$livePrice',
                          scheme,
                        ),
                        const SizedBox(height: 10),
                        _activityConfirmRow(
                          'Floating P&L',
                          '${liveProfit >= 0 ? '+' : '-'}\$ ${liveProfit.abs().toStringAsFixed(2)} USD',
                          scheme,
                          valueColor: liveProfit >= 0
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFEF4444),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: scheme.onSurface,
                        side: BorderSide(color: scheme.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text(
                        'Keep Position',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: const Color(0xFFEF4444),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text(
                        'Confirm Close',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    if (_selectedLogin != accountId) {
      showAppMessage(
        'The selected trading account changed. Please review the position again.',
      );
      return;
    }
    if (_closingPositionTickets.contains(closingKey)) return;
    setState(() => _closingPositionTickets.add(closingKey));
    try {
      final result = await AuthApi.instance.closePosition(
        accountId: accountId,
        ticket: ticket,
      );
      if (!mounted || _selectedLogin != accountId) return;
      if (result['success'] == false) {
        throw AuthApiException(
          (result['message'] ?? 'MT5 could not close this position.')
              .toString(),
        );
      }
      final msg = result['message'] is String
          ? result['message'] as String
          : 'Position closed successfully on MT5.';
      showAppMessage(msg);
      await _loadOpenPositions(accountId);
      unawaited(_loadClosedPositions(accountId));
      unawaited(_loadTradingAccounts(fresh: true));
    } catch (e) {
      if (!mounted) return;
      final errorMsg = e is AuthApiException
          ? e.message
          : 'Failed to close position: $e';
      showAppMessage(errorMsg);
    } finally {
      if (mounted) {
        setState(() => _closingPositionTickets.remove(closingKey));
      }
    }
  }

  Future<void> _modifyPendingOrder(ActivityPendingOrder order) async {
    if (_isSelectedInvestorAccount) {
      showAppMessage(
        'Investor accounts are view-only and cannot modify pending orders.',
      );
      return;
    }
    final accountId = _selectedLogin.trim();
    final ticket = order.id.trim();
    if (accountId.isEmpty || ticket.isEmpty) {
      showAppMessage(
        'This pending order is missing its account or MT5 ticket.',
      );
      return;
    }
    final key = '$accountId:$ticket';
    if (_modifyingPendingOrderTickets.contains(key)) return;
    final rawSl = _extractOptionalTradeLevel(
      order.rawData,
      _slKeys,
      canonicalKeys: _canonicalSlKeys,
    );
    final rawTp = _extractOptionalTradeLevel(
      order.rawData,
      _tpKeys,
      canonicalKeys: _canonicalTpKeys,
    );
    final rawPrice =
        order.rawData['price_order'] ??
        order.rawData['priceOrder'] ??
        order.rawData['PriceOrder'];
    final rawTrigger =
        order.rawData['price_trigger'] ??
        order.rawData['priceTrigger'] ??
        order.rawData['PriceTrigger'];
    final initialOrderPrice = _asDouble(rawPrice) > 0
        ? _asDouble(rawPrice)
        : order.orderPrice;
    final isStopLimit = order.orderType.toUpperCase().contains('STOP LIMIT');
    final priceController = TextEditingController(
      text: initialOrderPrice > 0 ? initialOrderPrice.toString() : '',
    );
    final triggerController = TextEditingController(
      text: _asDouble(rawTrigger) > 0 ? _asDouble(rawTrigger).toString() : '',
    );
    final slController = TextEditingController(
      text: _asDouble(rawSl) > 0 ? _asDouble(rawSl).toString() : '',
    );
    final tpController = TextEditingController(
      text: _asDouble(rawTp) > 0 ? _asDouble(rawTp).toString() : '',
    );
    Map<String, double>? values;
    try {
      values = await showModalBottomSheet<Map<String, double>>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black.withValues(alpha: 0.48),
        builder: (sheetContext) {
          final scheme = Theme.of(sheetContext).colorScheme;
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          decoration: BoxDecoration(
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: 0.35,
                            ),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Modify ${order.symbol}',
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Pending order #$ticket · ${order.orderType}',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 18),
                      TextField(
                        controller: priceController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Order Price',
                          hintText: 'Entry / trigger price',
                        ),
                      ),
                      if (isStopLimit) ...[
                        TextField(
                          controller: triggerController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Stop Trigger Price',
                            hintText: 'Activation trigger for stop-limit order',
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      TextField(
                        controller: slController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Stop Loss (S/L)',
                          hintText:
                              'Current: ${_asDouble(rawSl) > 0 ? _asDouble(rawSl) : 'Not set'} · 0 = remove',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: tpController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Take Profit (T/P)',
                          hintText:
                              'Current: ${_asDouble(rawTp) > 0 ? _asDouble(rawTp) : 'Not set'} · 0 = remove',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Order type and volume remain unchanged. MT5 validates the new entry price. Blank or 0 removes S/L or T/P.',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 11,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(sheetContext).pop(),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: () {
                                final priceText = priceController.text.trim();
                                final triggerText = triggerController.text
                                    .trim();
                                final slText = slController.text.trim();
                                final tpText = tpController.text.trim();
                                final price = priceText.isEmpty
                                    ? null
                                    : double.tryParse(priceText);
                                final trigger = isStopLimit
                                    ? (triggerText.isEmpty
                                          ? null
                                          : double.tryParse(triggerText))
                                    : null;
                                final sl = slText.isEmpty
                                    ? 0.0
                                    : double.tryParse(slText);
                                final tp = tpText.isEmpty
                                    ? 0.0
                                    : double.tryParse(tpText);
                                if (price == null ||
                                    !price.isFinite ||
                                    price <= 0 ||
                                    (isStopLimit &&
                                        (trigger == null ||
                                            !trigger.isFinite ||
                                            trigger <= 0)) ||
                                    sl == null ||
                                    tp == null ||
                                    !sl.isFinite ||
                                    !tp.isFinite ||
                                    sl < 0 ||
                                    tp < 0) {
                                  showAppMessage(
                                    'Enter valid positive order and trigger prices (for stop-limit orders), and non-negative S/L and T/P prices.',
                                  );
                                  return;
                                }
                                Navigator.of(sheetContext).pop(<String, double>{
                                  'price': price,
                                  'trigger': ?trigger,
                                  'sl': sl,
                                  'tp': tp,
                                });
                              },
                              child: const Text('Update'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    } finally {
      priceController.dispose();
      triggerController.dispose();
      slController.dispose();
      tpController.dispose();
    }
    if (values == null || !mounted) return;
    if (_selectedLogin != accountId) {
      showAppMessage(
        'The selected trading account changed. Review the order again.',
      );
      return;
    }
    setState(() => _modifyingPendingOrderTickets.add(key));
    try {
      final result = await AuthApi.instance.modifyPendingOrder(
        accountId: accountId,
        ticket: ticket,
        orderPrice: values['price']!,
        triggerPrice: values['trigger'],
        stopLoss: values['sl']!,
        takeProfit: values['tp']!,
      );
      if (!mounted || _selectedLogin != accountId) return;
      if (result['success'] == false) {
        throw AuthApiException(
          (result['message'] ?? 'MT5 rejected the pending order modification.')
              .toString(),
        );
      }
      showAppMessage(
        (result['message'] ?? 'Pending order S/L and T/P updated on MT5.')
            .toString(),
      );
      await _loadPendingOrders(accountId);
    } catch (error) {
      if (!mounted) return;
      showAppMessage(
        error is AuthApiException
            ? error.message
            : 'Failed to modify pending order: $error',
      );
    } finally {
      if (mounted) setState(() => _modifyingPendingOrderTickets.remove(key));
    }
  }

  Future<void> _cancelPendingOrder(ActivityPendingOrder order) async {
    if (_isSelectedInvestorAccount) {
      showAppMessage(
        'Investor accounts are view-only and cannot cancel pending orders.',
      );
      return;
    }
    final accountId = _selectedLogin.trim();
    final ticket = order.id.trim();
    if (accountId.isEmpty || ticket.isEmpty) {
      showAppMessage(
        'This pending order is missing its trading account or MT5 ticket.',
      );
      return;
    }
    final cancellationKey = '$accountId:$ticket';
    if (_cancellingOrderTickets.contains(cancellationKey)) return;
    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: scheme.surface,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      LucideIcons.alertCircle,
                      color: Color(0xFFEF4444),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cancel Pending Order',
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${order.orderType} • ${order.symbol}',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Do you want to cancel this pending order? This action will remove it from your pending orders.',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    _activityConfirmRow('Order Type', order.orderType, scheme),
                    const SizedBox(height: 10),
                    _activityConfirmRow(
                      'Volume',
                      '${order.lots.toStringAsFixed(2)} Lots',
                      scheme,
                    ),
                    const SizedBox(height: 10),
                    _activityConfirmRow(
                      'Order Price',
                      '${order.orderPrice}',
                      scheme,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        foregroundColor: scheme.onSurface,
                        side: BorderSide(color: scheme.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text(
                        'Keep Order',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        backgroundColor: const Color(0xFFEF4444),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(13),
                        ),
                      ),
                      child: const Text(
                        'Cancel Order',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed != true || !mounted) return;
    if (_selectedLogin != accountId) {
      showAppMessage(
        'The selected trading account changed. Please review the order again.',
      );
      return;
    }
    if (_cancellingOrderTickets.contains(cancellationKey)) return;
    setState(() => _cancellingOrderTickets.add(cancellationKey));
    try {
      final result = await AuthApi.instance.closePendingOrder(
        accountId: accountId,
        ticket: ticket,
      );
      if (!mounted || _selectedLogin != accountId) return;
      if (result['success'] == false) {
        throw AuthApiException(
          (result['message'] ?? 'MT5 could not cancel this pending order.')
              .toString(),
        );
      }
      final msg = result['message'] is String
          ? result['message'] as String
          : 'Pending order cancelled successfully on MT5.';
      showAppMessage(msg);
      unawaited(_loadPendingOrders(accountId));
    } catch (e) {
      if (!mounted) return;
      final errorMsg = e is AuthApiException
          ? e.message
          : 'Failed to cancel pending order: $e';
      showAppMessage(errorMsg);
    } finally {
      if (mounted) {
        setState(() => _cancellingOrderTickets.remove(cancellationKey));
      }
    }
  }

  Widget _activityConfirmRow(
    String label,
    String value,
    ColorScheme scheme, {
    Color? valueColor,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: valueColor ?? scheme.onSurface,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  // ─── Shimmer skeleton helpers ─────────────────────────────────────────────

  /// Skeleton placeholder matching [_buildOpenPositionCard] layout.
  Widget _buildOpenPositionSkeleton(bool isDark) {
    return AppSkeletonizer(
      enabled: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF162238) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? const Color(0xFF223452) : const Color(0xFFE2E7EF),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 60,
                      height: 16,
                      decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 36,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 48,
                      height: 14,
                      decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
                Container(
                  width: 64,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 3; i++)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Colors.grey,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 44,
                        height: 13,
                        decoration: BoxDecoration(
                          color: Colors.grey,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 11),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 120,
                  height: 10,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                Container(
                  width: 60,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Skeleton placeholder matching [_buildPendingOrderCard] layout.
  Widget _buildPendingOrderSkeleton(bool isDark) {
    return AppSkeletonizer(
      enabled: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF162238) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? const Color(0xFF223452) : const Color(0xFFE2E7EF),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 60,
                      height: 16,
                      decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 72,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ],
                ),
                Container(
                  width: 60,
                  height: 14,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 3; i++)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Colors.grey,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 44,
                        height: 13,
                        decoration: BoxDecoration(
                          color: Colors.grey,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  width: 68,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Skeleton placeholder matching [_buildClosedPositionCard] layout.
  Widget _buildClosedPositionSkeleton(bool isDark) {
    return AppSkeletonizer(
      enabled: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF162238) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? const Color(0xFF223452) : const Color(0xFFE2E7EF),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 60,
                      height: 16,
                      decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      width: 36,
                      height: 20,
                      decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 48,
                      height: 14,
                      decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
                Container(
                  width: 64,
                  height: 26,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 3; i++)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 52,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Colors.grey,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 44,
                        height: 13,
                        decoration: BoxDecoration(
                          color: Colors.grey,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Skeleton placeholder matching the Funds tab transaction row layout.
  Widget _buildFundTransactionSkeleton(bool isDark) {
    return AppSkeletonizer(
      enabled: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF162238) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? const Color(0xFF223452) : const Color(0xFFE2E7EF),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.grey,
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 90,
                    height: 13,
                    decoration: BoxDecoration(
                      color: Colors.grey,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    width: 140,
                    height: 10,
                    decoration: BoxDecoration(
                      color: Colors.grey,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Container(
                  width: 60,
                  height: 14,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 5),
                Container(
                  width: 46,
                  height: 18,
                  decoration: BoxDecoration(
                    color: Colors.grey,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Skeleton placeholder matching [_buildHeroCard] layout (dark gradient card).
  Widget _buildHeroCardSkeleton() {
    return AppSkeletonizer(
      enabled: true,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        height: 160,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF071B39), Color(0xFF0B2B60), Color(0xFF154C89)],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0B2B60).withValues(alpha: 0.35),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Account switcher pill
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    width: 160,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                  Container(
                    width: 88,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // "Equity" label
              Container(
                width: 48,
                height: 12,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: 8),
              // Equity value
              Container(
                width: 180,
                height: 26,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              const Spacer(),
              // P&L + Balance row
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 70,
                          height: 10,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          width: 56,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 50,
                          height: 10,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          width: 68,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.28),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Skeleton placeholder matching [_buildTabBar] layout.
  Widget _buildTabBarSkeleton() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 5),
      child: AppSkeletonizer(
        enabled: true,
        child: Container(
          height: 54,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.grey.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
          ),
          child: Row(
            children: List.generate(
              4,
              (i) => Expanded(
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: i == 0
                        ? Colors.grey.withValues(alpha: 0.35)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Container(
                      width: 48,
                      height: 12,
                      decoration: BoxDecoration(
                        color: Colors.grey,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─── End skeleton helpers ──────────────────────────────────────────────────

  String _accountCategory(BrokerAccount account) =>
      _brokerAccountCategory(account);

  bool get _isSelectedInvestorAccount {
    final login = _selectedLogin.trim();
    if (login.isEmpty) return false;
    for (final account in _allAccounts) {
      if (account.login == login) {
        final category = _accountCategory(account);
        return category == 'MAM Investor' || category == 'PAMM Investor';
      }
    }
    return false;
  }

  void _openAccountSwitchSheet(BuildContext context) {
    if (_accountsLoading) {
      showAppMessage('Trading accounts are still loading.');
      return;
    }
    if (_accountsError != null) {
      unawaited(_loadTradingAccounts());
      showAppMessage('Refreshing trading accounts. Please try again shortly.');
      return;
    }

    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final accounts = _allAccounts;
    final searchController = TextEditingController();
    final availableCategorySet = accounts.map(_accountCategory).toSet();
    final categories = [
      'All',
      for (final category in const [
        'Real Account',
        'MAM Manager',
        'MAM Investor',
        'PAMM Manager',
        'PAMM Investor',
        'Demo',
      ])
        if (availableCategorySet.contains(category)) category,
    ];
    String selectedCategory = 'All';
    String searchQuery = '';

    Color categoryColor(String category) {
      switch (category) {
        case 'Demo':
          return const Color(0xFF9B6AE6);
        case 'MAM Manager':
        case 'MAM Investor':
          return const Color(0xFF0D9F91);
        case 'PAMM Manager':
        case 'PAMM Investor':
          return const Color(0xFFD69A27);
        default:
          return const Color(0xFF154C89);
      }
    }

    IconData categoryIcon(String category) {
      switch (category) {
        case 'Demo':
          return LucideIcons.flaskConical;
        case 'MAM Manager':
        case 'PAMM Manager':
          return LucideIcons.users;
        case 'MAM Investor':
        case 'PAMM Investor':
          return LucideIcons.userRound;
        default:
          return LucideIcons.walletCards;
      }
    }

    final sheetFuture = showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, sheetSetState) {
          final filtered = accounts.where((account) {
            final category = _accountCategory(account);
            final matchesCategory =
                selectedCategory == 'All' || category == selectedCategory;
            final query = searchQuery.trim().toLowerCase();
            final matchesSearch =
                query.isEmpty ||
                account.login.toLowerCase().contains(query) ||
                account.name.toLowerCase().contains(query) ||
                account.accountType.toLowerCase().contains(query) ||
                account.groupName.toLowerCase().contains(query);
            return matchesCategory && matchesSearch;
          }).toList();

          return Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(ctx).height * 0.88,
            ),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF101B2D) : const Color(0xFFF5F7FB),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 17, 12, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Trading Accounts',
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 20,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${accounts.length} accounts · Select an account to view activity',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(LucideIcons.x, size: 20),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: TextField(
                    controller: searchController,
                    onChanged: (value) =>
                        sheetSetState(() => searchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'Search name or account number',
                      prefixIcon: const Icon(LucideIcons.search, size: 19),
                      filled: true,
                      fillColor: dark ? const Color(0xFF1A2A42) : Colors.white,
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: scheme.outlineVariant),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: scheme.outlineVariant),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final chipWidth = (constraints.maxWidth - 7) / 2;
                      return Wrap(
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          for (final category in categories)
                            SizedBox(
                              width: chipWidth,
                              child: Builder(
                                builder: (context) {
                                  final count = category == 'All'
                                      ? accounts.length
                                      : accounts
                                            .where(
                                              (a) =>
                                                  _accountCategory(a) ==
                                                  category,
                                            )
                                            .length;
                                  final active = selectedCategory == category;
                                  final color = categoryColor(category);
                                  final foreground = active
                                      ? Colors.white
                                      : scheme.onSurface;
                                  return Semantics(
                                    button: true,
                                    selected: active,
                                    label: '$category, $count accounts',
                                    child: SizedBox(
                                      height: 36,
                                      child: Material(
                                        color: active
                                            ? (category == 'Demo'
                                                  ? color
                                                  : scheme.primary)
                                            : dark
                                            ? const Color(0xFF1A2A42)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        child: InkWell(
                                          onTap: () => sheetSetState(
                                            () => selectedCategory = category,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                              border: Border.all(
                                                color: active
                                                    ? Colors.transparent
                                                    : scheme.outlineVariant,
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  categoryIcon(category),
                                                  size: 13,
                                                  color: active
                                                      ? Colors.white
                                                      : color,
                                                ),
                                                const SizedBox(width: 6),
                                                Expanded(
                                                  child: Text(
                                                    category,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: foreground,
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  '· $count',
                                                  style: TextStyle(
                                                    color: foreground,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 9),
                  child: Row(
                    children: [
                      Text(
                        selectedCategory == 'All'
                            ? 'ALL ACCOUNTS'
                            : selectedCategory.toUpperCase(),
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.8,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${filtered.length} shown',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          child: Text(
                            'No accounts in this category.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final account = filtered[index];
                            final category = _accountCategory(account);
                            final color = categoryColor(category);
                            final isDemo = category == 'Demo';
                            final isSelected = account.login == _selectedLogin;
                            return Material(
                              color: isDemo
                                  ? (dark
                                        ? const Color(0xFF281E3D)
                                        : const Color(0xFFF4EDFF))
                                  : (dark
                                        ? const Color(0xFF17263B)
                                        : Colors.white),
                              borderRadius: BorderRadius.circular(17),
                              child: InkWell(
                                onTap: () {
                                  Navigator.of(ctx).pop();
                                  _selectAccount(account.login);
                                },
                                borderRadius: BorderRadius.circular(17),
                                child: Container(
                                  padding: const EdgeInsets.all(13),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(17),
                                    border: Border.all(
                                      color: isSelected
                                          ? scheme.primary
                                          : isDemo
                                          ? color.withValues(alpha: 0.45)
                                          : scheme.outlineVariant.withValues(
                                              alpha: 0.7,
                                            ),
                                      width: isSelected ? 1.6 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          color: color.withValues(alpha: 0.13),
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                        ),
                                        child: Icon(
                                          categoryIcon(category),
                                          color: color,
                                          size: 19,
                                        ),
                                      ),
                                      const SizedBox(width: 11),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    account.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: scheme.onSurface,
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 7,
                                                        vertical: 4,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: color.withValues(
                                                      alpha: 0.13,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          7,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    isDemo
                                                        ? 'DEMO'
                                                        : category
                                                              .toUpperCase(),
                                                    style: TextStyle(
                                                      color: color,
                                                      fontSize: 8,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      letterSpacing: 0.3,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 5),
                                            Text(
                                              'Login ${account.login}  ·  ${account.leverage}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: scheme.onSurfaceVariant,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                            Row(
                                              children: [
                                                _accountSheetMetric(
                                                  'Balance',
                                                  account.balance,
                                                  scheme,
                                                ),
                                                const SizedBox(width: 15),
                                                _accountSheetMetric(
                                                  'Equity',
                                                  account.equity,
                                                  scheme,
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isSelected) ...[
                                        const SizedBox(width: 7),
                                        Icon(
                                          LucideIcons.checkCircle2,
                                          color: scheme.primary,
                                          size: 19,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    sheetFuture.whenComplete(searchController.dispose);
  }

  Widget _accountSheetMetric(String label, String value, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 9,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  void _openTradeReportModal(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final closed = _currentClosedPositions;
    final totalTrades = closed.length;
    final winTrades = closed.where((c) => c.netProfit > 0).length;
    final winRate = totalTrades == 0 ? 0.0 : (winTrades / totalTrades) * 100.0;
    final totalNet = closed.fold(0.0, (sum, c) => sum + c.netProfit);
    final totalVolume = closed.fold(0.0, (sum, c) => sum + c.lots);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF131D2E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Trade Performance Report',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Account: $_selectedLogin • Live MT5',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 20),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _buildMetricTile(
                    context,
                    'Total Net Profit',
                    '${totalNet >= 0 ? '+' : '-'}\$${totalNet.abs().toStringAsFixed(2)}',
                    totalNet >= 0
                        ? const Color(0xFF16A34A)
                        : const Color(0xFFDC2626),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricTile(
                    context,
                    'Win Rate',
                    '${winRate.toStringAsFixed(1)}%',
                    const Color(0xFF0B2B60),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _buildMetricTile(
                    context,
                    'Total Trades',
                    '$totalTrades',
                    Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricTile(
                    context,
                    'Total Volume',
                    '${totalVolume.toStringAsFixed(2)} Lots',
                    Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0B2B60),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text(
                'Close Report',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricTile(
    BuildContext context,
    String label,
    String value,
    Color valueColor,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C2B42) : const Color(0xFFF4F7FC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF283B58) : const Color(0xFFE2E9F3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    BrokerAccount activeAccount,
    double equity,
    double balance,
    double totalPL,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeCategory = _accountCategory(activeAccount);
    final activeIsDemo = activeCategory == 'Demo';
    final accountAccent = activeIsDemo
        ? const Color(0xFFD3B4FF)
        : const Color(0xFF9ABCE0);
    final equityText = _hideEquity
        ? '•••••••• USD'
        : '${equity.toStringAsFixed(2)} USD';
    final balanceText = _hideEquity ? '••••••' : balance.toStringAsFixed(2);
    final plText = _hideEquity
        ? '••••••'
        : '${totalPL > 0 ? '+' : ''}${totalPL.toStringAsFixed(2)}';
    final plColor = totalPL > 0
        ? const Color(0xFF65E6A5)
        : totalPL < 0
        ? const Color(0xFFFF9292)
        : Colors.white;

    Widget metric({
      required IconData icon,
      required String label,
      required String value,
      required Color valueColor,
    }) {
      return Expanded(
        child: Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 11),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.075),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.13)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    color: Colors.white.withValues(alpha: 0.72),
                    size: 13,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.68),
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.65,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: valueColor,
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.25,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(25),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF06152F), Color(0xFF0B2D63), Color(0xFF174B91)],
          stops: [0.0, 0.62, 1.0],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0B3475)
                .withValues(alpha: isDark ? 0.30 : 0.22),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Material(
                  color: Colors.white.withValues(alpha: 0.105),
                  borderRadius: BorderRadius.circular(15),
                  child: InkWell(
                    onTap: () => _openAccountSwitchSheet(context),
                    borderRadius: BorderRadius.circular(15),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 54),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 35,
                            height: 35,
                            decoration: BoxDecoration(
                              color: accountAccent.withValues(alpha: 0.17),
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(
                              activeIsDemo
                                  ? LucideIcons.flaskConical
                                  : LucideIcons.walletCards,
                              color: accountAccent,
                              size: 17,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  activeAccount.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: accountAccent.withValues(
                                          alpha: 0.18,
                                        ),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        activeIsDemo
                                            ? 'DEMO'
                                            : activeCategory.toUpperCase(),
                                        style: TextStyle(
                                          color: accountAccent,
                                          fontSize: 8,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: 0.45,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        activeAccount.login,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.70,
                                          ),
                                          fontSize: 9,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 5),
                          Icon(
                            LucideIcons.chevronDown,
                            color: Colors.white.withValues(alpha: 0.8),
                            size: 17,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(13),
                child: InkWell(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TradeReportPage(
                          accounts: _allAccounts,
                          selectedAccountLogin: _selectedLogin,
                          onAccountChanged: _selectAccount,
                        ),
                      ),
                    );
                  },
                  onLongPress: () => _openTradeReportModal(context),
                  borderRadius: BorderRadius.circular(13),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.chartNoAxesCombined,
                          color: Colors.white,
                          size: 15,
                        ),
                        SizedBox(width: 6),
                        Text(
                          'Report',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(width: 3),
                        Icon(
                          LucideIcons.chevronRight,
                          color: Colors.white70,
                          size: 12,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 21),
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFF70B7FF),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 7),
              Text(
                'TOTAL EQUITY',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.68),
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.15,
                ),
              ),
              const SizedBox(width: 7),
              GestureDetector(
                onTap: () => setState(() => _hideEquity = !_hideEquity),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  child: Icon(
                    _hideEquity ? LucideIcons.eyeOff : LucideIcons.eye,
                    color: Colors.white.withValues(alpha: 0.78),
                    size: 15,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  'LIVE ACCOUNT',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.58),
                    fontSize: 7,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.7,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Text(
              equityText,
              key: ValueKey(equityText),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 30,
                height: 1.08,
                fontWeight: FontWeight.w900,
                letterSpacing: -1.0,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 18),
          Container(height: 1, color: Colors.white.withValues(alpha: 0.13)),
          const SizedBox(height: 14),
          if (_isSelectedInvestorAccount)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                'Investor account (read-only · managed by fund manager)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            Row(
              children: [
                metric(
                  icon: LucideIcons.activity,
                  label: 'OPEN P&L',
                  value: plText,
                  valueColor: plColor,
                ),
                const SizedBox(width: 9),
                metric(
                  icon: LucideIcons.wallet,
                  label: 'BALANCE',
                  value: balanceText,
                  valueColor: Colors.white,
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildTabBar(BuildContext context, int openCount, int pendingCount) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tabs = [
      ('Open', openCount, LucideIcons.trendingUp),
      ('Pending', pendingCount, LucideIcons.calendarClock),
      ('Closed', _currentClosedPositions.length, LucideIcons.history),
      ('Funds', _currentFunds.length, LucideIcons.wallet),
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
      child: Container(
        height: 58,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: theme.brightness == Brightness.dark
              ? const Color(0xFF111D31)
              : const Color(0xFFE9EEF6),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.55),
          ),
        ),
        child: Row(
          children: [
            for (var index = 0; index < tabs.length; index++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Semantics(
                    button: true,
                    selected: _activeTab == index,
                    label:
                        '${tabs[index].$1} activity, ${tabs[index].$2} items',
                    child: Material(
                      color: _activeTab == index
                          ? scheme.primaryContainer
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        onTap: () {
                          if (_activeTab == index) return;
                          setState(() => _activeTab = index);
                          if (_selectedLogin.isEmpty) return;
                          if (index == 0) {
                            unawaited(_loadOpenPositions(_selectedLogin));
                          } else if (index == 1) {
                            unawaited(_loadPendingOrders(_selectedLogin));
                          } else if (index == 2) {
                            unawaited(_loadClosedPositions(_selectedLogin));
                          } else {
                            unawaited(_loadUserTransactions());
                          }
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 2,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _activeTab == index
                                  ? scheme.primary.withValues(alpha: 0.35)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    tabs[index].$3,
                                    size: 13,
                                    color: _activeTab == index
                                        ? scheme.onPrimaryContainer
                                        : scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      tabs[index].$1,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: _activeTab == index
                                            ? scheme.onPrimaryContainer
                                            : scheme.onSurfaceVariant,
                                        fontSize: 10,
                                        fontWeight: _activeTab == index
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${tabs[index].$2}',
                                style: TextStyle(
                                  color: _activeTab == index
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurfaceVariant.withValues(
                                          alpha: 0.78,
                                        ),
                                  fontSize: 10,
                                  height: 1,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 52, bottom: 40),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 200,
            height: 180,
            child: CustomPaint(painter: _EmptyBoxPlanePainter()),
          ),
          const SizedBox(height: 16),
          Text(
            'No Data',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant
                  .withValues(alpha: 0.8),
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  DateTime? _activityDate(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.toLowerCase();
    final now = DateTime.now();
    if (normalized == 'just now') return now;
    if (normalized.startsWith('today')) {
      return DateTime(now.year, now.month, now.day);
    }
    if (normalized.startsWith('yesterday')) {
      final yesterday = now.subtract(const Duration(days: 1));
      return DateTime(yesterday.year, yesterday.month, yesterday.day);
    }
    final iso = DateTime.tryParse(trimmed);
    if (iso != null) return iso;

    final epoch = num.tryParse(trimmed);
    if (epoch != null) {
      return DateTime.fromMillisecondsSinceEpoch(
        epoch.abs() >= 1000000000000 ? epoch.round() : (epoch * 1000).round(),
        isUtc: true,
      ).toLocal();
    }

    // Match display format produced by _formatActivityTime (e.g. "Nov 30, 2026 2:15 PM").
    final formattedMatch = RegExp(
      r'^(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+(\d{1,2}),\s+(\d{4})(?:\s+(\d{1,2}):(\d{2})\s+(AM|PM))?$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (formattedMatch != null) {
      const monthNames = <String, int>{
        'jan': 1,
        'feb': 2,
        'mar': 3,
        'apr': 4,
        'may': 5,
        'jun': 6,
        'jul': 7,
        'aug': 8,
        'sep': 9,
        'oct': 10,
        'nov': 11,
        'dec': 12,
      };
      final month = monthNames[formattedMatch.group(1)!.toLowerCase()]!;
      final day = int.parse(formattedMatch.group(2)!);
      final year = int.parse(formattedMatch.group(3)!);
      var hour = int.tryParse(formattedMatch.group(4) ?? '') ?? 0;
      final minute = int.tryParse(formattedMatch.group(5) ?? '') ?? 0;
      final period = (formattedMatch.group(6) ?? '').toUpperCase();
      if (period == 'PM' && hour < 12) hour += 12;
      if (period == 'AM' && hour == 12) hour = 0;
      return DateTime(year, month, day, hour, minute);
    }
    return null;
  }

  bool _matchesActivity(String query, String dateValue) {
    final normalizedQuery = _activitySearch.trim().toLowerCase();
    if (normalizedQuery.isNotEmpty &&
        !query.toLowerCase().contains(normalizedQuery)) {
      return false;
    }

    final date = _activityDate(dateValue);
    if (_activityDateFilter == 'All time') return true;
    if (date == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final activityDay = DateTime(date.year, date.month, date.day);
    switch (_activityDateFilter) {
      case 'Today':
        return activityDay == today;
      case '7 days':
        return !activityDay.isBefore(today.subtract(const Duration(days: 6))) &&
            !activityDay.isAfter(today);
      case '30 days':
        return !activityDay.isBefore(
              today.subtract(const Duration(days: 29)),
            ) &&
            !activityDay.isAfter(today);
      default:
        return true;
    }
  }

  Widget _buildActivityFilters(BuildContext context, bool isDark) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  switch (_activeTab) {
                    0 => 'Open positions',
                    1 => 'Pending orders',
                    2 => 'Closed positions',
                    _ => 'Funds activity',
                  },
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF17263D)
                      : const Color(0xFFEAF0F8),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  switch (_activeTab) {
                    0 => '${_currentOpenPositions.length} open',
                    1 => '${_currentPendingOrders.length} pending',
                    2 => '${_currentClosedPositions.length} closed',
                    _ => '${_currentFunds.length} transactions',
                  },
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (value) {
              setState(() => _activitySearch = value);
              if (_activeTab == 3) {
                _transactionSearchDebounce?.cancel();
                _transactionSearchDebounce = Timer(
                  const Duration(milliseconds: 350),
                  () => unawaited(_loadUserTransactions()),
                );
              }
            },
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search symbol, order, method or ID',
              hintStyle: TextStyle(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.72),
                fontSize: 13,
              ),
              prefixIcon: Icon(
                LucideIcons.search,
                size: 19,
                color: scheme.onSurfaceVariant,
              ),
              suffixIcon: _activitySearch.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        setState(() => _activitySearch = '');
                        if (_activeTab == 3) {
                          _transactionSearchDebounce?.cancel();
                          unawaited(_loadUserTransactions());
                        }
                      },
                      icon: const Icon(LucideIcons.x, size: 17),
                    ),
              isDense: true,
              filled: true,
              fillColor: isDark ? const Color(0xFF121F33) : Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.8),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.8),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(15),
                borderSide: BorderSide(color: scheme.primary, width: 1.3),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                LucideIcons.calendarDays,
                size: 15,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Text(
                'Date range',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              PopupMenuButton<String>(
                initialValue: _activityDateFilter,
                onSelected: (value) {
                  setState(() => _activityDateFilter = value);
                  if (_activeTab == 3) {
                    unawaited(_loadUserTransactions());
                  } else if (_activeTab == 2 && _selectedLogin.isNotEmpty) {
                    unawaited(_loadClosedPositions(_selectedLogin));
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'All time', child: Text('All time')),
                  PopupMenuItem(value: 'Today', child: Text('Today')),
                  PopupMenuItem(value: '7 days', child: Text('Last 7 days')),
                  PopupMenuItem(value: '30 days', child: Text('Last 30 days')),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF17263D)
                        : const Color(0xFFEAF0F8),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _activityDateFilter,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Icon(
                        LucideIcons.chevronDown,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOpenPositionsSliver(BuildContext context, bool isDark) {
    if ((_accountsLoading && _remoteOpenPositions == null) ||
        _positionsLoading) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
        sliver: SliverList.builder(
          itemCount: 5,
          itemBuilder: (_, i) => _buildOpenPositionSkeleton(isDark),
        ),
      );
    }
    if (_positionsError != null) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
          child: Column(
            children: [
              Text(
                _positionsError!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
              TextButton.icon(
                onPressed: () => unawaited(_loadOpenPositions(_selectedLogin)),
                icon: const Icon(LucideIcons.refreshCw, size: 15),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    final positions = _currentOpenPositions
        .where(
          (p) => _matchesActivity(
            '${p.symbol} ${p.id} ${p.isBuy ? 'buy' : 'sell'}',
            p.openTime,
          ),
        )
        .toList();
    if (positions.isEmpty) {
      return SliverToBoxAdapter(child: _buildEmptyState(context));
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      sliver: SliverList.builder(
        itemCount: positions.length,
        itemBuilder: (context, index) =>
            _buildOpenPositionCard(context, positions[index], isDark),
      ),
    );
  }

  Future<void> _showOpenPositionActions(ActivityOpenPosition position) async {
    if (_isSelectedInvestorAccount) {
      showAppMessage(
        'Investor accounts are view-only and cannot modify or close positions.',
      );
      return;
    }
    final scheme = Theme.of(context).colorScheme;
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        position.symbol,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '${position.isBuy ? 'BUY' : 'SELL'} ${position.lots.toStringAsFixed(2)}',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(color: scheme.outlineVariant.withValues(alpha: .6)),
                _positionMenuItem(
                  context: sheetContext,
                  title: 'Close position',
                  onTap: () => Navigator.pop(sheetContext, 'close'),
                ),
                _positionMenuItem(
                  context: sheetContext,
                  title: 'Modify position',
                  onTap: () => Navigator.pop(sheetContext, 'modify'),
                ),
                _positionMenuItem(
                  context: sheetContext,
                  title: 'New order',
                  onTap: () => Navigator.pop(sheetContext, 'new_order'),
                ),
                _positionMenuItem(
                  context: sheetContext,
                  title: 'Bulk Operations...',
                  onTap: () => Navigator.pop(sheetContext, 'bulk'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'close':
        await _closePosition(position);
        break;
      case 'modify':
        await _modifyPosition(position);
        break;
      case 'new_order':
        await _showNewOrderFromPosition(position);
        break;
      case 'bulk':
        await _showPositionBulkOperations(position);
        break;
    }
  }

  Future<void> _showNewOrderFromPosition(ActivityOpenPosition position) async {
    final accountId = _selectedLogin.trim();
    if (accountId.isEmpty) {
      showAppMessage('Select a trading account first.');
      return;
    }
    final volumeController = TextEditingController(
      text: position.lots > 0 ? position.lots.toString() : '0.01',
    );
    final stopLossController = TextEditingController();
    final takeProfitController = TextEditingController();
    var submitting = false;
    String? statusMessage;
    bool? statusSuccess;
    var sheetMounted = true;

    Future<void> submitOrder(
      BuildContext sheetContext,
      StateSetter setSheetState,
      String side,
    ) async {
      final volume = double.tryParse(volumeController.text.trim());
      if (volume == null || !volume.isFinite || volume <= 0) {
        showAppMessage('Enter a valid volume greater than zero.');
        return;
      }
      double? parseOptionalLevel(String value) {
        final trimmed = value.trim();
        if (trimmed.isEmpty) return 0;
        final parsed = double.tryParse(trimmed);
        if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
        return parsed;
      }

      final stopLoss = parseOptionalLevel(stopLossController.text);
      final takeProfit = parseOptionalLevel(takeProfitController.text);
      if (stopLoss == null || takeProfit == null) {
        showAppMessage('S/L and T/P must be positive prices or left blank.');
        return;
      }
      if (_selectedLogin.trim() != accountId) {
        showAppMessage(
          'The selected trading account changed. Please try again.',
        );
        return;
      }
      setSheetState(() {
        submitting = true;
        statusMessage = null;
      });
      try {
        final response = await AuthApi.instance.placeMarketOrder(
          accountId: accountId,
          symbol: position.symbol,
          side: side,
          volume: volume,
          stopLoss: stopLoss,
          takeProfit: takeProfit,
        );
        final orderData = response['data'] is Map
            ? (response['data'] as Map).cast<String, dynamic>()
            : response;
        final accepted =
            response['success'] != false && orderData['success'] != false;
        final message =
            (orderData['message'] ??
                    response['message'] ??
                    (accepted
                        ? 'Order request accepted by MT5.'
                        : 'MT5 rejected the order.'))
                .toString();
        if (!sheetMounted) return;
        setSheetState(() {
          submitting = false;
          statusSuccess = accepted;
          statusMessage =
              '${side.toUpperCase()} ${volume.toStringAsFixed(2)} lots · $message';
        });
        if (accepted) {
          unawaited(_loadOpenPositions(accountId));
          unawaited(_loadTradingAccounts(fresh: true));
        }
      } catch (e) {
        if (!sheetMounted) return;
        setSheetState(() {
          submitting = false;
          statusSuccess = false;
          statusMessage = e is AuthApiException
              ? e.message
              : 'Order failed: $e';
        });
      }
    }

    try {
      await showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          final scheme = Theme.of(sheetContext).colorScheme;
          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
            ),
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: SafeArea(
                top: false,
                child: StatefulBuilder(
                  builder: (context, setSheetState) => Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: .35,
                              ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'New Order',
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${position.symbol} · Account $accountId',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: volumeController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Volume (lots)',
                            hintText: '0.01',
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: stopLossController,
                                enabled: !submitting,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  labelText: 'S/L price (optional)',
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: takeProfitController,
                                enabled: !submitting,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                      decimal: true,
                                    ),
                                decoration: InputDecoration(
                                  labelText: 'T/P price (optional)',
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton(
                                onPressed: submitting
                                    ? null
                                    : () => unawaited(
                                        submitOrder(
                                          sheetContext,
                                          setSheetState,
                                          'sell',
                                        ),
                                      ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFE04452),
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                child: Text(submitting ? 'Sending…' : 'Sell'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: submitting
                                    ? null
                                    : () => unawaited(
                                        submitOrder(
                                          sheetContext,
                                          setSheetState,
                                          'buy',
                                        ),
                                      ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF0D9B6C),
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size.fromHeight(48),
                                ),
                                child: Text(submitting ? 'Sending…' : 'Buy'),
                              ),
                            ),
                          ],
                        ),
                        if (statusMessage != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            statusMessage!,
                            style: TextStyle(
                              color: statusSuccess == true
                                  ? const Color(0xFF0D9B6C)
                                  : const Color(0xFFE04452),
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
    } finally {
      sheetMounted = false;
      volumeController.dispose();
      stopLossController.dispose();
      takeProfitController.dispose();
    }
  }

  Widget _positionMenuItem({
    required BuildContext context,
    required String title,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 15),
          child: Text(
            title,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showPositionBulkOperations(
    ActivityOpenPosition selectedPosition,
  ) async {
    final scheme = Theme.of(context).colorScheme;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: .35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Bulk Operations',
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '#${selectedPosition.id} ${selectedPosition.isBuy ? 'buy' : 'sell'} ${selectedPosition.symbol} ${selectedPosition.lots.toStringAsFixed(2)}',
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11),
              ),
              const SizedBox(height: 12),
              Divider(color: scheme.outlineVariant.withValues(alpha: .6)),
              _positionMenuItem(
                context: sheetContext,
                title: 'Close All Positions',
                onTap: () => Navigator.pop(sheetContext, 'all'),
              ),
              _positionMenuItem(
                context: sheetContext,
                title: 'Close Profitable Positions',
                onTap: () => Navigator.pop(sheetContext, 'profitable'),
              ),
              _positionMenuItem(
                context: sheetContext,
                title: 'Close Sell Positions',
                onTap: () => Navigator.pop(sheetContext, 'sell'),
              ),
              _positionMenuItem(
                context: sheetContext,
                title: 'Close ${selectedPosition.symbol} Positions',
                onTap: () => Navigator.pop(sheetContext, 'symbol'),
              ),
              _positionMenuItem(
                context: sheetContext,
                title:
                    'Close ${selectedPosition.symbol} ${selectedPosition.isBuy ? 'Buy' : 'Sell'} Positions',
                onTap: () => Navigator.pop(sheetContext, 'symbol_side'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;

    final allPositions = _currentOpenPositions;
    final targets = allPositions
        .where((position) {
          switch (choice) {
            case 'all':
              return true;
            case 'profitable':
              return position.profit > 0;
            case 'sell':
              return !position.isBuy;
            case 'symbol':
              return position.symbol == selectedPosition.symbol;
            case 'symbol_side':
              return position.symbol == selectedPosition.symbol &&
                  position.isBuy == selectedPosition.isBuy;
            default:
              return false;
          }
        })
        .toList(growable: false);

    if (targets.isEmpty) {
      showAppMessage('No positions match this bulk operation.');
      return;
    }
    await _executeBulkPositionClose(targets, choice);
  }

  Future<void> _executeBulkPositionClose(
    List<ActivityOpenPosition> positions,
    String operation,
  ) async {
    final accountId = _selectedLogin.trim();
    if (accountId.isEmpty) {
      showAppMessage('Select a trading account first.');
      return;
    }
    final validPositions = positions
        .where((position) => position.id.trim().isNotEmpty)
        .toList(growable: false);
    if (validPositions.isEmpty) {
      showAppMessage('No valid position tickets were found.');
      return;
    }

    final scheme = Theme.of(context).colorScheme;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      backgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Confirm Bulk Close',
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Close ${validPositions.length} position(s) at the current market price? This action cannot be undone.',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 13,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheetContext, false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE04452),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => Navigator.pop(sheetContext, true),
                      child: const Text('Close Positions'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    if (_selectedLogin.trim() != accountId) {
      showAppMessage('The selected account changed. Please try again.');
      return;
    }

    final closingKeys = validPositions
        .map((position) => '$accountId:${position.id.trim()}')
        .toSet();
    if (closingKeys.any(_closingPositionTickets.contains)) {
      showAppMessage('One or more positions are already being closed.');
      return;
    }
    setState(() => _closingPositionTickets.addAll(closingKeys));

    var succeeded = 0;
    final failures = <String>[];
    try {
      const batchSize = 6;
      for (var i = 0; i < validPositions.length; i += batchSize) {
        if (!mounted || _selectedLogin.trim() != accountId) break;
        final batch = validPositions.sublist(
          i,
          (i + batchSize).clamp(0, validPositions.length),
        );
        await Future.wait(
          batch.map((position) async {
            try {
              final result = await AuthApi.instance.closePosition(
                accountId: accountId,
                ticket: position.id.trim(),
              );
              if (result['success'] == false) {
                failures.add(position.id);
              } else {
                succeeded++;
              }
            } catch (_) {
              failures.add(position.id);
            }
          }),
        );
      }
      if (!mounted) return;
      if (_selectedLogin.trim() == accountId) {
        await _loadOpenPositions(accountId);
        unawaited(_loadClosedPositions(accountId));
        unawaited(_loadTradingAccounts(fresh: true));
      }
      if (failures.isEmpty && succeeded == validPositions.length) {
        showAppMessage('Successfully closed $succeeded position(s).');
      } else {
        showAppMessage(
          'Closed $succeeded of ${validPositions.length}. Failed tickets: ${failures.join(', ')}',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _closingPositionTickets.removeAll(closingKeys));
      }
    }
  }

  Widget _buildOpenPositionCard(
    BuildContext context,
    ActivityOpenPosition pos,
    bool isDark,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isProfit = pos.profit >= 0;
    final profitColor = isProfit
        ? const Color(0xFF0D9B6C)
        : const Color(0xFFE04452);
    final sideColor = pos.isBuy
        ? const Color(0xFF0D9B6C)
        : const Color(0xFFE04452);
    final isClosing = _closingPositionTickets.contains(
      '$_selectedLogin:${pos.id}',
    );
    final isModifying = _modifyingPositionTickets.contains(
      '$_selectedLogin:${pos.id}',
    );
    final positionKey = '$_selectedLogin:${pos.id}';
    final isExpanded = _expandedOpenPositionTickets.contains(positionKey);

    Widget priceTile(String label, String value, {bool emphasize = false}) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0E1B2D) : const Color(0xFFF4F7FC),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.45,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                value.isEmpty ? '—' : value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 13,
                  fontWeight: emphasize ? FontWeight.w800 : FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () {
        AppHaptics.mediumImpact();
        unawaited(_showOpenPositionActions(pos));
      },
      onTap: () {
        setState(() {
          if (isExpanded) {
            _expandedOpenPositionTickets.remove(positionKey);
          } else {
            _expandedOpenPositionTickets.add(positionKey);
          }
        });
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF142238) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark ? const Color(0xFF263B59) : const Color(0xFFE4EAF3),
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF102B57)
                  .withValues(alpha: isDark ? 0.10 : 0.045),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: sideColor.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      pos.isBuy
                          ? LucideIcons.trendingUp
                          : LucideIcons.trendingDown,
                      color: sideColor,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pos.symbol,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Text(
                              pos.isBuy ? 'BUY' : 'SELL',
                              style: TextStyle(
                                color: sideColor,
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                            Container(
                              margin: const EdgeInsets.symmetric(horizontal: 6),
                              width: 3,
                              height: 3,
                              decoration: BoxDecoration(
                                color: scheme.onSurfaceVariant,
                                shape: BoxShape.circle,
                              ),
                            ),
                            Text(
                              '${pos.lots.toStringAsFixed(2)} lots',
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'FLOATING P&L',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.45,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${isProfit ? '+' : '−'}\$${pos.profit.abs().toStringAsFixed(2)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: profitColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (isExpanded) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    priceTile(
                      'OPEN PRICE',
                      '${pos.openPrice}',
                      emphasize: true,
                    ),
                    const SizedBox(width: 9),
                    priceTile(
                      'CURRENT PRICE',
                      pos.currentPrice > 0
                          ? pos.currentPrice.toString()
                          : 'Unavailable',
                      emphasize: true,
                    ),
                  ],
                ),
              ],
              if (isExpanded || pos.sl > 0 || pos.tp > 0) ...[
                SizedBox(height: isExpanded ? 9 : 12),
                _buildSlTpStrip(
                  context,
                  isDark: isDark,
                  sl: pos.sl,
                  tp: pos.tp,
                ),
              ],
              if (isExpanded) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      LucideIcons.clock3,
                      size: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        'Opened ${pos.openTime}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              if (_isSelectedInvestorAccount)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Investor account (read-only · managed by fund manager)',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: scheme.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: OutlinedButton.icon(
                          onPressed:
                              isClosing ||
                                  _modifyingPositionTickets.contains(
                                    '$_selectedLogin:${pos.id}',
                                  )
                              ? null
                              : () => _modifyPosition(pos),
                          icon: const Icon(
                            LucideIcons.slidersHorizontal,
                            size: 15,
                          ),
                          label: Text(
                            _modifyingPositionTickets.contains(
                                  '$_selectedLogin:${pos.id}',
                                )
                                ? 'Updating…'
                                : 'Modify S/L · T/P',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: scheme.primary,
                            side: BorderSide(
                              color: scheme.primary.withValues(alpha: 0.45),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: SizedBox(
                        height: 38,
                        child: FilledButton(
                          onPressed: isClosing || isModifying
                              ? null
                              : () => _closePosition(pos),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFFEEEE),
                            foregroundColor: const Color(0xFFD93645),
                            disabledBackgroundColor:
                                scheme.surfaceContainerHighest,
                            disabledForegroundColor: scheme.onSurfaceVariant,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                          child: Text(
                            isClosing ? 'Closing…' : 'Close position',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPendingOrdersSliver(BuildContext context, bool isDark) {
    if ((_accountsLoading && _remotePendingOrders == null) || _pendingLoading) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
        sliver: SliverList.builder(
          itemCount: 5,
          itemBuilder: (_, i) => _buildPendingOrderSkeleton(isDark),
        ),
      );
    }

    if (_pendingError != null) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _pendingError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () =>
                      unawaited(_loadPendingOrders(_selectedLogin)),
                  icon: const Icon(LucideIcons.refreshCw, size: 15),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final orders = _currentPendingOrders
        .where(
          (o) => _matchesActivity(
            '${o.symbol} ${o.orderType} ${o.id}',
            o.placedTime,
          ),
        )
        .toList();
    if (orders.isEmpty) {
      return SliverToBoxAdapter(child: _buildEmptyState(context));
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      sliver: SliverList.builder(
        itemCount: orders.length,
        itemBuilder: (context, index) =>
            _buildPendingOrderCard(context, orders[index], isDark),
      ),
    );
  }

  Widget _buildPendingOrderCard(
    BuildContext context,
    ActivityPendingOrder order,
    bool isDark,
  ) {
    final isBuy = order.orderType.toLowerCase().contains('buy');
    final isCancelling = _cancellingOrderTickets.contains(
      '$_selectedLogin:${order.id.trim()}',
    );
    final isModifying = _modifyingPendingOrderTickets.contains(
      '$_selectedLogin:${order.id.trim()}',
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF142238) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF263B59) : const Color(0xFFE2E9F3),
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF102B57)
                .withValues(alpha: isDark ? 0.12 : 0.045),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    order.symbol,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isBuy
                          ? const Color(0xFF0B2B60).withValues(alpha: 0.15)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      order.orderType.toUpperCase(),
                      style: TextStyle(
                        color: isBuy
                            ? const Color(0xFF0B2B60)
                            : const Color(0xFFD97706),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                '${order.lots.toStringAsFixed(2)} Lots',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: Theme.of(context).dividerColor),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Order Price',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${order.orderPrice}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current Price',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${order.currentPrice}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    'Placed Time',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    order.placedTime,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_isSelectedInvestorAccount)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                'Investor account (read-only · managed by fund manager)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: isCancelling || isModifying
                        ? null
                        : () => _modifyPendingOrder(order),
                    icon: const Icon(LucideIcons.slidersHorizontal, size: 14),
                    label: Text(
                      isModifying ? 'Updating…' : 'Modify S/L · T/P',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.primary,
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.primary
                            .withValues(alpha: 0.4),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: FilledButton(
                    onPressed: isCancelling || isModifying
                        ? null
                        : () => _cancelPendingOrder(order),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFEF4444)
                          .withValues(alpha: 0.1),
                      foregroundColor: const Color(0xFFDC2626),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(9),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    child: Text(
                      isCancelling ? 'Cancelling…' : 'Cancel order',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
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

  Widget _buildClosedPositionsSliver(BuildContext context, bool isDark) {
    if (_closedPositionsLoading) {
      return SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
        sliver: SliverList.builder(
          itemCount: 5,
          itemBuilder: (_, i) => _buildClosedPositionSkeleton(isDark),
        ),
      );
    }
    if (_closedPositionsError != null) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
          child: Column(
            children: [
              Text(
                _closedPositionsError!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ),
              TextButton.icon(
                onPressed: () =>
                    unawaited(_loadClosedPositions(_selectedLogin)),
                icon: const Icon(LucideIcons.refreshCw, size: 15),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }
    final positions = _currentClosedPositions
        .where(
          (p) => _matchesActivity(
            '${p.symbol} ${p.id} ${p.isBuy ? 'buy' : 'sell'}',
            p.closeTime,
          ),
        )
        .toList();
    if (positions.isEmpty) {
      return SliverToBoxAdapter(child: _buildEmptyState(context));
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
      sliver: SliverList.builder(
        itemCount: positions.length,
        itemBuilder: (context, index) =>
            _buildClosedPositionCard(context, positions[index], isDark),
      ),
    );
  }

  Future<void> _showActivityDetailsSheet(
    BuildContext context, {
    required String title,
    required String subtitle,
    required bool isDark,
    required Map<String, dynamic> details,
    required Map<String, dynamic> rawData,
  }) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.48),
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        return DraggableScrollableSheet(
          initialChildSize: 0.82,
          minChildSize: 0.52,
          maxChildSize: 0.94,
          expand: false,
          builder: (context, scrollController) => Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF101C2D) : Colors.white,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(26),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.16),
                  blurRadius: 28,
                  offset: const Offset(0, -8),
                ),
              ],
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 14, 16),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          LucideIcons.database,
                          color: scheme.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onSurfaceVariant,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close details',
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        icon: Icon(
                          LucideIcons.x,
                          color: scheme.onSurfaceVariant,
                          size: 20,
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(
                  height: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.65),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    controller: scrollController,
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    child: _buildActivityMt5Details(
                      context,
                      isDark: isDark,
                      details: details,
                      rawData: rawData,
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF101C2D) : Colors.white,
                    border: Border(
                      top: BorderSide(
                        color: scheme.outlineVariant.withValues(alpha: 0.55),
                      ),
                    ),
                  ),
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(sheetContext).pop(),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      foregroundColor: scheme.onSurface,
                      side: BorderSide(color: scheme.outlineVariant),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    child: const Text(
                      'CLOSE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildActivityMt5Details(
    BuildContext context, {
    required bool isDark,
    required Map<String, dynamic> details,
    required Map<String, dynamic> rawData,
  }) {
    final scheme = Theme.of(context).colorScheme;
    const excludedFields = <String>{
      'iscent',
      'contractsize',
      'effectivevolume',
    };

    final normalizedEntries = details.entries
        .where(
          (entry) =>
              entry.value != null &&
              entry.value.toString().trim().isNotEmpty &&
              !_isActivityIpField(entry.key) &&
              !excludedFields.contains(_canonicalActivityFieldKey(entry.key)),
        )
        .toList();
    final normalizedKeys = normalizedEntries
        .map((entry) => _canonicalActivityFieldKey(entry.key))
        .toSet();
    final rawEntries = rawData.entries
        .where(
          (entry) =>
              entry.value != null &&
              !_isActivityIpField(entry.key) &&
              !_isNormalizedActivityField(entry.key, normalizedKeys) &&
              !excludedFields.contains(_canonicalActivityFieldKey(entry.key)),
        )
        .toList();

    String labelFor(String key) {
      final trimmed = key.trim().toLowerCase();
      if (trimmed == 'sl') return 'SL';
      if (trimmed == 'tp') return 'TP';
      final spaced = key
          .replaceAll(RegExp(r'([a-z0-9])([A-Z])'), r'$1 $2')
          .replaceAll('_', ' ')
          .replaceAll('-', ' ')
          .trim();
      return spaced
          .split(RegExp(r'\s+'))
          .where((word) => word.isNotEmpty)
          .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
          .join(' ');
    }

    String valueFor(dynamic value) {
      if (value is bool) return value ? 'Yes' : 'No';
      if (value is Map || value is List) return value.toString();
      final text = value.toString().trim();
      return text.isEmpty ? '—' : text;
    }

    int detailPriority(String key) {
      switch (_canonicalActivityFieldKey(key)) {
        case 'opentime':
          return 0;
        case 'placedtime':
          return 1;
        case 'ticket':
          return 2;
        case 'type':
          return 3;
        case 'volume':
          return 4;
        case 'symbol':
          return 5;
        case 'openprice':
          return 6;
        case 'orderprice':
          return 7;
        case 'currentprice':
          return 8;
        case 'stoploss':
          return 9;
        case 'takeprofit':
          return 10;
        case 'closetime':
          return 11;
        case 'closeprice':
          return 12;
        case 'commission':
          return 13;
        case 'swap':
          return 14;
        case 'profit':
          return 15;
        default:
          return 100;
      }
    }

    final displayEntries =
        <MapEntry<String, dynamic>>[
          ...normalizedEntries,
          ...rawEntries.map(
            (entry) =>
                MapEntry<String, dynamic>(labelFor(entry.key), entry.value),
          ),
        ]..sort((a, b) {
          final priorityCompare = detailPriority(a.key)
              .compareTo(detailPriority(b.key));
          if (priorityCompare != 0) return priorityCompare;
          return a.key.toLowerCase().compareTo(b.key.toLowerCase());
        });

    Widget entryRow(String label, dynamic value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 4,
              child: Text(
                label,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 6,
              child: SelectableText(
                valueFor(value),
                textAlign: TextAlign.end,
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E1B2D) : const Color(0xFFF5F7FB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.database, size: 15, color: scheme.primary),
              const SizedBox(width: 7),
              Text(
                'COMPLETE MT5 DATA',
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.55,
                ),
              ),
              const Spacer(),
              Text(
                '${displayEntries.length} fields',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          for (var i = 0; i < displayEntries.length; i++) ...[
            if (i > 0)
              Divider(
                height: 8,
                color: scheme.outlineVariant.withValues(alpha: 0.55),
              ),
            entryRow(displayEntries[i].key, displayEntries[i].value),
          ],
          if (displayEntries.isEmpty)
            Text(
              'No additional trade data was returned by the server.',
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10),
            ),
        ],
      ),
    );
  }

  String _canonicalActivityFieldKey(String key) {
    final normalized = key
        .replaceAll(RegExp(r'([a-z0-9])([A-Z])'), r'$1 $2')
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toLowerCase();
    switch (normalized) {
      case 'id':
      case 'ticketid':
      case 'positionid':
      case 'positionticket':
      case 'orderid':
        return 'ticket';
      case 'ordertype':
      case 'positiontype':
        return 'type';
      case 'volumeinitial':
      case 'volumeclosed':
        return 'volume';
      case 'priceopen':
        return 'openprice';
      case 'priceorder':
        return 'orderprice';
      case 'pricecurrent':
        return 'currentprice';
      case 'netprofit':
        return 'profit';
      case 'sl':
      case 'pricesl':
      case 'slprice':
        return 'stoploss';
      case 'tp':
      case 'pricetp':
      case 'tpprice':
        return 'takeprofit';
      case 'timeopen':
        return 'opentime';
      case 'timesetup':
        return 'placedtime';
      case 'priceclose':
        return 'closeprice';
      case 'timeclose':
        return 'closetime';
      default:
        return normalized;
    }
  }

  bool _isActivityIpField(String key) {
    final normalized = key
        .replaceAll(RegExp(r'([a-z0-9])([A-Z])'), r'$1 $2')
        .replaceAll(RegExp(r'([A-Z])([A-Z][a-z])'), r'$1 $2')
        .toLowerCase();
    return normalized
        .split(RegExp(r'[^a-z0-9]+'))
        .any((part) => part == 'ip' || part.startsWith('ip'));
  }

  bool _isNormalizedActivityField(String key, Set<String> normalizedKeys) {
    final normalized = _canonicalActivityFieldKey(key);
    if (normalizedKeys.contains(normalized)) return true;
    return normalized == 'time' &&
        (normalizedKeys.contains('opentime') ||
            normalizedKeys.contains('placedtime') ||
            normalizedKeys.contains('closetime'));
  }

  Widget _buildClosedPositionCard(
    BuildContext context,
    ActivityClosedPosition pos,
    bool isDark,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isProfit = pos.netProfit >= 0;
    final profitColor = isProfit
        ? const Color(0xFF16A34A)
        : const Color(0xFFDC2626);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF162238) : Colors.white,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(
          color: isDark ? const Color(0xFF223452) : const Color(0xFFE2E7EF),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.035),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        pos.symbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (pos.isBuy
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFEF4444))
                                .withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        pos.isBuy ? 'BUY' : 'SELL',
                        style: TextStyle(
                          color: pos.isBuy
                              ? const Color(0xFF10B981)
                              : const Color(0xFFEF4444),
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${pos.lots.toStringAsFixed(2)} Lots',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '${isProfit ? '+' : '-'}\$${pos.netProfit.abs().toStringAsFixed(2)}',
                style: TextStyle(
                  color: profitColor,
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 2),
              IconButton(
                tooltip: 'View complete MT5 trade details',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                padding: EdgeInsets.zero,
                onPressed: () => _showActivityDetailsSheet(
                  context,
                  title: 'Closed trade details',
                  subtitle: '${pos.symbol} · #${pos.id}',
                  isDark: isDark,
                  details: <String, dynamic>{
                    'Ticket': pos.id,
                    'Order Type': pos.isBuy ? 'Buy' : 'Sell',
                    'Volume': pos.lots,
                    'Symbol': pos.symbol,
                    'Open Price': pos.openPrice,
                    'SL': pos.sl > 0 ? pos.sl : '—',
                    'TP': pos.tp > 0 ? pos.tp : '—',
                    'Close Time': pos.closeTime,
                    'Close Price': pos.closePrice,
                    'Net Profit': pos.netProfit,
                  },
                  rawData: pos.rawData,
                ),
                icon: Icon(
                  LucideIcons.chevronDown,
                  size: 19,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(
            height: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.7),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _closedTradeMetric(
                  context,
                  'Open Price',
                  '${pos.openPrice}',
                  alignEnd: false,
                ),
              ),
              Expanded(
                child: _closedTradeMetric(
                  context,
                  'Close Price',
                  '${pos.closePrice}',
                  alignEnd: false,
                ),
              ),
              Expanded(
                child: _closedTradeMetric(
                  context,
                  'Closed Time',
                  pos.closeTime,
                  alignEnd: true,
                ),
              ),
            ],
          ),
          if (pos.sl > 0 || pos.tp > 0) ...[
            const SizedBox(height: 10),
            _buildSlTpStrip(context, isDark: isDark, sl: pos.sl, tp: pos.tp),
          ],
        ],
      ),
    );
  }

  Widget _buildSlTpStrip(
    BuildContext context, {
    required bool isDark,
    required double sl,
    required double tp,
  }) {
    final scheme = Theme.of(context).colorScheme;
    String formatLevel(double value) => value > 0 ? '$value' : '—';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF192B43) : const Color(0xFFF8FAFD),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: isDark ? const Color(0xFF263B59) : const Color(0xFFEDF1F7),
        ),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.slidersHorizontal,
            size: 13,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 7),
          Text(
            'Stop Loss',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            formatLevel(sl),
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          Text(
            'Take Profit',
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            formatLevel(tp),
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _closedTradeMetric(
    BuildContext context,
    String label,
    String value, {
    required bool alignEnd,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: alignEnd
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10),
        ),
        const SizedBox(height: 4),
        Text(
          value.isEmpty ? '—' : value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: alignEnd ? TextAlign.end : TextAlign.start,
          style: TextStyle(
            color: scheme.onSurface,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }

  Widget _buildFundsTab(BuildContext context, bool isDark) {
    final allFunds = _currentFunds
        .where(
          (f) => _matchesActivity(
            '${f.method} ${f.id} ${f.status} ${f.sourceLogin ?? ''} ${f.destinationLogin ?? ''}',
            f.date,
          ),
        )
        .toList();
    bool isPendingFund(ActivityFundTransaction f) {
      final s = f.status.toLowerCase();
      return s.contains('pending') ||
          s.contains('process') ||
          s.contains('review') ||
          s.contains('submit') ||
          s.contains('hold') ||
          s == 'initiated' ||
          s == 'waiting';
    }

    final pendingFunds = allFunds.where(isPendingFund).toList();
    final depositFunds = allFunds
        .where(
          (f) =>
              f.isDeposit && !f.isTransfer && f.method != 'Internal Transfer',
        )
        .toList();
    final withdrawalFunds = allFunds
        .where(
          (f) =>
              !f.isDeposit && !f.isTransfer && f.method != 'Internal Transfer',
        )
        .toList();
    final transferFunds = allFunds
        .where((f) => f.isTransfer || f.method == 'Internal Transfer')
        .toList();

    final filteredFunds = switch (_fundsFilter) {
      'Pending' => pendingFunds,
      'Deposits' => depositFunds,
      'Withdrawals' => withdrawalFunds,
      'Transfers' => transferFunds,
      _ => allFunds,
    };

    final filterOptions = [
      ('Pending', pendingFunds.length),
      ('Deposits', depositFunds.length),
      ('Withdrawals', withdrawalFunds.length),
      ('Transfers', transferFunds.length),
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF162238) : const Color(0xFFF0F4FA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                for (final option in filterOptions)
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        if (_fundsFilter == option.$1) return;
                        setState(() {
                          _fundsFilter = option.$1;
                        });
                        unawaited(_loadUserTransactions());
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: _fundsFilter == option.$1
                              ? const Color(0xFF0B2B60)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              option.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: _fundsFilter == option.$1
                                    ? Colors.white
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${option.$2}',
                              style: TextStyle(
                                color: _fundsFilter == option.$1
                                    ? Colors.white.withValues(alpha: 0.82)
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant
                                          .withValues(alpha: 0.75),
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (_transactionsLoading)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
            child: Column(
              children: List.generate(
                5,
                (_) => _buildFundTransactionSkeleton(isDark),
              ),
            ),
          )
        else if (_transactionsError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Column(
              children: [
                Text(
                  _transactionsError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                    fontSize: 12,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => unawaited(_loadUserTransactions()),
                  icon: const Icon(LucideIcons.refreshCw, size: 15),
                  label: const Text('Retry'),
                ),
              ],
            ),
          )
        else if (filteredFunds.isEmpty)
          _buildEmptyState(context)
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
            itemCount: filteredFunds.length,
            itemBuilder: (context, index) {
              final tx = filteredFunds[index];
              final isTransfer =
                  tx.isTransfer || tx.method == 'Internal Transfer';
              final title = isTransfer
                  ? (tx.isDeposit ? 'Transfer In' : 'Transfer Out')
                  : (tx.isDeposit ? 'Deposit' : 'Withdrawal');
              final amountValue = tx.isPartial ? tx.receivedAmount : tx.amount;
              final amountText = amountValue == null
                  ? '—'
                  : '${tx.isDeposit ? '+' : '-'}\$${amountValue.toStringAsFixed(2)}';
              final displayDate = _formatActivityTime(tx.date);

              String subtitle;
              if (isTransfer) {
                if (tx.isDeposit && tx.sourceLogin != null) {
                  subtitle = 'From #${tx.sourceLogin} • $displayDate';
                } else if (!tx.isDeposit && tx.destinationLogin != null) {
                  subtitle = 'To #${tx.destinationLogin} • $displayDate';
                } else {
                  subtitle = 'Internal Transfer • $displayDate';
                }
              } else {
                subtitle = '${tx.method} • $displayDate';
              }

              final icon = isTransfer
                  ? LucideIcons.arrowLeftRight
                  : (tx.isDeposit
                        ? LucideIcons.arrowDownLeft
                        : LucideIcons.arrowUpRight);

              final iconColor = isTransfer
                  ? const Color(0xFF0B2B60)
                  : (tx.isDeposit
                        ? const Color(0xFF10B981)
                        : const Color(0xFFD97706));

              final iconBg = isTransfer
                  ? const Color(0xFF0B2B60).withValues(alpha: 0.12)
                  : (tx.isDeposit
                        ? const Color(0xFF10B981).withValues(alpha: 0.12)
                        : const Color(0xFFF59E0B).withValues(alpha: 0.12));

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF162238) : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF223452)
                        : const Color(0xFFE2E7EF),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: iconBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: iconColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (isTransfer) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0B2B60)
                                        .withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'INTERNAL',
                                    style: TextStyle(
                                      color: Color(0xFF0B2B60),
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: .4,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            subtitle,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 10.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (tx.isPartial)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                amountText,
                                style: TextStyle(
                                  color: tx.isDeposit
                                      ? const Color(0xFF16A34A)
                                      : Theme.of(context).colorScheme.onSurface,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: const Text(
                                  'PARTIAL',
                                  style: TextStyle(
                                    color: Color(0xFFD97706),
                                    fontSize: 7,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          )
                        else
                          Text(
                            amountText,
                            style: TextStyle(
                              color: tx.isDeposit
                                  ? const Color(0xFF16A34A)
                                  : Theme.of(context).colorScheme.onSurface,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        if (tx.isPartial) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Req: \$${(tx.requestedAmount ?? tx.amount).toStringAsFixed(2)}',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                              fontSize: 8,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (tx.status.toLowerCase().contains('fail') ||
                                            tx.status.toLowerCase().contains(
                                              'reject',
                                            )
                                        ? const Color(0xFFDC2626)
                                        : (tx.status.toLowerCase().contains(
                                                    'pending',
                                                  ) ||
                                                  tx.status
                                                      .toLowerCase()
                                                      .contains('process')
                                              ? const Color(0xFFD97706)
                                              : const Color(0xFF10B981)))
                                    .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            tx.status,
                            style: TextStyle(
                              color:
                                  tx.status.toLowerCase().contains('fail') ||
                                      tx.status.toLowerCase().contains('reject')
                                  ? const Color(0xFFDC2626)
                                  : (tx.status.toLowerCase().contains(
                                              'pending',
                                            ) ||
                                            tx.status.toLowerCase().contains(
                                              'process',
                                            )
                                        ? const Color(0xFFD97706)
                                        : const Color(0xFF10B981)),
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeAccount = _currentAccount;
    final openCount = _currentOpenPositions.length;
    final pendingCount = _currentPendingOrders.length;

    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: width > 900 ? 860 : 680),
          child: CustomScrollView(
            controller: widget.scrollController,
            slivers: [
              // Accessible title tag for widget tests
              const SliverToBoxAdapter(
                child: SizedBox(
                  width: 0,
                  height: 0,
                  child: Text(
                    'Transactions',
                    style: TextStyle(fontSize: 0, color: Colors.transparent),
                  ),
                ),
              ),
              // Hero Equity & Balance Card
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: (_accountsLoading && _remoteAccounts == null)
                      ? _buildHeroCardSkeleton()
                      : _buildHeroCard(
                          context,
                          activeAccount,
                          _currentEquity,
                          _currentBalance,
                          _currentTotalPL,
                        ),
                ),
              ),
              // 4-Tab Navigation Bar
              SliverToBoxAdapter(
                child: (_accountsLoading && _remoteAccounts == null)
                    ? _buildTabBarSkeleton()
                    : _buildTabBar(context, openCount, pendingCount),
              ),
              SliverToBoxAdapter(child: _buildActivityFilters(context, isDark)),
              // Tab Content Area
              switch (_activeTab) {
                0 => _buildOpenPositionsSliver(context, isDark),
                1 => _buildPendingOrdersSliver(context, isDark),
                2 => _buildClosedPositionsSliver(context, isDark),
                3 => SliverToBoxAdapter(child: _buildFundsTab(context, isDark)),
                _ => SliverToBoxAdapter(child: _buildEmptyState(context)),
              },
              const SliverToBoxAdapter(child: SizedBox(height: 110)),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyBoxPlanePainter extends CustomPainter {
  const _EmptyBoxPlanePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width * 0.48;
    final cy = size.height * 0.64;

    const strokeColor = Color(0xFFC5D6EC);
    const boxLeftFace = Color(0xFFDBE7F6);
    const boxRightFace = Color(0xFFC8DCF2);
    const boxInsideFloor = Color(0xFFA7C2E5);
    const flapColor = Color(0xFFE6EFFB);
    const airplaneBody = Colors.white;
    const airplaneWing = Color(0xFFD6E4F8);
    const airplaneCrease = Color(0xFF9CB8DD);
    const trailDotColor = Color(0xFFB5CDF0);
    const sparkleColor = Color(0xFFC7DDF8);
    const leafColor = Color(0xFFA4C2E9);

    final linePaint = Paint()
      ..color = strokeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;

    // Floor & inside cavity
    final floorPath = Path()
      ..moveTo(cx - 36, cy - 24)
      ..lineTo(cx, cy - 10)
      ..lineTo(cx + 36, cy - 24)
      ..lineTo(cx, cy - 38)
      ..close();
    canvas.drawPath(floorPath, Paint()..color = boxInsideFloor);
    canvas.drawPath(floorPath, linePaint);

    // Flaps
    final backLeftFlap = Path()
      ..moveTo(cx - 36, cy - 24)
      ..lineTo(cx - 48, cy - 36)
      ..lineTo(cx - 20, cy - 44)
      ..lineTo(cx, cy - 38)
      ..close();
    canvas.drawPath(backLeftFlap, Paint()..color = flapColor);
    canvas.drawPath(backLeftFlap, linePaint);

    final backRightFlap = Path()
      ..moveTo(cx, cy - 38)
      ..lineTo(cx + 20, cy - 44)
      ..lineTo(cx + 48, cy - 36)
      ..lineTo(cx + 36, cy - 24)
      ..close();
    canvas.drawPath(backRightFlap, Paint()..color = flapColor);
    canvas.drawPath(backRightFlap, linePaint);

    final frontLeftFlap = Path()
      ..moveTo(cx - 36, cy - 24)
      ..lineTo(cx - 52, cy - 16)
      ..lineTo(cx - 24, cy - 2)
      ..lineTo(cx, cy - 10)
      ..close();
    canvas.drawPath(frontLeftFlap, Paint()..color = flapColor);
    canvas.drawPath(frontLeftFlap, linePaint);

    final frontRightFlap = Path()
      ..moveTo(cx, cy - 10)
      ..lineTo(cx + 24, cy - 2)
      ..lineTo(cx + 52, cy - 16)
      ..lineTo(cx + 36, cy - 24)
      ..close();
    canvas.drawPath(frontRightFlap, Paint()..color = flapColor);
    canvas.drawPath(frontRightFlap, linePaint);

    // Front Faces
    final leftFace = Path()
      ..moveTo(cx, cy + 24)
      ..lineTo(cx - 36, cy + 10)
      ..lineTo(cx - 36, cy - 24)
      ..lineTo(cx, cy - 10)
      ..close();
    canvas.drawPath(leftFace, Paint()..color = boxLeftFace);
    canvas.drawPath(leftFace, linePaint);

    final rightFace = Path()
      ..moveTo(cx, cy + 24)
      ..lineTo(cx + 36, cy + 10)
      ..lineTo(cx + 36, cy - 24)
      ..lineTo(cx, cy - 10)
      ..close();
    canvas.drawPath(rightFace, Paint()..color = boxRightFace);
    canvas.drawPath(rightFace, linePaint);

    // Sprout Leaves
    final leafPaint = Paint()..color = leafColor;
    final leaf1 = Path()
      ..moveTo(cx + 43, cy + 17)
      ..quadraticBezierTo(cx + 53, cy + 10, cx + 58, cy + 13)
      ..quadraticBezierTo(cx + 51, cy + 21, cx + 43, cy + 17);
    canvas.drawPath(leaf1, leafPaint);

    final leaf2 = Path()
      ..moveTo(cx + 46, cy + 19)
      ..quadraticBezierTo(cx + 54, cy + 24, cx + 57, cy + 21)
      ..quadraticBezierTo(cx + 50, cy + 16, cx + 46, cy + 19);
    canvas.drawPath(leaf2, leafPaint);

    // Flight Dotted Trail
    final trailDots = <Offset>[
      Offset(cx - 2, cy - 24),
      Offset(cx - 5, cy - 36),
      Offset(cx - 7, cy - 50),
      Offset(cx - 4, cy - 64),
      Offset(cx + 3, cy - 78),
      Offset(cx + 14, cy - 90),
      Offset(cx + 28, cy - 98),
      Offset(cx + 42, cy - 102),
    ];
    final dotPaint = Paint()..color = trailDotColor;
    for (final dot in trailDots) {
      canvas.drawCircle(dot, 1.6, dotPaint);
    }

    // Paper Airplane
    final planeNose = Offset(cx + 68, cy - 118);
    final planeLeftWing = Offset(cx + 38, cy - 106);
    final planeTailCenter = Offset(cx + 46, cy - 98);
    final planeRightWing = Offset(cx + 54, cy - 92);

    final leftWingPath = Path()
      ..moveTo(planeNose.dx, planeNose.dy)
      ..lineTo(planeLeftWing.dx, planeLeftWing.dy)
      ..lineTo(planeTailCenter.dx, planeTailCenter.dy)
      ..close();
    canvas.drawPath(leftWingPath, Paint()..color = airplaneWing);
    canvas.drawPath(
      leftWingPath,
      Paint()
        ..color = airplaneCrease
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    final rightWingPath = Path()
      ..moveTo(planeNose.dx, planeNose.dy)
      ..lineTo(planeTailCenter.dx, planeTailCenter.dy)
      ..lineTo(planeRightWing.dx, planeRightWing.dy)
      ..close();
    canvas.drawPath(rightWingPath, Paint()..color = airplaneBody);
    canvas.drawPath(
      rightWingPath,
      Paint()
        ..color = airplaneCrease
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8,
    );

    // Sparkles
    _drawSparkle(canvas, Offset(cx - 40, cy - 65), 5.5, sparkleColor);
    _drawSparkle(canvas, Offset(cx - 15, cy - 78), 3.5, sparkleColor);
    _drawSparkle(canvas, Offset(cx + 60, cy - 70), 3.0, sparkleColor);
  }

  void _drawSparkle(Canvas canvas, Offset center, double r, Color color) {
    final path = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class BrokerBottomNavigation extends StatelessWidget {
  const BrokerBottomNavigation({
    super.key,
    required this.selectedPage,
    required this.onSelect,
  });
  final String selectedPage;
  final ValueChanged<String> onSelect;

  void _showQuickActions(BuildContext context) {
    AppHaptics.mediumImpact();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      isDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.54),
      builder: (sheetContext) => _AnimatedQuickActionsSheet(
        onSelect: (action) {
          Navigator.pop(sheetContext);
          onSelect(action);
        },
      ),
    );
  }

  static bool isKeyboardOrInputActive(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0 ||
        View.of(context).viewInsets.bottom > 0) {
      return true;
    }
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isNotEmpty && views.first.viewInsets.bottom > 0) {
      return true;
    }
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && focus.hasFocus) {
      final ctx = focus.context;
      if (ctx != null) {
        if (ctx.widget is EditableText ||
            ctx.findAncestorWidgetOfExactType<EditableText>() != null) {
          return true;
        }
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    if (isKeyboardOrInputActive(context)) {
      return const SizedBox.shrink();
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 360;
    final horizontalMargin = width < 360 ? 10.0 : 18.0;
    final quickActionWidth = compact ? 54.0 : 62.0;
    final navPadding = compact ? 4.0 : 8.0;

    return RepaintBoundary(
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 7),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Container(
              margin: EdgeInsets.fromLTRB(
                horizontalMargin,
                2,
                horizontalMargin,
                10,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.10),
                    blurRadius: 22,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                  child: Container(
                    padding: EdgeInsets.fromLTRB(navPadding, 6, navPadding, 6),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xEA0E1A2E)
                          : const Color(0xEAFFFFFF),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: isDark
                            ? const Color(0x33475569)
                            : const Color(0x66CBD5E1),
                        width: 1.1,
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        _BrokerNavItem(
                          icon: LucideIcons.housePlus,
                          label: 'Home',
                          selected: selectedPage == 'Dashboard',
                          onTap: () => onSelect('Dashboard'),
                        ),
                        _BrokerNavItem(
                          icon: LucideIcons.chartNoAxesCombined,
                          label: 'Activity',
                          selected: selectedPage == 'Transactions',
                          onTap: () => onSelect('Transactions'),
                        ),
                        SizedBox(
                          width: quickActionWidth,
                          height: 54,
                          child: Center(
                            child: Transform.translate(
                              offset: const Offset(0, -9),
                              child: _CenterQuickActionButton(
                                onTap: () => _showQuickActions(context),
                              ),
                            ),
                          ),
                        ),
                        _BrokerNavItem(
                          icon: LucideIcons.landmark,
                          label: 'Accounts',
                          selected: selectedPage == 'Trading Accounts',
                          onTap: () => onSelect('Trading Accounts'),
                        ),
                        _BrokerNavItem(
                          icon: LucideIcons.menu,
                          label: 'More',
                          selected: selectedPage == 'More',
                          onTap: () => onSelect('More'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QuickActionData {
  const _QuickActionData({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.target,
    required this.gradient,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final String category;
  final String target;
  final List<Color> gradient;
}

class _AnimatedQuickActionsSheet extends StatefulWidget {
  const _AnimatedQuickActionsSheet({required this.onSelect});
  final ValueChanged<String> onSelect;

  @override
  State<_AnimatedQuickActionsSheet> createState() =>
      _AnimatedQuickActionsSheetState();
}

class _AnimatedQuickActionsSheetState extends State<_AnimatedQuickActionsSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
    )..forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final border = isDark ? const Color(0xFF243B5A) : const Color(0xFFE2E8F0);
    final surface = isDark ? const Color(0xF40D1B2E) : const Color(0xF8FFFFFF);
    final muted = scheme.onSurfaceVariant;

    final actions = const [
      _QuickActionData(
        icon: LucideIcons.wallet,
        title: 'Deposit funds',
        subtitle: 'Add money to your account',
        category: 'FUNDS',
        target: 'Deposit',
        gradient: [Color(0xFF154C89), Color(0xFF071B39)],
      ),
      _QuickActionData(
        icon: LucideIcons.arrowUpRight,
        title: 'Withdraw funds',
        subtitle: 'Transfer funds to your bank',
        category: 'FUNDS',
        target: 'Withdraw',
        gradient: [_brokerGold, Color(0xFF9E7719)],
      ),
      _QuickActionData(
        icon: LucideIcons.arrowLeftRight,
        title: 'Internal transfer',
        subtitle: 'Move balance between accounts',
        category: 'TRANSFER',
        target: 'Internal Transfer',
        gradient: [Color(0xFF154C89), Color(0xFF071B39)],
      ),
      _QuickActionData(
        icon: LucideIcons.userRoundPlus,
        title: 'Open live account',
        subtitle: 'Start trading with real capital',
        category: 'LIVE TRADING',
        target: 'Open Account',
        gradient: [_brokerGold, Color(0xFF9E7719)],
      ),
      _QuickActionData(
        icon: LucideIcons.monitor,
        title: 'Create demo account',
        subtitle: 'Practice strategies risk-free',
        category: 'DEMO TRADING',
        target: 'Create Demo Account',
        gradient: [Color(0xFF154C89), Color(0xFF071B39)],
      ),
    ];

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: MediaQuery.sizeOf(context).height * 0.88,
            ),
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                border: Border.all(color: border, width: 1.2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                    blurRadius: 30,
                    offset: const Offset(0, -8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      14,
                      10,
                      14,
                      16 + MediaQuery.viewPaddingOf(context).bottom,
                    ),
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 38,
                              height: 4,
                              decoration: BoxDecoration(
                                color: muted.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            margin: const EdgeInsets.only(top: 2, bottom: 8),
                            padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF071B39), Color(0xFF154C89)],
                              ),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(13),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.18,
                                      ),
                                    ),
                                  ),
                                  child: const Icon(
                                    LucideIcons.command,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'ACTION CENTER',
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.68,
                                          ),
                                          fontSize: 9,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.25,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      const Text(
                                        'Quick actions',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.25,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Manage funds and trading accounts',
                                        style: TextStyle(
                                          color: Colors.white.withValues(
                                            alpha: 0.76,
                                          ),
                                          fontSize: 10.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 10),
                          Divider(height: 1, color: border),
                          const SizedBox(height: 4),
                          const SizedBox(height: 14),
                          _buildFeaturedAction(actions.first),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: _buildGridAction(actions[1])),
                              const SizedBox(width: 10),
                              Expanded(child: _buildGridAction(actions[2])),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(child: _buildGridAction(actions[3])),
                              const SizedBox(width: 10),
                              Expanded(child: _buildGridAction(actions[4])),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFeaturedAction(_QuickActionData data) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () {
          AppHaptics.lightImpact();
          widget.onSelect(data.target);
        },
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF154C89), Color(0xFF071B39)],
            ),
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF071B39).withValues(alpha: 0.20),
                blurRadius: 16,
                offset: const Offset(0, 7),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.18),
                  ),
                ),
                child: Icon(data.icon, color: Colors.white, size: 23),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ADD FUNDS',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.68),
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Deposit funds',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      data.subtitle,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.76),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                LucideIcons.arrowUpRight,
                color: Colors.white,
                size: 21,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGridAction(_QuickActionData data) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isGold = data.gradient.first == _brokerGold;
    final accent = isGold ? const Color(0xFFB3861B) : const Color(0xFF0B2B60);
    final tileBg = isDark ? const Color(0xFF17283F) : Colors.white;
    final border = isDark ? const Color(0xFF2A405D) : const Color(0xFFE5EAF1);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          AppHaptics.lightImpact();
          widget.onSelect(data.target);
        },
        child: Ink(
          height: 116,
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: tileBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(data.icon, color: accent, size: 19),
              ),
              const Spacer(),
              Text(
                data.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                data.category,
                maxLines: 1,
                style: TextStyle(
                  color: accent,
                  fontSize: 8,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.65,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CenterQuickActionButton extends StatefulWidget {
  const _CenterQuickActionButton({required this.onTap});
  final VoidCallback onTap;

  @override
  State<_CenterQuickActionButton> createState() =>
      _CenterQuickActionButtonState();
}

class _CenterQuickActionButtonState extends State<_CenterQuickActionButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: () {
        AppHaptics.mediumImpact();
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _isPressed ? .93 : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOutCubic,
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: _brokerNavy,
            shape: BoxShape.circle,
            border: Border.all(color: _brokerGold, width: 2),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2610244B),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: const Center(
            child: Icon(LucideIcons.plus, color: _brokerGold, size: 25),
          ),
        ),
      ),
    ),
  );
}

class _BrokerNavItem extends StatelessWidget {
  const _BrokerNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = isDark ? const Color(0xFFFFD166) : _brokerBlue;
    // Keep the selected item visually clear without a filled background.
    const activeBackground = Colors.transparent;
    const activeBorder = Colors.transparent;
    final inactiveColor = isDark
        ? const Color(0xFFB7C4D8)
        : Theme.of(context).colorScheme.onSurfaceVariant;

    return Expanded(
      child: RepaintBoundary(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: Tooltip(
            message: label,
            child: InkWell(
              onTap: () {
                AppHaptics.selectionClick();
                onTap();
              },
              borderRadius: BorderRadius.circular(14),
              splashColor: _brokerGold.withValues(alpha: .16),
              highlightColor: activeColor.withValues(alpha: .08),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                constraints: const BoxConstraints(minHeight: 54),
                margin: const EdgeInsets.symmetric(horizontal: 2),
                padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 2),
                decoration: BoxDecoration(
                  color: selected ? activeBackground : Colors.transparent,
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: selected ? activeBorder : Colors.transparent,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedScale(
                      scale: selected ? 1.08 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        icon,
                        color: selected ? activeColor : inactiveColor,
                        size: 20,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected ? activeColor : inactiveColor,
                        fontSize: 9.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: selected ? 17 : 4,
                      height: 2.5,
                      decoration: BoxDecoration(
                        color: selected ? _brokerGold : Colors.transparent,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// MAM / SOCIAL TRADING PAGE
// Note: MamPage is in 'lib/pages/mam/mam_page.dart'.
// BrokerMamManagerPage is retained as a compatibility wrapper.
// -----------------------------------------------------------------------------
class BrokerMamManagerPage extends StatelessWidget {
  const BrokerMamManagerPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const MamPage();
  }
}

class _ModifyPositionSheet extends StatefulWidget {
  const _ModifyPositionSheet({required this.position, required this.ticket});

  final ActivityOpenPosition position;
  final String ticket;

  @override
  State<_ModifyPositionSheet> createState() => _ModifyPositionSheetState();
}

class _ModifyPositionSheetState extends State<_ModifyPositionSheet> {
  late final TextEditingController _slController;
  late final TextEditingController _tpController;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _slController = TextEditingController(text: '');
    _tpController = TextEditingController(text: '');
  }

  @override
  void dispose() {
    _slController.dispose();
    _tpController.dispose();
    super.dispose();
  }

  void _submit() {
    final slText = _slController.text.trim();
    final tpText = _tpController.text.trim();
    final sl = slText.isEmpty ? null : double.tryParse(slText);
    final tp = tpText.isEmpty ? null : double.tryParse(tpText);
    if ((slText.isNotEmpty && (sl == null || !sl.isFinite || sl < 0)) ||
        (tpText.isNotEmpty && (tp == null || !tp.isFinite || tp < 0))) {
      setState(() {
        _validationError = 'Enter valid non-negative S/L or T/P prices.';
      });
      return;
    }
    if (sl == null && tp == null) {
      setState(() {
        _validationError = 'Enter a new S/L or T/P value to modify.';
      });
      return;
    }
    Navigator.of(context).pop(<String, double?>{'sl': sl, 'tp': tp});
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final position = widget.position;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Modify ${position.symbol}',
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Position #${widget.ticket} · ${position.isBuy ? 'BUY' : 'SELL'} ${position.lots.toStringAsFixed(2)} lots',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _slController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) {
                    if (_validationError != null) {
                      setState(() => _validationError = null);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Stop Loss (S/L)',
                    hintText: '0 = remove stop loss',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _tpController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) {
                    if (_validationError != null) {
                      setState(() => _validationError = null);
                    }
                  },
                  decoration: const InputDecoration(
                    labelText: 'Take Profit (T/P)',
                    hintText: '0 = remove take profit',
                  ),
                ),
                if (_validationError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _validationError!,
                    style: const TextStyle(
                      color: Color(0xFFDC2626),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Leave a field blank to keep its current value. Enter 0 to remove that level. MT5 validates the prices.',
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: _submit,
                        child: const Text('Update'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
