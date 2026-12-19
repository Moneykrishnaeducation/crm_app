import 'dart:async';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app_notifications.dart';
import '../services/auth_api.dart';
import '../services/market_favorites.dart';

import '../services/flutter_app_websocket_service.dart';
import 'mt5_chart_indicators.dart';

class ChartCandle {
  const ChartCandle({
    required this.time,
    required this.open,
    required this.high,
    required this.low,
    required this.close,
    this.volume = 0,
  });

  final int time;
  final double open;
  final double high;
  final double low;
  final double close;
  final int volume;

  factory ChartCandle.fromJson(Map<String, dynamic> json) => ChartCandle(
    time: (json['time'] as num).toInt(),
    open: (json['open'] as num).toDouble(),
    high: (json['high'] as num).toDouble(),
    low: (json['low'] as num).toDouble(),
    close: (json['close'] as num).toDouble(),
    volume: (json['tick_volume'] as num?)?.toInt() ?? 0,
  );
}

class _ChartPendingOrderPreview {
  const _ChartPendingOrderPreview({
    required this.orderType,
    required this.label,
    required this.volume,
    required this.price,
    this.triggerPrice,
    this.sl,
    this.tp,
    required this.isBuy,
  });

  final String orderType;
  final String label;
  final double volume;
  final double price;
  final double? triggerPrice;
  final double? sl;
  final double? tp;
  final bool isBuy;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _ChartPendingOrderPreview &&
          other.orderType == orderType &&
          other.label == label &&
          other.volume == volume &&
          other.price == price &&
          other.triggerPrice == triggerPrice &&
          other.sl == sl &&
          other.tp == tp &&
          other.isBuy == isBuy;

  @override
  int get hashCode => Object.hash(orderType, label, volume, price, triggerPrice, sl, tp, isBuy);
}

class MarketChartSymbolPickerController {
  VoidCallback? _open;
  final ValueNotifier<String> symbolNotifier = ValueNotifier<String>('');

  void open() => _open?.call();
  void symbolChanged(String symbol) => symbolNotifier.value = symbol;
}

class MarketChartPage extends StatefulWidget {
  const MarketChartPage({
    super.key,
    required this.symbol,
    required this.accountLogin,
    this.isInvestorAccount = false,
    this.onBack,
    this.symbolPickerController,
  });

  final String symbol;
  final String accountLogin;
  final bool isInvestorAccount;
  final VoidCallback? onBack;
  final MarketChartSymbolPickerController? symbolPickerController;

  @override
  State<MarketChartPage> createState() => _MarketChartPageState();
}

class _MarketChartPageState extends State<MarketChartPage> with WidgetsBindingObserver {
  static const _timeframes = ['M1', 'M5', 'M15', 'M30', 'H1', 'H4', 'D1', 'W1', 'MN1'];
  final _ws = FlutterAppWebSocketService.instance;
  final GlobalKey<_CandleChartState> _candleChartKey =
      GlobalKey<_CandleChartState>();
  late String _activeSymbol;
  List<Map<String, dynamic>> _availableChartSymbols = <Map<String, dynamic>>[];
  bool _chartSymbolsLoading = false;
  String? _chartSymbolsError;
  StateSetter? _symbolPickerSetState;
  final TextEditingController _symbolSearchController = TextEditingController();
  StreamSubscription<Map<String, dynamic>>? _subscription;
  bool _wasWsConnected = false;
  Timer? _quoteUiTimer;
  Timer? _quoteHealthTimer;
  DateTime? _lastQuoteReceivedAt;
  static const Duration _quoteUiInterval = Duration(milliseconds: 50);
  static const Duration _quoteMaxAge = Duration(seconds: 30);
  static const int _maxQuoteTickAgeSeconds = 300;
  bool get _isQuoteFresh {
    final receivedAt = _lastQuoteReceivedAt;
    if (receivedAt == null || _bid == null || _ask == null) return false;
    final receivedAge = DateTime.now().difference(receivedAt);
    return !receivedAge.isNegative && receivedAge <= _quoteMaxAge;
  }
  void _ensureQuoteHealthTimer() {
    _quoteHealthTimer ??= Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted || !_isLive || _isQuoteFresh) return;
      // Mark feed stale without erasing the last known bid/ask from the chart
      // or Buy/Sell buttons during quiet market pauses.
      setState(() => _isLive = false);
    });
  }
  final ValueNotifier<int> _chartQuoteRevision = ValueNotifier<int>(0);
  final ValueNotifier<int> _chartCandleRevision = ValueNotifier<int>(0);
  final ValueNotifier<double?> _chartLiveBid = ValueNotifier<double?>(null);
  final ValueNotifier<double?> _chartLiveAsk = ValueNotifier<double?>(null);
  List<ChartCandle> _candles = const [];
  String _timeframe = 'M15';
  String? _error;
  bool _loading = true;
  bool _loadingOlder = false;
  bool _hasMoreHistory = true;
  int _historyGeneration = 0;
  int _contextGeneration = 0;
  int _olderHistoryRequestId = 0;
  bool _isLive = false;
  double? _bid;
  double? _ask;
  double? _previousBid;
  int _uptickCount = 0;
  int _downtickCount = 0;
  List<Mt5IndicatorConfig> _mt5Indicators = <Mt5IndicatorConfig>[];
  int _requestSequence = 0;
  String? _activeRequestId;
  bool _fullscreen = false;
  int _activeMarketTab = 0;
  bool _positionsLoading = false;
  bool _placingChartOrder = false;
  String? _placingChartSide;
  bool _showQuickTradeBar = true;
  bool _crosshairToolActive = false;
  final TextEditingController _quickLotController = TextEditingController(text: '0.01');
  String? _positionsError;
  List<Map<String, dynamic>> _openPositions = <Map<String, dynamic>>[];
  int _activePositionTab = 0;
  bool _otherPositionsLoading = false;
  String? _otherPositionsError;
  List<Map<String, dynamic>> _pendingOrders = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _closedPositions = <Map<String, dynamic>>[];
  Map<String, dynamic> _symbolMarketDetails = <String, dynamic>{};
  bool _symbolDetailsLoading = false;
  String? _symbolDetailsError;
  final List<_ChartDrawing> _drawings = <_ChartDrawing>[];
  _DrawingTool _drawingTool = _DrawingTool.none;
  int? _selectedDrawingIndex;
  Map<String, dynamic>? _selectedChartPosition;
  _ChartPendingOrderPreview? _pendingOrderPreview;
  double? _draftStopLoss;
  double? _draftTakeProfit;
  bool _savingPositionChanges = false;
  bool _positionPanelModifyMode = true;
  bool _editingStopLossLevel = false;
  bool _editingTakeProfitLevel = false;
  double _positionPanelDragDy = 0.0;
  bool? _positionPanelResultSuccess;
  String _positionPanelResultTitle = '';
  String _positionPanelResultMessage = '';
  final Set<String> _expandedChartPositionTickets = <String>{};
  bool _orderSheetVisible = false;
  int _orderSheetStage = 0; // 0: collapsed, 1: expanded, 2: full expanded with ladder chart
  String _orderProtectionMode = 'price'; // 'price' | 'pips' | 'usd'
  String _orderSheetType = 'market';
  bool _orderSheetSubmitting = false;
  String? _orderSheetSubmittingSide;
  bool? _orderSheetResultSuccess;
  String _orderSheetResultTitle = '';
  String _orderSheetResultMessage = '';
  String? _orderSheetValidationError;
  double _orderSheetDragDy = 0.0;
  bool _orderSheetDragHandled = false;
  final TextEditingController _orderVolumeController = TextEditingController();
  final TextEditingController _orderPriceController = TextEditingController();
  final TextEditingController _orderTriggerController = TextEditingController();
  final TextEditingController _orderSlController = TextEditingController();
  final TextEditingController _orderTpController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activeSymbol = widget.symbol;
    _bindSymbolPickerController();
    _wasWsConnected = _ws.connectionState.value;
    _ws.connectionState.addListener(_handleWsConnectionChanged);
    AppNotificationCenter.instance.portfolioPositionsNotifier.addListener(_applyLivePortfolioPositions);
    _subscription = _ws.messages.listen(_handleMessage);
    _applyLivePortfolioPositions();
    _ensureQuoteHealthTimer();
    unawaited(_startLiveSubscription());
    unawaited(_loadHistory());
    unawaited(_loadDrawings());
    unawaited(_loadChartPositions());
    unawaited(_loadSymbolMarketDetails());
  }

  void _bindSymbolPickerController() {
    final controller = widget.symbolPickerController;
    if (controller != null) controller._open = _showSymbolPicker;
  }

  @override
  void didUpdateWidget(covariant MarketChartPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.symbolPickerController != widget.symbolPickerController) {
      if (oldWidget.symbolPickerController?._open == _showSymbolPicker) {
        oldWidget.symbolPickerController?._open = null;
      }
      _bindSymbolPickerController();
    }
    if (oldWidget.symbol == widget.symbol && oldWidget.accountLogin == widget.accountLogin) return;
    if (oldWidget.symbol != widget.symbol) _activeSymbol = widget.symbol;

    // Invalidate every in-flight response tied to the previous account/symbol.
    _contextGeneration++;
    _historyGeneration++;
    _olderHistoryRequestId++;
    _activeRequestId = null;
    _ws.sendJson(<String, dynamic>{'type': 'symbols_unsubscribe'});
    _quoteUiTimer?.cancel();
    _quoteUiTimer = null;
    _lastQuoteReceivedAt = null;
    _savingPositionChanges = false;
    _positionPanelResultSuccess = null;
    _positionPanelResultTitle = '';
    _positionPanelResultMessage = '';
    _placingChartOrder = false;
    _crosshairToolActive = false;
    _orderSheetVisible = false;
    _orderSheetStage = 0;
    _orderProtectionMode = 'price';
    _orderSheetSubmitting = false;
    _orderSheetSubmittingSide = null;
    _orderSheetResultSuccess = null;
    _orderSheetValidationError = null;
    _pendingOrderPreview = null;
    _chartLiveBid.value = null;
    _chartLiveAsk.value = null;
    _chartQuoteRevision.value++;

    setState(() {
      _candles = const [];
      _loading = true;
      _loadingOlder = false;
      _hasMoreHistory = true;
      _error = null;
      _isLive = false;
      _bid = null;
      _ask = null;
      _previousBid = null;
      _uptickCount = 0;
      _downtickCount = 0;
      _openPositions = <Map<String, dynamic>>[];
      _pendingOrders = <Map<String, dynamic>>[];
      _closedPositions = <Map<String, dynamic>>[];
      _symbolMarketDetails = <String, dynamic>{};
      _selectedChartPosition = null;
      _draftStopLoss = null;
      _draftTakeProfit = null;
      _drawings.clear();
      _selectedDrawingIndex = null;
      _positionsError = null;
      _symbolDetailsError = null;
      _positionsLoading = false;
      _otherPositionsLoading = false;
      _symbolDetailsLoading = false;
    });

    unawaited(_startLiveSubscription());
    unawaited(_loadHistory());
    unawaited(_loadDrawings());
    unawaited(_loadChartPositions());
    unawaited(_loadSymbolMarketDetails());
    if (_activePositionTab != 0) unawaited(_loadOtherPositionTabs());
  }


  Future<void> _showSymbolPicker() async {
    final favoriteSymbols = await loadMarketFavorites();
    _symbolSearchController.clear();
    setState(() { _chartSymbolsLoading = true; _chartSymbolsError = null; });
    final connected = await _ws.connect();
    if (connected) {
      _ws.sendJson({'type': 'symbols_list_request', 'account_id': widget.accountLogin, 'request_id': DateTime.now().microsecondsSinceEpoch});
    } else {
      setState(() { _chartSymbolsLoading = false; _chartSymbolsError = 'Unable to connect to market data.'; });
    }
    if (!mounted) return;
    var selectedCategory = 'Favorites';
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(builder: (context, refreshSheet) {
        _symbolPickerSetState = refreshSheet;
        final q = _symbolSearchController.text.trim().toLowerCase();
        const categories = <String>[
          'Favorites', 'Forex', 'Metals', 'Indices', 'Crypto', 'Stocks', 'Others', 'All',
        ];
        if (!categories.contains(selectedCategory)) selectedCategory = 'Favorites';
        const knownCategories = <String>{'forex', 'metals', 'indices', 'crypto', 'stocks'};
        final rows = _availableChartSymbols.where((e) {
          final sourceCategory = e['category'].toString().trim().toLowerCase();
          final symbol = e['symbol'].toString().trim().toUpperCase();
          final categoryMatches = switch (selectedCategory) {
            'Favorites' => favoriteSymbols.contains(symbol),
            'All' => true,
            'Others' => !knownCategories.contains(sourceCategory),
            _ => sourceCategory == selectedCategory.toLowerCase(),
          };
          final searchMatches = q.isEmpty ||
              e['symbol'].toString().toLowerCase().contains(q) ||
              e['description'].toString().toLowerCase().contains(q);
          return categoryMatches && searchMatches;
        }).toList();
        return SafeArea(child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Container(
            height: MediaQuery.of(context).size.height * .72,
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
            child: Column(children: [
              const SizedBox(height: 10),
              Container(width: 38, height: 4, decoration: BoxDecoration(color: Theme.of(context).colorScheme.outlineVariant, borderRadius: BorderRadius.circular(8))),
              Padding(padding: const EdgeInsets.fromLTRB(18, 16, 14, 12), child: Row(children: [
                const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Select symbol', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  SizedBox(height: 3),
                  Text('Instruments available for this account', style: TextStyle(fontSize: 11)),
                ])),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
              ])),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: TextField(
                controller: _symbolSearchController, onChanged: (_) => refreshSheet(() {}),
                decoration: InputDecoration(hintText: 'Search symbol or description', prefixIcon: const Icon(Icons.search_rounded), filled: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none)),
              )),
              const SizedBox(height: 10),
              if (!_chartSymbolsLoading && _availableChartSymbols.isNotEmpty)
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final category = categories[index];
                      final selected = category == selectedCategory;
                      return ChoiceChip(
                        label: Text(category),
                        selected: selected,
                        showCheckmark: false,
                        onSelected: (_) => refreshSheet(() => selectedCategory = category),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        visualDensity: VisualDensity.compact,
                      );
                    },
                  ),
                ),
              const SizedBox(height: 8),
              Expanded(child: _chartSymbolsLoading
                ? const Center(child: CircularProgressIndicator())
                : _chartSymbolsError != null && _availableChartSymbols.isEmpty
                  ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_chartSymbolsError!, textAlign: TextAlign.center)))
                  : ListView.separated(
                      itemCount: rows.length, padding: const EdgeInsets.symmetric(horizontal: 12),
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final item = rows[i]; final symbol = item['symbol'].toString();
                        final selected = symbol.toUpperCase() == _activeSymbol.toUpperCase();
                        return Material(
                          color: Colors.transparent,
                          child: ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.show_chart_rounded)),
                            title: Text(symbol, style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text(item['description'].toString(), maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: selected ? const Icon(Icons.check_circle_rounded) : const Icon(Icons.chevron_right_rounded),
                            onTap: () { Navigator.pop(context); if (!selected) _switchChartSymbol(symbol); },
                          ),
                        );
                      },
                    )),
            ]),
          ),
        ));
      }),
    );
    _symbolPickerSetState = null;
  }

  String _resolveChartSymbolCategory({
    required String symbol,
    required String description,
    required String category,
    required String path,
  }) {
    final metadata = '$category $path $description'.toLowerCase();
    final code = symbol.toUpperCase().split('.').first;
    if (metadata.contains('metal') || metadata.contains('precious') ||
        metadata.contains('bullion') || metadata.contains('gold') ||
        metadata.contains('silver') || metadata.contains('platinum') ||
        metadata.contains('palladium') ||
        RegExp(r'^(XAU|XAG|XPT|XPD)').hasMatch(code) ||
        RegExp(r'^(GOLD|SILVER|PLATINUM|PALLADIUM)').hasMatch(code)) {
      return 'metals';
    }
    if (metadata.contains('forex') || metadata.contains('currency') ||
        metadata.contains('fx')) return 'forex';
    if (metadata.contains('indice') || metadata.contains('index')) return 'indices';
    if (metadata.contains('crypto') || metadata.contains('cryptocurrency')) return 'crypto';
    if (metadata.contains('stock') || metadata.contains('share') ||
        metadata.contains('equity')) return 'stocks';
    return 'other';
  }

  void _switchChartSymbol(String symbol) {
    if (symbol.isEmpty || symbol == _activeSymbol) return;
    _contextGeneration++; _historyGeneration++; _olderHistoryRequestId++; _activeRequestId = null;
    _ws.sendJson({'type': 'symbols_unsubscribe'});
    _quoteUiTimer?.cancel(); _quoteUiTimer = null;
    _lastQuoteReceivedAt = null;
    _chartLiveBid.value = null; _chartLiveAsk.value = null; _chartQuoteRevision.value++;
    setState(() {
      _activeSymbol = symbol;
      widget.symbolPickerController?.symbolChanged(symbol);
      _candles = const []; _loading = true; _loadingOlder = false;
      _hasMoreHistory = true; _error = null; _isLive = false; _bid = null; _ask = null;
      _previousBid = null; _uptickCount = 0; _downtickCount = 0;
      _openPositions = []; _pendingOrders = []; _closedPositions = [];
      _symbolMarketDetails = {}; _selectedChartPosition = null; _draftStopLoss = null; _draftTakeProfit = null;
      _drawings.clear(); _selectedDrawingIndex = null; _positionsError = null; _symbolDetailsError = null;
      _positionsLoading = false; _otherPositionsLoading = false; _symbolDetailsLoading = false;
    });
    unawaited(_startLiveSubscription()); unawaited(_loadHistory()); unawaited(_loadDrawings());
    unawaited(_loadChartPositions()); unawaited(_loadSymbolMarketDetails());
    if (_activePositionTab != 0) unawaited(_loadOtherPositionTabs());
  }

  Future<void> _startLiveSubscription() async {
    final generation = _contextGeneration;
    final symbol = _activeSymbol;
    final accountLogin = widget.accountLogin;
    final connected = await _ws.connect();
    if (!mounted || !connected || generation != _contextGeneration ||
        symbol != _activeSymbol || accountLogin != widget.accountLogin) return;
    _ws.sendJson(<String, dynamic>{
      'type': 'symbols_subscribe',
      'account_id': widget.accountLogin,
      'symbols': <String>[_activeSymbol],
    });
    final quote = _ws.cachedSymbolQuote(symbol, accountId: accountLogin);
    if (quote != null && mounted) {
      final cachedBid = (quote['bid'] as num?)?.toDouble();
      final cachedAsk = (quote['ask'] as num?)?.toDouble();
      final cachedTime = (quote['time'] as num?)?.toInt();
      final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final cacheIsFresh = cachedBid != null && cachedBid > 0 && cachedAsk != null && cachedAsk >= cachedBid && cachedTime != null && nowSeconds - cachedTime >= -5 && nowSeconds - cachedTime <= _maxQuoteTickAgeSeconds;
      if (cacheIsFresh) {
        _lastQuoteReceivedAt = DateTime.now();
        setState(() { _bid = cachedBid; _ask = cachedAsk; _isLive = true; });
        _chartLiveBid.value = cachedBid;
        _chartLiveAsk.value = cachedAsk;
        _chartQuoteRevision.value++;
      }
    }
  }

  Future<void> _loadSymbolMarketDetails() async {
    final generation = _contextGeneration;
    final symbol = _activeSymbol;
    final accountLogin = widget.accountLogin;
    if (_symbolDetailsLoading) return;
    setState(() {
      _symbolDetailsLoading = true;
      _symbolDetailsError = null;
    });
    try {
      final response = await AuthApi.instance.getSymbolMarketDetails(symbol, accountId: accountLogin);
      if (!mounted || generation != _contextGeneration || symbol != _activeSymbol || accountLogin != widget.accountLogin) return;
      final payload = response['data'] is Map
          ? (response['data'] as Map).cast<String, dynamic>()
          : response;
      setState(() {
        _symbolMarketDetails = payload;
        _symbolDetailsLoading = false;
      });
    } catch (error) {
      if (!mounted || generation != _contextGeneration || symbol != _activeSymbol || accountLogin != widget.accountLogin) return;
      setState(() {
        _symbolDetailsError = error.toString();
        _symbolDetailsLoading = false;
      });
    }
  }

  String _detailText(dynamic value, {String suffix = ''}) {
    if (value == null || value.toString().isEmpty || value.toString() == 'None') return '—';
    if (value is num) {
      return '${value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toString()}$suffix';
    }
    return '${value.toString()}$suffix';
  }

  Widget _detailSection(String title, List<Widget> children, Color foreground) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: foreground)),
        const SizedBox(height: 10),
        ...children,
      ]),
    );
  }

  Widget _detailRow(String label, dynamic value, Color muted, Color foreground) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: muted))),
        const SizedBox(width: 12),
        Flexible(child: Text(_detailText(value), textAlign: TextAlign.end, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: foreground))),
      ]),
    );
  }

  Widget _sessionRows(List<dynamic> sessions, Color muted, Color foreground) {
    const days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    return Column(children: [
      for (final day in days)
        Builder(builder: (context) {
          final entries = sessions.whereType<Map>().where((entry) => entry['day'] == day).toList();
          final times = entries.isEmpty
              ? 'Closed'
              : entries.map((entry) => '${entry['open'] ?? '—'} – ${entry['close'] ?? '—'}').join(', ');
          return _detailRow(day, times, muted, foreground);
        }),
    ]);
  }

  double? _positionNumber(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value is num) return value.toDouble();
      if (value != null) {
        final parsed = double.tryParse(value.toString().replaceAll(',', '').trim());
        if (parsed != null && parsed.isFinite) return parsed;
      }
    }
    return null;
  }

  double? _estimatedLivePositionProfit(Map<String, dynamic> position) {
    if (!_isQuoteFresh) return null;
    final side = (position['type'] ?? position['Type'] ?? position['side'] ?? position['trade_type'] ?? '').toString().toLowerCase();
    final isBuy = side.contains('buy') || side == '0' || side == 'long';
    final entry = _positionNumber(position, ['price_open', 'open_price', 'openPrice', 'entry_price', 'price']);
    final volume = _positionNumber(position, ['volume', 'Volume', 'lots', 'size']);
    final closePrice = isBuy ? _bid : _ask;
    final tickSize = _symbolTickSize;
    final tickValue = _symbolTickValue;
    if (entry == null || volume == null || closePrice == null || tickSize <= 0 || tickValue <= 0) return null;
    final profit = ((closePrice - entry) * (isBuy ? 1 : -1) / tickSize) * tickValue * volume;
    return profit.isFinite ? profit : null;
  }

  List<Map<String, dynamic>> get _chartOpenPositions => _openPositions.where((row) {
    final symbol = (row['symbol'] ?? row['Symbol'] ?? row['symbol_name'] ?? '').toString();
    final entry = _positionNumber(row, ['price_open', 'open_price', 'openPrice', 'entry_price', 'price']);
    return symbol.toUpperCase() == _activeSymbol.toUpperCase() && entry != null && entry > 0;
  }).toList(growable: false);

  void _dismissChartPositionPanel() {
    if (!mounted || _selectedChartPosition == null || _savingPositionChanges) return;
    setState(() {
      _selectedChartPosition = null;
      _draftStopLoss = null;
      _draftTakeProfit = null;
      _editingStopLossLevel = false;
      _editingTakeProfitLevel = false;
      _positionPanelModifyMode = true;
      _positionPanelResultSuccess = null;
      _positionPanelResultTitle = '';
      _positionPanelResultMessage = '';
    });
  }

  void _selectChartPosition(Map<String, dynamic> position) {
    setState(() {
      _orderSheetVisible = false;
      _pendingOrderPreview = null;
      _selectedChartPosition = position;
      _draftStopLoss = _positionNumber(position, ['stop_loss', 'sl', 'StopLoss', 'stopLoss']);
      _draftTakeProfit = _positionNumber(position, ['take_profit', 'tp', 'TakeProfit', 'takeProfit']);
      _positionPanelModifyMode = true;
      _editingStopLossLevel = false;
      _editingTakeProfitLevel = false;
      _positionPanelResultSuccess = null;
      _positionPanelResultTitle = '';
      _positionPanelResultMessage = '';
    });
  }

  void _setChartDraftLevel(Map<String, dynamic> position, bool isStopLoss, double price) {
    setState(() {
      if (isStopLoss) { _draftStopLoss = price; } else { _draftTakeProfit = price; }
    });
  }

  void _enableChartDraftLevel(bool isStopLoss) {
    final position = _selectedChartPosition;
    if (position == null) return;
    final entry = _positionNumber(position, ['price_open', 'open_price', 'openPrice', 'entry_price', 'price']);
    final side = (position['type'] ?? position['Type'] ?? position['side'] ?? '').toString().toLowerCase();
    final isBuy = side.contains('buy') || side == '0' || side == 'long';
    final reference = _bid ?? entry ?? 0;
    if (reference <= 0) return;
    final offset = (entry ?? reference).abs() * 0.001;
    setState(() {
      _positionPanelModifyMode = true;
      _editingStopLossLevel = isStopLoss;
      _editingTakeProfitLevel = !isStopLoss;
      if (isStopLoss && (_draftStopLoss == null || _draftStopLoss == 0)) {
        _draftStopLoss = reference + (isBuy ? -offset : offset);
      } else if (!isStopLoss && (_draftTakeProfit == null || _draftTakeProfit == 0)) {
        _draftTakeProfit = reference + (isBuy ? offset : -offset);
      }
    });
  }

  Future<void> _closeSelectedChartPosition() async {
    final generation = _contextGeneration;
    final accountLogin = widget.accountLogin;
    final position = _selectedChartPosition;
    if (position == null || _savingPositionChanges) return;
    final ticket = (position['ticket'] ?? position['Ticket'] ?? position['position_id'] ?? position['id'] ?? '').toString();
    if (ticket.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Position ticket is missing.')));
      return;
    }
    final confirmed = await _showTradeConfirmBottomSheet(
      position,
      onConfirm: () async {
        final result = await AuthApi.instance.closePosition(accountId: accountLogin, ticket: ticket);
        if (result['success'] == false) {
          throw AuthApiException(result['message']?.toString() ?? 'MT5 rejected the close request.');
        }
        if (mounted && generation == _contextGeneration && accountLogin == widget.accountLogin) {
          setState(() {
            _selectedChartPosition = null;
            _draftStopLoss = null;
            _draftTakeProfit = null;
          });
        }
        await _loadChartPositions();
        return result['message']?.toString() ?? 'Position closed at current market price.';
      },
    );
    if (confirmed == true && mounted && generation == _contextGeneration) {
      setState(() => _savingPositionChanges = false);
    }
  }

  Future<void> _saveChartPositionChanges() async {
    final generation = _contextGeneration;
    final accountLogin = widget.accountLogin;
    final position = _selectedChartPosition;
    if (position == null || _savingPositionChanges) return;
    final ticket = (position['ticket'] ?? position['Ticket'] ?? position['position_id'] ?? position['id'] ?? '').toString();
    if (ticket.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Position ticket is missing.')));
      return;
    }
    if ((_draftStopLoss != null && (!_draftStopLoss!.isFinite || _draftStopLoss! <= 0)) ||
        (_draftTakeProfit != null && (!_draftTakeProfit!.isFinite || _draftTakeProfit! <= 0))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Enter valid positive SL and TP prices.')));
      return;
    }
    final oldSl = _positionNumber(position, ['stop_loss', 'sl', 'StopLoss', 'stopLoss']) ?? 0;
    final oldTp = _positionNumber(position, ['take_profit', 'tp', 'TakeProfit', 'takeProfit']) ?? 0;
    final newSl = _draftStopLoss ?? 0;
    final newTp = _draftTakeProfit ?? 0;
    final slChanged = (newSl - oldSl).abs() > 0.00000001;
    final tpChanged = (newTp - oldTp).abs() > 0.00000001;
    if (!slChanged && !tpChanged) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No SL/TP changes to apply.')));
      return;
    }
    setState(() {
      _savingPositionChanges = true;
      _positionPanelResultSuccess = null;
    });
    try {
      final result = await AuthApi.instance.modifyPosition(
        accountId: accountLogin,
        ticket: ticket,
        stopLoss: slChanged ? newSl : null,
        takeProfit: tpChanged ? newTp : null,
      );
      if (result['success'] == false) {
        throw AuthApiException(result['message']?.toString() ?? 'MT5 rejected the modification.');
      }
      if (!mounted || generation != _contextGeneration || accountLogin != widget.accountLogin) return;
      setState(() {
        _savingPositionChanges = false;
        _editingStopLossLevel = false;
        _editingTakeProfitLevel = false;
        _positionPanelResultSuccess = true;
        _positionPanelResultTitle = 'Position Updated!';
        _positionPanelResultMessage = result['message']?.toString() ?? 'Position protection updated.';
      });
      await _loadChartPositions();
    } catch (error) {
      if (!mounted || generation != _contextGeneration || accountLogin != widget.accountLogin) return;
      setState(() {
        _savingPositionChanges = false;
        _positionPanelResultSuccess = false;
        _positionPanelResultTitle = 'Modify Rejected';
        _positionPanelResultMessage = error is AuthApiException
            ? error.message
            : error.toString().replaceFirst('Exception: ', '');
      });
    } finally {
      if (mounted && generation == _contextGeneration && _savingPositionChanges) {
        setState(() => _savingPositionChanges = false);
      }
    }
  }

  void _applyLivePortfolioPositions() {
    final center = AppNotificationCenter.instance;
    if (!center.hasPortfolioSnapshot || !mounted) return;
    final rows = center.portfolioPositionsNotifier.value
        .where((row) => (row['_accountId'] ?? '').toString() == widget.accountLogin)
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
    setState(() {
      _openPositions = rows;
      _positionsLoading = false;
      _positionsError = null;
    });
  }

  Future<void> _loadChartPositions() async {
    final generation = _contextGeneration;
    final accountLogin = widget.accountLogin;
    if (_positionsLoading) return;
    setState(() {
      _positionsLoading = true;
      _positionsError = null;
    });
    try {
      final rows = await AuthApi.instance.getOpenPositionsByLogin(accountLogin);
      if (!mounted || generation != _contextGeneration || accountLogin != widget.accountLogin) return;
      setState(() {
        // The Positions workspace is account-wide, not restricted to the chart symbol.
        _openPositions = rows;
        _positionsLoading = false;
      });
    } catch (error) {
      if (!mounted || generation != _contextGeneration || accountLogin != widget.accountLogin) return;
      setState(() {
        _positionsError = error.toString();
        _positionsLoading = false;
      });
    }
  }

  List<Map<String, dynamic>> _extractRows(dynamic response, List<String> keys) {
    dynamic payload = response;
    for (var depth = 0; depth < 5; depth++) {
      if (payload is List) return payload.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
      if (payload is! Map) break;
      final map = payload.cast<String, dynamic>();
      for (final key in keys) {
        final value = map[key];
        if (value is List) return value.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
      }
      payload = map['data'] ?? map['result'] ?? map['payload'];
    }
    return <Map<String, dynamic>>[];
  }

  Future<void> _loadOtherPositionTabs() async {
    final generation = _contextGeneration;
    final accountLogin = widget.accountLogin;
    if (_otherPositionsLoading) return;
    setState(() { _otherPositionsLoading = true; _otherPositionsError = null; });
    try {
      final results = await Future.wait<dynamic>([
        AuthApi.instance.getPendingOrders(accountLogin),
        AuthApi.instance.getClosedPositions(accountLogin, daysBack: 90),
      ]);
      if (!mounted || generation != _contextGeneration || accountLogin != widget.accountLogin) return;
      setState(() {
        _pendingOrders = _extractRows(results[0], ['pending_orders', 'orders', 'positions', 'results']);
        _closedPositions = _extractRows(results[1], ['closed_positions', 'positions', 'history', 'trades', 'results']);
        _otherPositionsLoading = false;
      });
    } catch (error) {
      if (!mounted || generation != _contextGeneration || accountLogin != widget.accountLogin) return;
      setState(() { _otherPositionsError = error.toString(); _otherPositionsLoading = false; });
    }
  }

  String _positionValue(Map<String, dynamic> row, List<String> keys, {String fallback = '—'}) {
    for (final key in keys) {
      final value = row[key];
      if (value != null && value.toString().isNotEmpty) return value.toString();
    }
    return fallback;
  }

  String _formatSymbolSpec(String key, dynamic value) {
    if (value == null || value.toString().isEmpty || value.toString() == 'None') return '—';
    final code = value is num ? value.toInt() : int.tryParse(value.toString());
    const tradeModes = {
      0: 'Disabled',
      1: 'Long only',
      2: 'Short only',
      3: 'Close only',
      4: 'Full access',
    };
    const executionModes = {
      0: 'Request',
      1: 'Instant',
      2: 'Market',
      3: 'Exchange',
    };
    if (key == 'trade_mode' && code != null) return tradeModes[code] ?? value.toString();
    if (key == 'trade_execution' && code != null) return executionModes[code] ?? value.toString();
    if (key == 'digits') return '${value.toString()} ';
    if (key == 'contract_size') return '${_detailText(value)} units / lot';
    if (key == 'minimum_volume' || key == 'maximum_volume' || key == 'volume_step') {
      // MT5 Manager exposes these limits in 1/10,000-lot units.
      final raw = value is num ? value.toDouble() : double.tryParse(value.toString());
      return raw == null ? '—' : '${_detailText(raw / 10000)} lots';
    }
    if (key == 'stops_level' || key == 'freeze_level' || key == 'spread') {
      return '${_detailText(value)} points';
    }
    return _detailText(value);
  }

  Widget _infoMetric(String label, String value, IconData icon, Color accent, Color foreground, Color muted) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.35)),
      ),
      child: Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, size: 17, color: accent),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 10, color: muted)),
          const SizedBox(height: 3),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: foreground)),
        ])),
      ]),
    );
  }

  Widget _specificationSection(String title, IconData icon, List<(String, String)> rows, Color foreground, Color muted) {
    final visibleRows = rows.where((entry) => entry.$2 != '—').toList();
    if (visibleRows.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.45)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 17, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 8),
          Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: foreground)),
        ]),
        const SizedBox(height: 8),
        for (var i = 0; i < visibleRows.length; i++) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(visibleRows[i].$1, style: TextStyle(fontSize: 11, color: muted))),
              const SizedBox(width: 12),
              Flexible(child: Text(visibleRows[i].$2, textAlign: TextAlign.end, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: foreground))),
            ]),
          ),
          if (i != visibleRows.length - 1) Divider(height: 1, color: Theme.of(context).dividerColor.withValues(alpha: 0.35)),
        ],
      ]),
    );
  }

  Widget _buildInfoTab(Color foreground, Color muted) {
    final spec = _symbolMarketDetails['specification'] is Map
        ? (_symbolMarketDetails['specification'] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    final tradeSessions = _symbolMarketDetails['trade_sessions'] is List
        ? _symbolMarketDetails['trade_sessions'] as List<dynamic>
        : <dynamic>[];
    final quoteSessions = _symbolMarketDetails['quote_sessions'] is List
        ? _symbolMarketDetails['quote_sessions'] as List<dynamic>
        : <dynamic>[];
    String value(String key) => _formatSymbolSpec(key, spec[key]);
    List<(String, String)> rows(List<(String, String)> definitions) => definitions
        .map((entry) => (entry.$1, value(entry.$2)))
        .toList(growable: false);
    final spread = _bid != null && _ask != null ? (_ask! - _bid!).toStringAsFixed(_priceDigits) : '—';

    return RefreshIndicator(
      onRefresh: _loadSymbolMarketDetails,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_activeSymbol, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: foreground)),
              const SizedBox(height: 3),
              Text(_detailText(spec['description']) == '—' ? 'MT5 symbol specifications' : _detailText(spec['description']), style: TextStyle(fontSize: 11, color: muted)),
            ])),
            IconButton(
              tooltip: 'Refresh symbol information',
              onPressed: _symbolDetailsLoading ? null : _loadSymbolMarketDetails,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ]),
          if (_symbolDetailsLoading) const Padding(
            padding: EdgeInsets.only(top: 8),
            child: LinearProgressIndicator(minHeight: 2),
          ),
          if (_symbolDetailsError != null)
            Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: 0.35), borderRadius: BorderRadius.circular(10)),
              child: Row(children: [
                Expanded(child: Text('Unable to refresh symbol specifications.', style: TextStyle(fontSize: 11, color: foreground))),
                TextButton(onPressed: _loadSymbolMarketDetails, child: const Text('Retry')),
              ]),
            ),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 9,
            crossAxisSpacing: 9,
            childAspectRatio: 2.25,
            children: [
              _infoMetric('BID', _bid?.toStringAsFixed(_priceDigits) ?? '—', Icons.south_west_rounded, const Color(0xFFE34D59), foreground, muted),
              _infoMetric('ASK', _ask?.toStringAsFixed(_priceDigits) ?? '—', Icons.north_east_rounded, const Color(0xFF16A36A), foreground, muted),
              _infoMetric('SPREAD', spread, Icons.swap_horiz_rounded, Theme.of(context).colorScheme.primary, foreground, muted),
              _infoMetric('DECIMAL PLACES', value('digits'), Icons.pin_rounded, Theme.of(context).colorScheme.primary, foreground, muted),
            ],
          ),
          _specificationSection('Contract & currencies', Icons.inventory_2_outlined, rows([
            ('Contract size', 'contract_size'),
            ('Base currency', 'base_currency'),
            ('Profit currency', 'profit_currency'),
            ('Margin currency', 'margin_currency'),
            ('Calculation mode', 'calculation_mode'),
          ]), foreground, muted),
          _specificationSection('Volume limits', Icons.straighten_rounded, rows([
            ('Minimum volume', 'minimum_volume'),
            ('Maximum volume', 'maximum_volume'),
            ('Volume step', 'volume_step'),
          ]), foreground, muted),
          _specificationSection('Price & execution', Icons.tune_rounded, rows([
            ('Tick size', 'tick_size'),
            ('Tick value', 'tick_value'),
            ('Stops level', 'stops_level'),
            ('Freeze level', 'freeze_level'),
            ('Trade mode', 'trade_mode'),
            ('Execution mode', 'trade_execution'),
            ('Order mode', 'order_mode'),
            ('Filling mode', 'filling_mode'),
          ]), foreground, muted),
          _specificationSection('Swap & margin', Icons.account_balance_wallet_outlined, rows([
            ('Swap mode', 'swap_mode'),
            ('Swap long', 'swap_long'),
            ('Swap short', 'swap_short'),
            ('Initial margin', 'initial_margin'),
            ('Maintenance margin', 'maintenance_margin'),
          ]), foreground, muted),
          _specificationSection('Market sessions · Trading', Icons.schedule_rounded, [
            ('Monday', _sessionSummary(tradeSessions, 'Monday')),
            ('Tuesday', _sessionSummary(tradeSessions, 'Tuesday')),
            ('Wednesday', _sessionSummary(tradeSessions, 'Wednesday')),
            ('Thursday', _sessionSummary(tradeSessions, 'Thursday')),
            ('Friday', _sessionSummary(tradeSessions, 'Friday')),
            ('Saturday', _sessionSummary(tradeSessions, 'Saturday')),
            ('Sunday', _sessionSummary(tradeSessions, 'Sunday')),
          ], foreground, muted),
          _specificationSection('Market sessions · Quotes', Icons.candlestick_chart_rounded, [
            ('Monday', _sessionSummary(quoteSessions, 'Monday')),
            ('Tuesday', _sessionSummary(quoteSessions, 'Tuesday')),
            ('Wednesday', _sessionSummary(quoteSessions, 'Wednesday')),
            ('Thursday', _sessionSummary(quoteSessions, 'Thursday')),
            ('Friday', _sessionSummary(quoteSessions, 'Friday')),
            ('Saturday', _sessionSummary(quoteSessions, 'Saturday')),
            ('Sunday', _sessionSummary(quoteSessions, 'Sunday')),
          ], foreground, muted),
          
        ],
      ),
    );
  }

  String _sessionSummary(List<dynamic> sessions, String day) {
    final entries = sessions.whereType<Map>().where((entry) => entry['day'] == day).toList();
    if (entries.isEmpty) return 'Closed';
    return entries.map((entry) => '${entry['open'] ?? '—'} – ${entry['close'] ?? '—'}').join('  ·  ');
  }

  void _showChartMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  final Set<String> _chartPositionBusyTickets = <String>{};

  String _chartTicket(Map<String, dynamic> row) =>
      _positionValue(row, ['ticket', 'Ticket', 'position_id', 'order', 'id'], fallback: '');

  double _chartNumber(Map<String, dynamic> row, List<String> keys) {
    final raw = _positionValue(row, keys, fallback: '0');
    return double.tryParse(raw.replaceAll(',', '')) ?? 0;
  }

  Widget _chartMetric(String label, String value, Color muted, Color foreground) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label.toUpperCase(), style: TextStyle(fontSize: 8, letterSpacing: .4, fontWeight: FontWeight.w800, color: muted)),
          const SizedBox(height: 4),
          Text(value.isEmpty ? '—' : value, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: foreground, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    );
  }

  Widget _buildChartPositionCard({
    required Map<String, dynamic> row,
    required int tabIndex,
    required String symbol,
    required String side,
    required String volume,
    required String price,
    required double? profit,
    required Color foreground,
    required Color muted,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isBuy = side.toLowerCase().contains('buy') || side == '0';
    final accent = isBuy ? const Color(0xFF0D9B6C) : const Color(0xFFE04452);
    final ticket = _chartTicket(row);
    final busy = _chartPositionBusyTickets.contains(ticket);
    final pnlColor = (profit ?? 0) >= 0 ? const Color(0xFF0D9B6C) : const Color(0xFFE04452);
    final time = _positionValue(row, ['time', 'openTime', 'time_setup', 'created_at', 'close_time', 'date', 'transaction_date']);
    final current = _positionValue(row, ['currentPrice', 'price_current', 'current_price', 'price_current_value', 'close_price']);
    final sl = _positionValue(row, ['sl', 'stop_loss', 'StopLoss', 'stopLoss'], fallback: '0');
    final tp = _positionValue(row, ['tp', 'take_profit', 'TakeProfit', 'takeProfit'], fallback: '0');
    final isOpen = tabIndex == 0;
    final isPending = tabIndex == 1;
    final expandKey = '${widget.accountLogin}:$ticket';
    final isExpanded = !isOpen || _expandedChartPositionTickets.contains(expandKey);
    final hasSlTp = (double.tryParse(sl) ?? 0) > 0 || (double.tryParse(tp) ?? 0) > 0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: !isOpen || ticket.isEmpty
          ? null
          : () => setState(() {
                if (_expandedChartPositionTickets.contains(expandKey)) {
                  _expandedChartPositionTickets.remove(expandKey);
                } else {
                  _expandedChartPositionTickets.add(expandKey);
                }
              }),
      child: Container(
      margin: const EdgeInsets.only(bottom: 11),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.dark ? const Color(0xFF142238) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.brightness == Brightness.dark ? const Color(0xFF263B59) : const Color(0xFFE4EAF3)),
        boxShadow: [BoxShadow(color: const Color(0xFF102B57).withValues(alpha: theme.brightness == Brightness.dark ? .10 : .04), blurRadius: 14, offset: const Offset(0, 5))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 36, height: 36, decoration: BoxDecoration(color: accent.withValues(alpha: .10), borderRadius: BorderRadius.circular(11)),
            child: Icon(isBuy ? Icons.trending_up_rounded : Icons.trending_down_rounded, color: accent, size: 18)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(symbol, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: foreground, fontSize: 14, fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            Row(children: [
              Text(side.toUpperCase(), style: TextStyle(color: accent, fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: .5)),
              Container(width: 3, height: 3, margin: const EdgeInsets.symmetric(horizontal: 6), decoration: BoxDecoration(color: muted, shape: BoxShape.circle)),
              Text('$volume lots', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w600)),
              if (ticket.isNotEmpty) ...[
                Container(width: 3, height: 3, margin: const EdgeInsets.symmetric(horizontal: 6), decoration: BoxDecoration(color: muted, shape: BoxShape.circle)),
                Flexible(child: Text('#$ticket', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 9))),
              ],
            ]),
          ])),
          if (profit != null) Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(isOpen ? 'FLOATING P&L' : 'RESULT', style: TextStyle(color: muted, fontSize: 8, fontWeight: FontWeight.w800, letterSpacing: .4)),
            const SizedBox(height: 3),
            Text('${profit >= 0 ? '+' : '−'}${profit.abs().toStringAsFixed(2)}', style: TextStyle(color: pnlColor, fontSize: 14, fontWeight: FontWeight.w900, fontFeatures: const [FontFeature.tabularFigures()])),
          ]) else Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5), decoration: BoxDecoration(color: accent.withValues(alpha: .10), borderRadius: BorderRadius.circular(7)),
            child: Text(isPending ? 'PENDING' : 'CLOSED', style: TextStyle(color: accent, fontSize: 9, fontWeight: FontWeight.w900))),
        ]),
        if (isExpanded) ...[
          const SizedBox(height: 12),
          Row(children: [
            _chartMetric(isPending ? 'Order price' : 'Open price', price, muted, foreground),
            const SizedBox(width: 8),
            _chartMetric(isPending ? 'Market price' : 'Current price', current == '—' ? price : current, muted, foreground),
            const SizedBox(width: 8),
            _chartMetric('Volume', volume, muted, foreground),
          ]),
        ],
        if ((isOpen && (isExpanded || hasSlTp)) || isPending) ...[
          SizedBox(height: isExpanded ? 9 : 12),
          Row(children: [
            _chartMetric('Stop loss', sl == '0' ? '—' : sl, muted, foreground),
            const SizedBox(width: 8),
            _chartMetric('Take profit', tp == '0' ? '—' : tp, muted, foreground),
          ]),
        ],
        if (isExpanded && time != '—') ...[
          const SizedBox(height: 10),
          Row(children: [Icon(Icons.schedule_rounded, size: 12, color: muted), const SizedBox(width: 5),
            Expanded(child: Text(time, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9.5, color: muted)))]),
        ],
        if (isOpen || isPending) ...[
          const SizedBox(height: 12),
          if (_isChartInvestorAccount)
            Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(color: scheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(9)),
              child: Text('Investor account · Read only', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w600)))
          else Row(children: [
            Expanded(child: SizedBox(height: 48, child: OutlinedButton.icon(
              onPressed: busy ? null : () => _showChartTradeModify(row, isPending: isPending),
              icon: const Icon(Icons.tune_rounded, size: 14),
              label: Text(isPending ? 'Modify order' : 'Modify S/L · T/P', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
              style: OutlinedButton.styleFrom(foregroundColor: scheme.primary, side: BorderSide(color: scheme.primary.withValues(alpha: .4)), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            ))),
            const SizedBox(width: 8),
            Expanded(child: SizedBox(height: 48, child: FilledButton.icon(
              onPressed: busy ? null : () => _confirmChartTradeAction(row, isPending: isPending),
              icon: Icon(isPending ? Icons.delete_outline_rounded : Icons.close_rounded, size: 15),
              label: Text(isPending ? 'Cancel order' : 'Close position', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFEEEE), foregroundColor: const Color(0xFFD93645), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            ))),
          ]),
        ],
      ]),
    ));
  }

  bool get _isChartInvestorAccount => widget.isInvestorAccount;

  Widget _buildTradeResultContent({
    required BuildContext sheetContext,
    required bool success,
    required String title,
    required String message,
    VoidCallback? onRetry,
    VoidCallback? onDone,
  }) {
    final isDark = Theme.of(sheetContext).brightness == Brightness.dark;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF334B6E) : const Color(0xFFE2E8F0),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        const SizedBox(height: 24),
        success
            ? SvgPicture.asset('assets/icons/Done1.svg', width: 88, height: 88)
            : Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF431F25) : const Color(0xFFFFEEEE),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(Icons.error_outline_rounded, size: 48, color: Color(0xFFDC2626)),
                ),
              ),
        const SizedBox(height: 20),
        Text(
          title,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: Theme.of(sheetContext).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.45,
            color: Theme.of(sheetContext).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: success ? const Color(0xFF10B981) : const Color(0xFFDC2626),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: () {
              if (!success && onRetry != null) {
                onRetry();
              } else if (onDone != null) {
                onDone();
              } else {
                Navigator.of(sheetContext).pop(success);
              }
            },
            child: Text(
              success ? 'Done' : 'Try Again',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Future<bool?> _showTradeConfirmBottomSheet(
    Map<String, dynamic> row, {
    bool isPending = false,
    Future<String> Function()? onConfirm,
  }) {
    final ticket = _chartTicket(row);
    final scheme = Theme.of(context).colorScheme;
    final symbolLabel = _positionValue(row, ['symbol', 'Symbol'], fallback: _activeSymbol);
    final initialVolume = _positionNumber(row, ['volume', 'Volume', 'lots', 'size', 'amount']) ?? 0;
    final initialPrice = _positionNumber(row, ['currentPrice', 'price_current', 'current_price', 'price_open', 'open_price', 'openPrice', 'price']) ?? 0;
    final initialProfit = _positionNumber(row, ['profit', 'Profit', 'floating_profit', 'pnl']) ?? 0;
    var submitting = false;
    bool? resultSuccess;
    var resultTitle = '';
    var resultMessage = '';
    return showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      isDismissible: true,
      enableDrag: true,
      backgroundColor: scheme.surface,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => PopScope(
          canPop: !submitting,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: resultSuccess != null
                  ? _buildTradeResultContent(
                      sheetContext: ctx,
                      success: resultSuccess!,
                      title: resultTitle,
                      message: resultMessage,
                      onRetry: () => setModalState(() => resultSuccess = null),
                    )
                  : Column(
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
                              child: Icon(
                                isPending ? Icons.delete_outline_rounded : Icons.cancel_outlined,
                                color: const Color(0xFFEF4444),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isPending ? 'Cancel Order' : 'Close Position',
                                    style: TextStyle(
                                      color: scheme.onSurface,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '$symbolLabel · #$ticket',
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
                          isPending
                              ? 'Are you sure you want to cancel this pending order?'
                              : 'Are you sure you want to close this position at the current market price?',
                          style: TextStyle(
                            color: scheme.onSurfaceVariant,
                            fontSize: 13,
                            height: 1.45,
                          ),
                        ),
                        if (!isPending) ...[
                          const SizedBox(height: 14),
                          ValueListenableBuilder<List<Map<String, dynamic>>>(
                            valueListenable: AppNotificationCenter.instance.portfolioPositionsNotifier,
                            builder: (context, allRows, _) {
                              Map<String, dynamic>? liveRow;
                              for (final item in allRows) {
                                final rowAccount = (item['_accountId'] ?? '').toString().trim();
                                final rowTicket = _chartTicket(item);
                                if (rowAccount == widget.accountLogin && rowTicket == ticket) {
                                  liveRow = item;
                                  break;
                                }
                              }
                              final livePrice = liveRow == null
                                  ? initialPrice
                                  : (_positionNumber(liveRow, ['currentPrice', 'price_current', 'current_price', 'PriceCurrent']) ?? initialPrice);
                              final liveProfit = liveRow == null
                                  ? initialProfit
                                  : (_positionNumber(liveRow, ['profit', 'Profit', 'floating_profit', 'pnl']) ?? initialProfit);
                              Widget confirmRow(String label, String value, {Color? valueColor}) => Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      label,
                                      style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12, fontWeight: FontWeight.w600),
                                    ),
                                  ),
                                  Text(
                                    value,
                                    style: TextStyle(
                                      color: valueColor ?? scheme.onSurface,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ],
                              );
                              return Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: scheme.outlineVariant),
                                ),
                                child: Column(
                                  children: [
                                    confirmRow('Volume', '${initialVolume.toStringAsFixed(2)} Lots'),
                                    const SizedBox(height: 10),
                                    confirmRow('Market Price', '$livePrice'),
                                    const SizedBox(height: 10),
                                    confirmRow(
                                      'Floating P&L',
                                      '${liveProfit >= 0 ? '+' : '-'}\$ ${liveProfit.abs().toStringAsFixed(2)} USD',
                                      valueColor: liveProfit >= 0 ? const Color(0xFF16A34A) : const Color(0xFFEF4444),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: submitting ? null : () => Navigator.of(ctx).pop(false),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  foregroundColor: scheme.onSurface,
                                  side: BorderSide(color: scheme.outlineVariant),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                ),
                                child: Text(
                                  isPending ? 'Keep Order' : 'Keep Position',
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: FilledButton(
                                onPressed: submitting
                                    ? null
                                    : () async {
                                        if (onConfirm == null) {
                                          Navigator.of(ctx).pop(true);
                                          return;
                                        }
                                        setModalState(() => submitting = true);
                                        try {
                                          final msg = await onConfirm();
                                          if (!ctx.mounted) return;
                                          setModalState(() {
                                            submitting = false;
                                            resultSuccess = true;
                                            resultTitle = isPending ? 'Order Cancelled!' : 'Position Closed!';
                                            resultMessage = '${initialVolume.toStringAsFixed(2)} lots of $symbolLabel (#$ticket)\n$msg';
                                          });
                                        } catch (error) {
                                          if (!ctx.mounted) return;
                                          final errMsg = error is AuthApiException
                                              ? error.message
                                              : error.toString().replaceFirst('Exception: ', '').replaceFirst('Bad state: ', '');
                                          setModalState(() {
                                            submitting = false;
                                            resultSuccess = false;
                                            resultTitle = isPending ? 'Cancel Rejected' : 'Close Rejected';
                                            resultMessage = errMsg;
                                          });
                                        }
                                      },
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(48),
                                  backgroundColor: const Color(0xFFEF4444),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                                ),
                                child: submitting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : Text(
                                        isPending ? 'Confirm Cancel' : 'Confirm Close',
                                        style: const TextStyle(fontWeight: FontWeight.w800),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmChartTradeAction(Map<String, dynamic> row, {required bool isPending}) async {
    if (_isChartInvestorAccount) {
      _showChartMessage('Investor accounts are view-only and cannot modify or close trades.');
      return;
    }
    final ticket = _chartTicket(row);
    if (ticket.isEmpty) return;
    await _showTradeConfirmBottomSheet(
      row,
      isPending: isPending,
      onConfirm: () async {
        if (mounted) setState(() => _chartPositionBusyTickets.add(ticket));
        try {
          if (isPending) {
            await AuthApi.instance.cancelPendingOrder(accountId: widget.accountLogin, ticket: ticket);
            await _loadOtherPositionTabs();
            return 'Pending order cancelled.';
          } else {
            await AuthApi.instance.closePosition(accountId: widget.accountLogin, ticket: ticket);
            await _loadChartPositions();
            return 'Position closed at current market price.';
          }
        } finally {
          if (mounted) setState(() => _chartPositionBusyTickets.remove(ticket));
        }
      },
    );
  }

  Future<void> _showChartTradeModify(Map<String, dynamic> row, {required bool isPending}) async {
    if (_isChartInvestorAccount) {
      _showChartMessage('Investor accounts are view-only and cannot modify trades.');
      return;
    }
    final ticket = _chartTicket(row);
    if (ticket.isEmpty) return;
    final orderPrice = _chartNumber(row, ['price_order', 'priceOpen', 'price_open', 'price', 'entry_price']);
    final triggerPrice = _chartNumber(row, ['price_trigger', 'trigger_price']);
    final sl = _chartNumber(row, ['sl', 'stop_loss', 'StopLoss', 'stopLoss']);
    final tp = _chartNumber(row, ['tp', 'take_profit', 'TakeProfit', 'takeProfit']);
    final priceController = TextEditingController(text: orderPrice > 0 ? '$orderPrice' : '');
    final triggerController = TextEditingController(text: triggerPrice > 0 ? '$triggerPrice' : '');
    final slController = TextEditingController(text: sl > 0 ? '$sl' : '0');
    final tpController = TextEditingController(text: tp > 0 ? '$tp' : '0');
    var submitting = false;
    bool? resultSuccess;
    var resultTitle = '';
    var resultMessage = '';
    String? validationError;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: true,
        enableDrag: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheetState) => PopScope(
            canPop: !submitting,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                14,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 24,
              ),
              child: resultSuccess != null
                  ? _buildTradeResultContent(
                      sheetContext: ctx,
                      success: resultSuccess!,
                      title: resultTitle,
                      message: resultMessage,
                      onRetry: () {
                        setSheetState(() {
                          resultSuccess = null;
                          submitting = false;
                        });
                      },
                    )
                  : SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Container(
                              width: 40,
                              height: 4,
                              decoration: BoxDecoration(
                                color: Theme.of(ctx).brightness == Brightness.dark
                                    ? const Color(0xFF334B6E)
                                    : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isPending ? 'Modify pending order' : 'Modify position protection',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${_positionValue(row, ['symbol', 'Symbol'], fallback: _activeSymbol)} · #$ticket',
                            style: TextStyle(
                              color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 16),
                          if (isPending) ...[
                            TextField(
                              controller: priceController,
                              enabled: !submitting,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'Order price'),
                            ),
                            const SizedBox(height: 10),
                            if (_positionValue(row, ['type', 'Type', 'order_type']).toUpperCase().contains('STOP LIMIT')) ...[
                              TextField(
                                controller: triggerController,
                                enabled: !submitting,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(labelText: 'Trigger price'),
                              ),
                              const SizedBox(height: 10),
                            ],
                          ],
                          Row(children: [
                            Expanded(
                              child: TextField(
                                controller: slController,
                                enabled: !submitting,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(labelText: 'Stop loss'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: TextField(
                                controller: tpController,
                                enabled: !submitting,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: const InputDecoration(labelText: 'Take profit'),
                              ),
                            ),
                          ]),
                          if (validationError != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              validationError!,
                              style: const TextStyle(
                                color: Color(0xFFDC2626),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: submitting
                                ? null
                                : () async {
                                    final s = double.tryParse(slController.text.trim());
                                    final t = double.tryParse(tpController.text.trim());
                                    final p = double.tryParse(priceController.text.trim());
                                    final tr = double.tryParse(triggerController.text.trim());
                                    if (s == null || t == null || s < 0 || t < 0 || (isPending && (p == null || p <= 0))) {
                                      setSheetState(() {
                                        validationError = 'Enter valid non-negative S/L and T/P values and a valid order price.';
                                      });
                                      return;
                                    }
                                    setSheetState(() {
                                      validationError = null;
                                      submitting = true;
                                    });
                                    if (mounted) setState(() => _chartPositionBusyTickets.add(ticket));
                                    try {
                                      Map<String, dynamic> result;
                                      if (isPending) {
                                        result = await AuthApi.instance.modifyPendingOrder(
                                          accountId: widget.accountLogin,
                                          ticket: ticket,
                                          orderPrice: p!,
                                          triggerPrice: tr,
                                          stopLoss: s,
                                          takeProfit: t,
                                        );
                                        if (result['success'] == false) {
                                          throw AuthApiException(
                                            result['message']?.toString() ?? 'MT5 rejected the modification.',
                                          );
                                        }
                                        await _loadOtherPositionTabs();
                                      } else {
                                        result = await AuthApi.instance.modifyPosition(
                                          accountId: widget.accountLogin,
                                          ticket: ticket,
                                          stopLoss: s,
                                          takeProfit: t,
                                        );
                                        if (result['success'] == false) {
                                          throw AuthApiException(
                                            result['message']?.toString() ?? 'MT5 rejected the modification.',
                                          );
                                        }
                                        await _loadChartPositions();
                                      }
                                      if (!ctx.mounted) return;
                                      setSheetState(() {
                                        submitting = false;
                                        resultSuccess = true;
                                        resultTitle = isPending ? 'Order Updated!' : 'Position Updated!';
                                        resultMessage = result['message']?.toString() ?? 'Trade settings updated.';
                                      });
                                    } catch (error) {
                                      if (!ctx.mounted) return;
                                      setSheetState(() {
                                        submitting = false;
                                        resultSuccess = false;
                                        resultTitle = 'Modify Rejected';
                                        resultMessage = error is AuthApiException
                                            ? error.message
                                            : error.toString().replaceFirst('Exception: ', '');
                                      });
                                    } finally {
                                      if (mounted) setState(() => _chartPositionBusyTickets.remove(ticket));
                                    }
                                  },
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 15),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: submitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                                  )
                                : const Text('Save changes', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      );
    } finally {
      priceController.dispose(); triggerController.dispose(); slController.dispose(); tpController.dispose();
      if (mounted) setState(() => _chartPositionBusyTickets.remove(ticket));
    }
  }

  Widget _buildPositionsTab(Color foreground, Color muted) {
    const tabs = ['Open', 'Pending', 'Closed'];
    final lists = [_openPositions, _pendingOrders, _closedPositions];
    final selectedRows = lists[_activePositionTab];
    final loading = _activePositionTab == 0 ? _positionsLoading : _otherPositionsLoading;
    final error = _activePositionTab == 0 ? _positionsError : _otherPositionsError;
    return Column(children: [
      Material(
        color: Theme.of(context).colorScheme.surface,
        child: Row(children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(child: Semantics(
              button: true,
              selected: _activePositionTab == i,
              label: '${tabs[i]} positions tab',
              child: InkWell(
                onTap: () {
                  setState(() => _activePositionTab = i);
                  if (i > 0 && (_pendingOrders.isEmpty || _closedPositions.isEmpty)) unawaited(_loadOtherPositionTabs());
                  if (i == 0) unawaited(_loadChartPositions());
                },
                child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 15),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(tabs[i], style: TextStyle(fontSize: 12, fontWeight: _activePositionTab == i ? FontWeight.w800 : FontWeight.w500, color: _activePositionTab == i ? Theme.of(context).colorScheme.primary : muted)),
                  const SizedBox(height: 7),
                  Container(height: 2.5, width: 30, decoration: BoxDecoration(color: _activePositionTab == i ? Theme.of(context).colorScheme.primary : Colors.transparent, borderRadius: BorderRadius.circular(4))),
                ]),
                ),
              ),
            )),
        ]),
      ),
      Expanded(child: loading
        ? _buildPositionsSkeleton()
        : error != null
          ? Center(child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.cloud_off_rounded, size: 34),
                const SizedBox(height: 10),
                Text('Unable to load ${tabs[_activePositionTab].toLowerCase()}', style: TextStyle(color: foreground, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(error, textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
                OutlinedButton.icon(onPressed: _activePositionTab == 0 ? _loadChartPositions : _loadOtherPositionTabs, icon: const Icon(Icons.refresh), label: const Text('Retry')),
              ]),
            ))
          : selectedRows.isEmpty
            ? const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _ChartPositionsEmptyIllustration(),
                    SizedBox(height: 2),
                    Text(
                      'No Data',
                      style: TextStyle(
                        color: Color(0xFF9AAAC2),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              )
            : RefreshIndicator(
                onRefresh: _activePositionTab == 0 ? _loadChartPositions : _loadOtherPositionTabs,
                child: ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: selectedRows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final row = selectedRows[index];
                    final side = _positionValue(row, ['type', 'Type', 'side', 'trade_type', 'order_type', 'action'], fallback: tabs[_activePositionTab]);
                    final symbol = _positionValue(row, ['symbol', 'Symbol'], fallback: _activeSymbol);
                    final volume = _positionValue(row, ['volume', 'Volume', 'lots', 'size', 'amount']);
                    final price = _positionValue(row, ['price_open', 'open_price', 'openPrice', 'price', 'entry_price']);
                    final raw = row['profit'] ?? row['Profit'] ?? row['floating_profit'] ?? row['pnl'] ?? row['amount'];
                    final value = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
                    final isBuy = side.toLowerCase().contains('buy') || side == '0';
                    return _buildChartPositionCard(
                      row: row,
                      tabIndex: _activePositionTab,
                      symbol: symbol,
                      side: side,
                      volume: volume,
                      price: price,
                      profit: value,
                      foreground: foreground,
                      muted: muted,
                    );
                  },
                ),
              )),
    ]);
  }

  Widget _buildPositionsSkeleton() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF162238) : Colors.white;
    final borderColor = isDark ? const Color(0xFF223452) : const Color(0xFFE2E7EF);
    return AppSkeletonizer(
      enabled: true,
      child: ListView.separated(
        padding: const EdgeInsets.all(12),
        itemCount: 4,
        separatorBuilder: (_, __) => const SizedBox(height: 9),
        itemBuilder: (context, index) => Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(width: 72, height: 15, color: Colors.grey),
                  Container(width: 58, height: 22, color: Colors.grey),
                ],
              ),
              const SizedBox(height: 13),
              Container(width: 138, height: 12, color: Colors.grey),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: Container(height: 12, color: Colors.grey)),
                  const SizedBox(width: 18),
                  Expanded(child: Container(height: 12, color: Colors.grey)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String get _drawingStorageKey => 'chart_drawings_${widget.accountLogin}_${_activeSymbol}_$_timeframe';

  Future<void> _loadDrawings() async {
    final generation = _contextGeneration;
    final storageKey = _drawingStorageKey;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      final decoded = raw == null ? <dynamic>[] : jsonDecode(raw) as List<dynamic>;
      final loaded = decoded.whereType<Map>().map((item) => _ChartDrawing.fromJson(item.cast<String, dynamic>())).toList();
      if (!mounted || generation != _contextGeneration || storageKey != _drawingStorageKey) return;
      setState(() {
        _drawings..clear()..addAll(loaded);
        _selectedDrawingIndex = null;
      });
    } catch (_) {
      // Invalid local annotations must not block the live chart.
    }
  }

  Future<void> _saveDrawings() async {
    final storageKey = _drawingStorageKey;
    final payload = jsonEncode(_drawings.map((d) => d.toJson()).toList());
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, payload);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Unable to save chart drawings on this device.')));
    }
  }

  void _appendDrawing(_ChartDrawing drawing) {
    setState(() {
      _drawings.add(drawing);
      _selectedDrawingIndex = _drawings.length - 1;
    });
    unawaited(_saveDrawings());
  }

  void _removeLastDrawing() {
    if (_drawings.isEmpty) return;
    setState(() { _drawings.removeLast(); _selectedDrawingIndex = null; });
    unawaited(_saveDrawings());
  }

  void _deleteSelectedDrawing() {
    final index = _selectedDrawingIndex;
    if (index == null || index < 0 || index >= _drawings.length) return;
    setState(() { _drawings.removeAt(index); _selectedDrawingIndex = null; });
    unawaited(_saveDrawings());
  }

  void _showDrawingProperties() {
    final index = _selectedDrawingIndex;
    if (index == null || index < 0 || index >= _drawings.length) return;
    var drawing = _drawings[index];
    const palette = <Color>[
      Color(0xFF3B82F6),
      Color(0xFFD4A017),
      Color(0xFF16A36A),
      Color(0xFFE34D59),
      Color(0xFF8B5CF6),
      Color(0xFFE879F9),
      Color(0xFF94A3B8),
      Color(0xFFFFFFFF),
    ];
    final typeLabel = switch (drawing.type) {
      _DrawingTool.horizontal => 'Horizontal line',
      _DrawingTool.trendline => 'Trendline',
      _DrawingTool.fibonacci => 'Fibonacci retracement',
      _DrawingTool.none => 'Drawing',
    };
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refreshSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        typeLabel,
                        style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Switch(
                      value: drawing.visible,
                      onChanged: (value) {
                        drawing = drawing.copyWith(visible: value);
                        _updateDrawing(index, drawing);
                        refreshSheet(() {});
                      },
                    ),
                    const Text('Visible'),
                  ],
                ),
                const SizedBox(height: 10),
                Text('Line color', style: Theme.of(sheetContext).textTheme.labelLarge),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: palette.map((color) => InkWell(
                    onTap: () {
                      drawing = drawing.copyWith(colorValue: color.toARGB32());
                      _updateDrawing(index, drawing);
                      refreshSheet(() {});
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: drawing.colorValue == color.toARGB32()
                              ? Theme.of(sheetContext).colorScheme.primary
                              : Theme.of(sheetContext).dividerColor,
                          width: drawing.colorValue == color.toARGB32() ? 3 : 1,
                        ),
                      ),
                    ),
                  )).toList(),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(child: Text('Line width')),
                    Text('${drawing.lineWidth.toStringAsFixed(1)} px'),
                  ],
                ),
                Slider(
                  min: 1,
                  max: 5,
                  divisions: 8,
                  value: drawing.lineWidth.clamp(1, 5).toDouble(),
                  onChanged: (value) {
                    drawing = drawing.copyWith(lineWidth: value);
                    _updateDrawing(index, drawing);
                    refreshSheet(() {});
                  },
                ),
                const SizedBox(height: 4),
                Text('Line style', style: Theme.of(sheetContext).textTheme.labelLarge),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 0, label: Text('Solid')),
                    ButtonSegment(value: 1, label: Text('Dash')),
                    ButtonSegment(value: 2, label: Text('Dot')),
                  ],
                  selected: {drawing.lineStyle.clamp(0, 2)},
                  onSelectionChanged: (values) {
                    drawing = drawing.copyWith(lineStyle: values.first);
                    _updateDrawing(index, drawing);
                    refreshSheet(() {});
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _deleteSelectedDrawing();
                        },
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('Delete'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        child: const Text('Done'),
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

  void _showDrawingManager() {
    if (_drawings.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No chart drawings yet. Add a line or Fibonacci tool first.')),
      );
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, refreshSheet) {
          final theme = Theme.of(sheetContext);
          String description(_ChartDrawing drawing) {
            final price = drawing.price1.toStringAsFixed(_priceDigits);
            switch (drawing.type) {
              case _DrawingTool.horizontal:
                return 'Price $price';
              case _DrawingTool.trendline:
                return '${drawing.price1.toStringAsFixed(_priceDigits)} → ${drawing.price2.toStringAsFixed(_priceDigits)}';
              case _DrawingTool.fibonacci:
                return 'Range ${drawing.price1.toStringAsFixed(_priceDigits)} – ${drawing.price2.toStringAsFixed(_priceDigits)}';
              case _DrawingTool.none:
                return 'Chart annotation';
            }
          }

          String title(_ChartDrawing drawing) => switch (drawing.type) {
            _DrawingTool.horizontal => 'Horizontal line',
            _DrawingTool.trendline => 'Trendline',
            _DrawingTool.fibonacci => 'Fibonacci retracement',
            _DrawingTool.none => 'Drawing',
          };

          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16, 4, 16, MediaQuery.of(sheetContext).viewInsets.bottom + 20,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(sheetContext).size.height * 0.72,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Drawing objects',
                            style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text('${_drawings.length} objects', style: theme.textTheme.labelMedium),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Manage visibility, selection and appearance of chart annotations.',
                      style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 10),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: _drawings.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (rowContext, index) {
                          final drawing = _drawings[index];
                          final selected = _selectedDrawingIndex == index;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                            leading: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                color: drawing.color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                drawing.type == _DrawingTool.horizontal
                                    ? Icons.horizontal_rule_rounded
                                    : drawing.type == _DrawingTool.trendline
                                        ? Icons.show_chart_rounded
                                        : Icons.stacked_line_chart_rounded,
                                color: drawing.color,
                                size: 19,
                              ),
                            ),
                            title: Text(
                              title(drawing),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                            ),
                            subtitle: Text(
                              description(drawing),
                              style: theme.textTheme.bodySmall,
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: drawing.visible ? 'Hide drawing' : 'Show drawing',
                                              padding: EdgeInsets.zero,
                                  onPressed: () {
                                    _updateDrawing(index, drawing.copyWith(visible: !drawing.visible));
                                    refreshSheet(() {});
                                  },
                                  icon: Icon(
                                    drawing.visible ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                                    size: 19,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Edit drawing appearance',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    setState(() => _selectedDrawingIndex = index);
                                    Navigator.pop(sheetContext);
                                    WidgetsBinding.instance.addPostFrameCallback((_) {
                                      if (mounted) _showDrawingProperties();
                                    });
                                  },
                                  icon: const Icon(Icons.tune_rounded, size: 19),
                                ),
                                IconButton(
                                  tooltip: 'Delete drawing',
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () {
                                    setState(() {
                                      _drawings.removeAt(index);
                                      if (_selectedDrawingIndex == index) {
                                        _selectedDrawingIndex = null;
                                      } else if (_selectedDrawingIndex != null &&
                                          _selectedDrawingIndex! > index) {
                                        _selectedDrawingIndex = _selectedDrawingIndex! - 1;
                                      }
                                    });
                                    unawaited(_saveDrawings());
                                    if (_drawings.isEmpty) {
                                      Navigator.pop(sheetContext);
                                    } else {
                                      refreshSheet(() {});
                                    }
                                  },
                                  icon: const Icon(Icons.delete_outline_rounded, size: 19),
                                ),
                              ],
                            ),
                            selected: selected,
                            onTap: () {
                              setState(() => _selectedDrawingIndex = index);
                              Navigator.pop(sheetContext);
                            },
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              setState(() {
                                _drawings.clear();
                                _selectedDrawingIndex = null;
                              });
                              unawaited(_saveDrawings());
                              Navigator.pop(sheetContext);
                            },
                            icon: const Icon(Icons.delete_sweep_outlined),
                            label: const Text('Clear all'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.pop(sheetContext),
                            child: const Text('Done'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  void _updateDrawing(int index, _ChartDrawing drawing) {
    if (index < 0 || index >= _drawings.length) return;
    setState(() => _drawings[index] = drawing);
    unawaited(_saveDrawings());
  }

  Future<void> _toggleFullscreen() async {
    final next = !_fullscreen;
    setState(() => _fullscreen = next);
    if (next) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  void _handleWsConnectionChanged() {
    final connected = _ws.connectionState.value;
    final reconnected = connected && !_wasWsConnected;
    _wasWsConnected = connected;
    if (reconnected && mounted) {
      _ws.sendJson(<String, dynamic>{
        'type': 'symbols_subscribe',
        'account_id': widget.accountLogin,
        'symbols': <String>[_activeSymbol],
      });
      unawaited(_loadHistory(silent: true));
      unawaited(_loadChartPositions());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_resumeChartSync());
    }
  }

  Future<void> _resumeChartSync() async {
    await _startLiveSubscription();
    if (!mounted) return;
    await Future.wait<void>(<Future<void>>[
      _loadHistory(silent: true),
      _loadChartPositions(),
    ]);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ws.connectionState.removeListener(_handleWsConnectionChanged);
    AppNotificationCenter.instance.portfolioPositionsNotifier.removeListener(_applyLivePortfolioPositions);
    if (_fullscreen) {
      SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _activeRequestId = null;
    _quoteUiTimer?.cancel();
    _quoteUiTimer = null;
    _quoteHealthTimer?.cancel();
    _quoteHealthTimer = null;
    _chartQuoteRevision.dispose();
    _chartCandleRevision.dispose();
    _chartLiveBid.dispose();
    _chartLiveAsk.dispose();
    _subscription?.cancel();
    _ws.sendJson(<String, dynamic>{'type': 'symbols_unsubscribe'});
    super.dispose();
    _symbolSearchController.dispose();
    _quickLotController.dispose();
    _orderVolumeController.dispose();
    _orderPriceController.dispose();
    _orderTriggerController.dispose();
    _orderSlController.dispose();
    _orderTpController.dispose();
    if (widget.symbolPickerController?._open == _showSymbolPicker) widget.symbolPickerController?._open = null;
  }

  ({double min, double? max, double step}) _chartVolumeSpecs() {
    final spec = _symbolMarketDetails['specification'] is Map
        ? (_symbolMarketDetails['specification'] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    double? specLots(String key) {
      final raw = spec[key];
      final units = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
      return units == null ? null : units / 10000;
    }
    final minVolume = specLots('minimum_volume') ?? 0.01;
    final maxVolume = specLots('maximum_volume');
    final step = specLots('volume_step') ?? 0.01;
    return (min: minVolume, max: maxVolume, step: step > 0 ? step : 0.01);
  }

  void _stepQuickLot(int direction) {
    final specs = _chartVolumeSpecs();
    final current = double.tryParse(_quickLotController.text.trim()) ?? specs.min;
    var next = current + direction * specs.step;
    next = (next / specs.step).round() * specs.step;
    next = next.clamp(specs.min, specs.max ?? 1000.0).toDouble();
    final stepText = specs.step.toString();
    final decimals = stepText.contains('.') ? stepText.split('.')[1].length.clamp(2, 4) : 2;
    _quickLotController.text = next.toStringAsFixed(decimals);
    FocusScope.of(context).unfocus();
  }

  Future<void> _placeDirectChartOrder(String side) async {
    if (_placingChartOrder) return;
    if (_isChartInvestorAccount) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Investor accounts are view-only and cannot place trades.')),
      );
      return;
    }
    if (_bid == null || _ask == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Waiting for live market price before placing an order.')),
      );
      return;
    }
    final specs = _chartVolumeSpecs();
    final lotSize = double.tryParse(_quickLotController.text.trim());
    if (lotSize == null || !lotSize.isFinite || lotSize <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid lot size.')),
      );
      return;
    }
    if (lotSize < specs.min) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Minimum lot size is ${specs.min.toStringAsFixed(2)}.')),
      );
      return;
    }
    if (specs.max != null && lotSize > specs.max!) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Maximum lot size is ${specs.max!.toStringAsFixed(2)}.')),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    final generation = _contextGeneration;
    final accountLogin = widget.accountLogin;
    final symbol = _activeSymbol;
    setState(() {
      _placingChartOrder = true;
      _placingChartSide = side;
    });
    bool? resultSuccess;
    var resultTitle = '';
    var resultMessage = '';
    try {
      final result = await AuthApi.instance.placeMarketOrder(
        accountId: accountLogin,
        symbol: symbol,
        side: side,
        volume: lotSize,
        stopLoss: 0,
        takeProfit: 0,
      );
      if (result['success'] == false) {
        throw AuthApiException(result['message']?.toString() ?? 'MT5 rejected the order.');
      }
      if (!mounted || generation != _contextGeneration) return;
      await _loadChartPositions();
      resultSuccess = true;
      resultTitle = 'Order Successful!';
      resultMessage =
          '${side.toUpperCase()} ${lotSize.toStringAsFixed(2)} lots of $symbol\n${result['message']?.toString() ?? 'Order request accepted by MT5.'}';
    } catch (error) {
      if (!mounted || generation != _contextGeneration) return;
      resultSuccess = false;
      resultTitle = 'Order Rejected';
      resultMessage = error.toString().replaceFirst('Exception: ', '').replaceFirst('Bad state: ', '');
    } finally {
      if (mounted && generation == _contextGeneration) {
        setState(() {
          _placingChartOrder = false;
    _crosshairToolActive = false;
    _orderSheetVisible = false;
    _orderSheetStage = 0;
    _orderProtectionMode = 'price';
    _orderSheetSubmitting = false;
    _orderSheetSubmittingSide = null;
    _orderSheetResultSuccess = null;
    _orderSheetValidationError = null;
    _pendingOrderPreview = null;
          _placingChartSide = null;
        });
      }
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(sheetContext).padding.bottom + 24,
        ),
        child: _buildTradeResultContent(
          sheetContext: sheetContext,
          success: resultSuccess!,
          title: resultTitle,
          message: resultMessage,
        ),
      ),
    );
  }

  static const List<({String key, String label})> _orderSheetTypes = <({String key, String label})>[
    (key: 'market', label: 'Market Execution'),
    (key: 'buy_limit', label: 'Buy Limit'),
    (key: 'sell_limit', label: 'Sell Limit'),
    (key: 'buy_stop', label: 'Buy Stop'),
    (key: 'sell_stop', label: 'Sell Stop'),
    (key: 'buy_stop_limit', label: 'Buy Stop Limit'),
    (key: 'sell_stop_limit', label: 'Sell Stop Limit'),
  ];

  void _syncOrderSheetChartPreview(String typeKey) {
    if (!mounted) return;
    final specs = _chartVolumeSpecs();
    final parsedSl = double.tryParse(_orderSlController.text.trim());
    final parsedTp = double.tryParse(_orderTpController.text.trim());
    final hasSl = parsedSl != null && parsedSl.isFinite && parsedSl > 0;
    final hasTp = parsedTp != null && parsedTp.isFinite && parsedTp > 0;
    if (typeKey == 'market') {
      if (!hasSl && !hasTp) {
        if (_pendingOrderPreview != null) {
          setState(() => _pendingOrderPreview = null);
        }
        return;
      }
      final parsedLot = double.tryParse(_orderVolumeController.text.trim()) ?? specs.min;
      final next = _ChartPendingOrderPreview(
        orderType: typeKey,
        label: 'Market',
        volume: parsedLot,
        price: 0,
        sl: hasSl ? parsedSl : null,
        tp: hasTp ? parsedTp : null,
        isBuy: true,
      );
      if (_pendingOrderPreview != next) {
        setState(() => _pendingOrderPreview = next);
      }
      return;
    }
    final parsedPrice = double.tryParse(_orderPriceController.text.trim());
    if (parsedPrice == null || !parsedPrice.isFinite || parsedPrice <= 0) return;
    final parsedLot = double.tryParse(_orderVolumeController.text.trim()) ?? specs.min;
    final parsedTrigger = (typeKey == 'buy_stop_limit' || typeKey == 'sell_stop_limit')
        ? double.tryParse(_orderTriggerController.text.trim())
        : null;
    final label = _orderSheetTypes.firstWhere((e) => e.key == typeKey).label;
    final next = _ChartPendingOrderPreview(
      orderType: typeKey,
      label: label,
      volume: parsedLot,
      price: parsedPrice,
      triggerPrice: parsedTrigger != null && parsedTrigger > 0 ? parsedTrigger : null,
      sl: hasSl ? parsedSl : null,
      tp: hasTp ? parsedTp : null,
      isBuy: typeKey.startsWith('buy'),
    );
    if (_pendingOrderPreview != next) {
      setState(() => _pendingOrderPreview = next);
    }
  }

  void _setPendingPreviewLevel(String field, double price) {
    if (!mounted || !_orderSheetVisible || _orderSheetSubmitting) return;
    final formatted = price.toStringAsFixed(_priceDigits);
    switch (field) {
      case 'sl':
        _orderSlController.text = formatted;
      case 'tp':
        _orderTpController.text = formatted;
      case 'price':
        _orderPriceController.text = formatted;
      case 'triggerPrice':
        _orderTriggerController.text = formatted;
    }
    _syncOrderSheetChartPreview(_orderSheetType);
  }

  void _closeOrderEntrySheet() {
    if (!mounted || _orderSheetSubmitting) return;
    setState(() {
      _orderSheetVisible = false;
      _orderSheetStage = 0;
      _orderProtectionMode = 'price';
      _orderSheetValidationError = null;
      _orderSheetResultSuccess = null;
      _pendingOrderPreview = null;
    });
  }

  void _openOrderEntrySheet() {
    if (_placingChartOrder) return;
    if (_orderSheetVisible) {
      _closeOrderEntrySheet();
      return;
    }
    if (_isChartInvestorAccount) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Investor accounts are view-only and cannot place trades.')),
      );
      return;
    }
    final specs = _chartVolumeSpecs();
    _orderVolumeController.text = _quickLotController.text.trim().isNotEmpty
        ? _quickLotController.text.trim()
        : specs.min.toStringAsFixed(2);
    _orderPriceController.clear();
    _orderTriggerController.clear();
    _orderSlController.clear();
    _orderTpController.clear();
    setState(() {
      _selectedChartPosition = null;
      _orderSheetVisible = true;
      _orderSheetStage = 0;
      _orderProtectionMode = 'price';
      _orderSheetType = 'market';
      _orderSheetSubmitting = false;
      _orderSheetSubmittingSide = null;
      _orderSheetValidationError = null;
      _orderSheetResultSuccess = null;
      _orderSheetResultTitle = '';
      _orderSheetResultMessage = '';
      _orderSheetDragDy = 0.0;
      _orderSheetDragHandled = false;
      _pendingOrderPreview = null;
    });
  }

  Widget _buildInlineOrderEntrySheet(BuildContext sheetContext, {double? availableHeight}) {
    final generation = _contextGeneration;
    final accountLogin = widget.accountLogin;
    final symbol = _activeSymbol;
    final specs = _chartVolumeSpecs();
    final volumeController = _orderVolumeController;
    final priceController = _orderPriceController;
    final triggerController = _orderTriggerController;
    final slController = _orderSlController;
    final tpController = _orderTpController;
    const orderTypes = _orderSheetTypes;
    final selectedType = _orderSheetType;
    final stage = _orderSheetStage;
    final isCollapsed = stage == 0;
    final isFullExpanded = stage == 2;
    final submitting = _orderSheetSubmitting;
    final submittingSide = _orderSheetSubmittingSide;
    final validationError = _orderSheetValidationError;
    final resultSuccess = _orderSheetResultSuccess;
    final resultTitle = _orderSheetResultTitle;
    final resultMessage = _orderSheetResultMessage;

    void syncChartPreview(String typeKey) => _syncOrderSheetChartPreview(typeKey);

    void toggleProtectionLine({required bool isSl}) {
      final ctrl = isSl ? slController : tpController;
      if (ctrl.text.trim().isNotEmpty) {
        setState(() => ctrl.clear());
        syncChartPreview(selectedType);
        return;
      }
      final bid = _bid ?? (_candles.isNotEmpty ? _candles.last.close : 0.0);
      final ask = _ask ?? bid;
      final base = double.tryParse(priceController.text.trim()) ?? (selectedType.startsWith('sell') ? bid : ask);
      if (base <= 0) return;
      final spread = (ask - bid).abs();
      final pointStep = math.pow(10, -_priceDigits).toDouble();
      final offset = math.max(pointStep * 80, spread * 4);
      final isBuySide = selectedType == 'market' || selectedType.startsWith('buy');
      final levelPrice = isSl
          ? (isBuySide ? base - offset : base + offset)
          : (isBuySide ? base + offset : base - offset);
      setState(() => ctrl.text = levelPrice.toStringAsFixed(_priceDigits));
      syncChartPreview(selectedType);
    }

    void prefillPendingPrice(String typeKey) {
      final bid = _bid ?? (_candles.isNotEmpty ? _candles.last.close : 0.0);
      final ask = _ask ?? bid;
      if (bid <= 0) return;
      final spread = (ask - bid).abs();
      final pointStep = math.pow(10, -_priceDigits).toDouble();
      final offset = math.max(pointStep * 50, spread * 3);
      final suggested = switch (typeKey) {
        'buy_limit' || 'sell_stop' => bid - offset,
        'sell_limit' || 'buy_stop' => ask + offset,
        'buy_stop_limit' => ask + offset,
        'sell_stop_limit' => bid - offset,
        _ => ask,
      };
      priceController.text = suggested.toStringAsFixed(_priceDigits);
      if (typeKey == 'buy_stop_limit') {
        triggerController.text = (bid - offset * 0.5).toStringAsFixed(_priceDigits);
      } else if (typeKey == 'sell_stop_limit') {
        triggerController.text = (ask + offset * 0.5).toStringAsFixed(_priceDigits);
      }
    }

    final theme = Theme.of(sheetContext);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isMarket = selectedType == 'market';
    final isStopLimit = selectedType == 'buy_stop_limit' || selectedType == 'sell_stop_limit';
    final activeLabel = orderTypes.firstWhere((e) => e.key == selectedType).label;
    final description = (_symbolMarketDetails['description'] ?? '').toString();
    final maxSliderLot = math.min(specs.max ?? 10.0, math.max(specs.min * 20, 5.0));
    final currentLot = (double.tryParse(volumeController.text.trim()) ?? specs.min)
        .clamp(specs.min, maxSliderLot)
        .toDouble();

    void expandSheet() {
      if (_orderSheetStage == 0) {
        setState(() => _orderSheetStage = 1);
      }
    }

    Future<void> submitOrder({String? marketSide}) async {
      final lot = double.tryParse(volumeController.text.trim());
      if (lot == null || !lot.isFinite || lot <= 0) {
        setState(() {
          _orderSheetValidationError = 'Enter a valid lot size.';
          if (_orderSheetStage == 0) _orderSheetStage = 1;
        });
        return;
      }
      if (lot < specs.min) {
        setState(() {
          _orderSheetValidationError = 'Minimum lot size is ${specs.min.toStringAsFixed(2)}.';
          if (_orderSheetStage == 0) _orderSheetStage = 1;
        });
        return;
      }
      if (specs.max != null && lot > specs.max!) {
        setState(() {
          _orderSheetValidationError = 'Maximum lot size is ${specs.max!.toStringAsFixed(2)}.';
          if (_orderSheetStage == 0) _orderSheetStage = 1;
        });
        return;
      }
      final sl = slController.text.trim().isEmpty ? 0.0 : double.tryParse(slController.text.trim());
      final tp = tpController.text.trim().isEmpty ? 0.0 : double.tryParse(tpController.text.trim());
      if (sl == null || tp == null || !sl.isFinite || !tp.isFinite || sl < 0 || tp < 0) {
        setState(() {
          _orderSheetValidationError = 'Stop Loss and Take Profit must be non-negative.';
          if (_orderSheetStage == 0) _orderSheetStage = 1;
        });
        return;
      }
      double? pendingPrice;
      double? stopLimitPrice;
      if (!isMarket) {
        pendingPrice = double.tryParse(priceController.text.trim());
        if (pendingPrice == null || !pendingPrice.isFinite || pendingPrice <= 0) {
          setState(() {
            _orderSheetValidationError = 'Enter a valid pending order price.';
            if (_orderSheetStage == 0) _orderSheetStage = 1;
          });
          return;
        }
        if (isStopLimit) {
          stopLimitPrice = double.tryParse(triggerController.text.trim());
          if (stopLimitPrice == null || !stopLimitPrice.isFinite || stopLimitPrice <= 0) {
            setState(() {
              _orderSheetValidationError = 'Enter a valid Stop Limit price.';
              if (_orderSheetStage == 0) _orderSheetStage = 1;
            });
            return;
          }
        }
      }
      setState(() {
        _orderSheetValidationError = null;
        _orderSheetSubmitting = true;
        _orderSheetSubmittingSide = marketSide ?? selectedType;
        if (_orderSheetStage == 0) _orderSheetStage = 1;
        if (generation == _contextGeneration) {
          _placingChartOrder = true;
        }
      });
      try {
        Map<String, dynamic> result;
        if (isMarket) {
          result = await AuthApi.instance.placeMarketOrder(
            accountId: accountLogin,
            symbol: symbol,
            side: marketSide!,
            volume: lot,
            stopLoss: sl,
            takeProfit: tp,
          );
          if (result['success'] == false) {
            throw AuthApiException(result['message']?.toString() ?? 'MT5 rejected the order.');
          }
          await _loadChartPositions();
        } else {
          result = await AuthApi.instance.placePendingOrder(
            accountId: accountLogin,
            symbol: symbol,
            orderType: selectedType,
            volume: lot,
            price: pendingPrice!,
            triggerPrice: stopLimitPrice,
            stopLoss: sl,
            takeProfit: tp,
          );
          if (result['success'] == false) {
            throw AuthApiException(result['message']?.toString() ?? 'MT5 rejected the pending order.');
          }
          await _loadOtherPositionTabs();
        }
        if (!mounted || generation != _contextGeneration) return;
        setState(() {
          _orderSheetSubmitting = false;
          _orderSheetSubmittingSide = null;
          _orderSheetResultSuccess = true;
          _orderSheetResultTitle = 'Order Successful!';
          _orderSheetResultMessage = isMarket
              ? '${marketSide!.toUpperCase()} ${lot.toStringAsFixed(2)} lots of $symbol\n${result['message']?.toString() ?? 'Order accepted by MT5.'}'
              : '$activeLabel ${lot.toStringAsFixed(2)} lots of $symbol @ ${pendingPrice!.toStringAsFixed(_priceDigits)}\n${result['message']?.toString() ?? 'Pending order accepted by MT5.'}';
        });
      } catch (error) {
        if (!mounted || generation != _contextGeneration) return;
        setState(() {
          _orderSheetSubmitting = false;
          _orderSheetSubmittingSide = null;
          _orderSheetResultSuccess = false;
          _orderSheetResultTitle = 'Order Rejected';
          _orderSheetResultMessage = error.toString().replaceFirst('Exception: ', '').replaceFirst('Bad state: ', '');
        });
      } finally {
        if (mounted && generation == _contextGeneration) {
          setState(() => _placingChartOrder = false);
        }
      }
    }

    final pointStep = math.pow(10, -_priceDigits).toDouble();

    void stepField(TextEditingController ctrl, int dir, double stepSize, {int? digits, double minVal = 0}) {
      final base = double.tryParse(ctrl.text.trim()) ??
          (_bid ?? (_candles.isNotEmpty ? _candles.last.close : 0.0));
      final next = math.max(minVal, base + dir * stepSize);
      setState(() => ctrl.text = next.toStringAsFixed(digits ?? _priceDigits));
      syncChartPreview(selectedType);
    }

    Widget buildStepperArrows(VoidCallback onUp, VoidCallback onDown) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: submitting ? null : onUp,
            child: Icon(Icons.keyboard_arrow_up_rounded, size: 15, color: scheme.onSurfaceVariant),
          ),
          InkWell(
            onTap: submitting ? null : onDown,
            child: Icon(Icons.keyboard_arrow_down_rounded, size: 15, color: scheme.onSurfaceVariant),
          ),
        ],
      );
    }

    Widget buildPriceRowCard({
      required String label,
      required TextEditingController controller,
      required double stepSize,
      int? digits,
      double minVal = 0,
    }) {
      return Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
        ),
        child: Row(
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: controller,
                enabled: !submitting,
                textAlign: TextAlign.right,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                decoration: const InputDecoration(
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (_) => syncChartPreview(selectedType),
              ),
            ),
            const SizedBox(width: 6),
            buildStepperArrows(
              () => stepField(controller, 1, stepSize, digits: digits, minVal: minVal),
              () => stepField(controller, -1, stepSize, digits: digits, minVal: minVal),
            ),
          ],
        ),
      );
    }

    return Material(
      color: scheme.surface,
      elevation: 12,
      shadowColor: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) {
          _orderSheetDragDy = 0;
          _orderSheetDragHandled = false;
        },
        onVerticalDragUpdate: (details) {
          _orderSheetDragDy += details.delta.dy;
          if (!_orderSheetDragHandled && _orderSheetDragDy < -18 && stage < 2 && resultSuccess == null) {
            _orderSheetDragHandled = true;
            setState(() => _orderSheetStage = math.min(2, _orderSheetStage + 1));
          } else if (!_orderSheetDragHandled && _orderSheetDragDy > 18 && stage > 0 && !submitting && resultSuccess == null) {
            _orderSheetDragHandled = true;
            setState(() => _orderSheetStage = math.max(0, _orderSheetStage - 1));
          } else if (!_orderSheetDragHandled && _orderSheetDragDy > 26 && stage == 0 && !submitting) {
            _orderSheetDragHandled = true;
            _closeOrderEntrySheet();
          }
        },
        onVerticalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (!_orderSheetDragHandled) {
            if ((_orderSheetDragDy < -24 || velocity < -250) && stage < 2 && resultSuccess == null) {
              setState(() => _orderSheetStage = math.min(2, _orderSheetStage + 1));
            } else if (_orderSheetDragDy > 20 || velocity > 200) {
              if (!submitting) {
                if (stage > 0 && resultSuccess == null) {
                  setState(() => _orderSheetStage = math.max(0, _orderSheetStage - 1));
                } else {
                  _closeOrderEntrySheet();
                }
              }
            }
          }
          _orderSheetDragDy = 0;
          _orderSheetDragHandled = false;
        },
        child: Container(
          decoration: BoxDecoration(
            borderRadius: isFullExpanded && resultSuccess == null
                ? BorderRadius.zero
                : const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border(top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35))),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: (isFullExpanded && resultSuccess == null && availableHeight != null)
                  ? availableHeight
                  : MediaQuery.of(sheetContext).size.height * 0.78,
            ),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeInOutCubic,
                alignment: Alignment.topCenter,
                child: resultSuccess != null
                    ? Padding(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          14,
                          20,
                          MediaQuery.of(sheetContext).padding.bottom + 16,
                        ),
                        child: _buildTradeResultContent(
                          sheetContext: sheetContext,
                          success: resultSuccess,
                          title: resultTitle,
                          message: resultMessage,
                          onDone: _closeOrderEntrySheet,
                          onRetry: () => setState(() {
                            _orderSheetResultSuccess = null;
                            _orderSheetSubmitting = false;
                          }),
                        ),
                      )
                    : Padding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          8,
                          16,
                          MediaQuery.of(sheetContext).padding.bottom + (isCollapsed ? 6 : 12),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                          Center(
                            child: Container(
                              width: 38,
                              height: 4,
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF334B6E) : const Color(0xFFE2E8F0),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      symbol,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                                    ),
                                    if (!isCollapsed && description.isNotEmpty)
                                      Text(
                                        description,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                                      ),
                                  ],
                                ),
                              ),
                              if (!isCollapsed) ...[
                                ValueListenableBuilder<int>(
                                  valueListenable: _chartQuoteRevision,
                                  builder: (context, _, _) => Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _bid?.toStringAsFixed(_priceDigits) ?? '—',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF3B82F6),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        _ask?.toStringAsFixed(_priceDigits) ?? '—',
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFFE34D59),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                              ] else ...[
                              GestureDetector(
                                onTap: submitting ? null : () => toggleProtectionLine(isSl: true),
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: slController.text.trim().isNotEmpty
                                        ? const Color(0xFFF59E0B).withValues(alpha: 0.18)
                                        : null,
                                    border: Border.all(
                                      color: slController.text.trim().isNotEmpty
                                          ? const Color(0xFFF59E0B)
                                          : const Color(0xFFF59E0B).withValues(alpha: 0.6),
                                    ),
                                  ),
                                  child: const Text(
                                    'SL',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFF59E0B),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: submitting ? null : () => toggleProtectionLine(isSl: false),
                                child: Container(
                                  width: 28,
                                  height: 28,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: tpController.text.trim().isNotEmpty
                                        ? const Color(0xFF16A36A).withValues(alpha: 0.18)
                                        : null,
                                    border: Border.all(
                                      color: tpController.text.trim().isNotEmpty
                                          ? const Color(0xFF16A36A)
                                          : const Color(0xFF16A36A).withValues(alpha: 0.6),
                                    ),
                                  ),
                                  child: const Text(
                                    'TP',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF16A36A),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                icon: Icon(Icons.arrow_forward_rounded, size: 20, color: scheme.primary),
                                onPressed: submitting ? null : expandSheet,
                              ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            height: 30,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: orderTypes.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 16),
                              itemBuilder: (context, index) {
                                final item = orderTypes[index];
                                final selected = item.key == selectedType;
                                return GestureDetector(
                                  onTap: submitting
                                      ? null
                                      : () {
                                          setState(() {
                                            _orderSheetType = item.key;
                                            _orderSheetValidationError = null;
                                            if (item.key != 'market') {
                                              prefillPendingPrice(item.key);
                                            }
                                          });
                                          syncChartPreview(item.key);
                                        },
                                  child: Center(
                                    child: Text(
                                      item.label,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                                        color: selected ? scheme.primary : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          if (!isCollapsed) const SizedBox(height: 10),
                          if (!isCollapsed) ...[
                          Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  'Volume',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                const Spacer(),
                                SizedBox(
                                  width: 68,
                                  child: TextField(
                                    controller: volumeController,
                                    enabled: !submitting,
                                    textAlign: TextAlign.right,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                                    decoration: const InputDecoration(
                                      filled: false,
                                      border: InputBorder.none,
                                      enabledBorder: InputBorder.none,
                                      focusedBorder: InputBorder.none,
                                      isDense: true,
                                      contentPadding: EdgeInsets.zero,
                                    ),
                                    onChanged: (_) {
                                      setState(() {});
                                      syncChartPreview(selectedType);
                                    },
                                  ),
                                ),
                                const SizedBox(width: 6),
                                buildStepperArrows(
                                  () {
                                    final cur = double.tryParse(volumeController.text.trim()) ?? specs.min;
                                    final next = ((cur + specs.step).clamp(specs.min, specs.max ?? 1000.0)).toDouble();
                                    setState(() => volumeController.text = next.toStringAsFixed(2));
                                    syncChartPreview(selectedType);
                                  },
                                  () {
                                    final cur = double.tryParse(volumeController.text.trim()) ?? specs.min;
                                    final next = ((cur - specs.step).clamp(specs.min, specs.max ?? 1000.0)).toDouble();
                                    setState(() => volumeController.text = next.toStringAsFixed(2));
                                    syncChartPreview(selectedType);
                                  },
                                ),
                                Container(
                                  width: 1,
                                  height: 24,
                                  margin: const EdgeInsets.symmetric(horizontal: 10),
                                  color: scheme.outlineVariant.withValues(alpha: 0.45),
                                ),
                                Text(
                                  'Lots',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: scheme.onSurface),
                                ),
                              ],
                            ),
                          ),
                          SliderTheme(
                            data: SliderTheme.of(sheetContext).copyWith(
                              trackHeight: 2.5,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                            ),
                            child: Slider(
                              value: currentLot,
                              min: specs.min,
                              max: maxSliderLot,
                              onChanged: submitting
                                  ? null
                                  : (v) {
                                      final snapped = ((v / specs.step).round() * specs.step)
                                          .clamp(specs.min, maxSliderLot)
                                          .toDouble();
                                      setState(() => volumeController.text = snapped.toStringAsFixed(2));
                                      syncChartPreview(selectedType);
                                    },
                            ),
                          ),
                          if (!isMarket) ...[
                            buildPriceRowCard(
                              label: isStopLimit ? 'Stop Price' : 'Price',
                              controller: priceController,
                              stepSize: pointStep * 10,
                            ),
                            if (isStopLimit) ...[
                              const SizedBox(height: 8),
                              buildPriceRowCard(
                                label: 'Stop Limit Price',
                                controller: triggerController,
                                stepSize: pointStep * 10,
                              ),
                            ],
                            const SizedBox(height: 8),
                          ],
                          if (isFullExpanded) ...[
                            Container(
                              height: 34,
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(2),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                children: [
                                  for (final mode in const <({String key, String label})>[
                                    (key: 'price', label: 'Price'),
                                    (key: 'pips', label: 'Pips'),
                                    (key: 'usd', label: 'USD'),
                                  ])
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: submitting ? null : () => setState(() => _orderProtectionMode = mode.key),
                                        child: Container(
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                            color: _orderProtectionMode == mode.key
                                                ? scheme.primary.withValues(alpha: isDark ? 0.25 : 0.12)
                                                : Colors.transparent,
                                            borderRadius: BorderRadius.circular(6),
                                            border: _orderProtectionMode == mode.key
                                                ? Border.all(color: scheme.primary.withValues(alpha: 0.6))
                                                : null,
                                          ),
                                          child: Text(
                                            mode.label,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: _orderProtectionMode == mode.key ? FontWeight.w800 : FontWeight.w500,
                                              color: _orderProtectionMode == mode.key ? scheme.primary : scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                          Container(
                            height: 44,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.45)),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(color: const Color(0xFFE34D59).withValues(alpha: 0.75)),
                                        ),
                                        child: const Text(
                                          'SL',
                                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFFE34D59)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: TextField(
                                          controller: slController,
                                          enabled: !submitting,
                                          textAlign: TextAlign.right,
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                                          decoration: InputDecoration(
                                            hintText: '0',
                                            hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
                                            filled: false,
                                            border: InputBorder.none,
                                            enabledBorder: InputBorder.none,
                                            focusedBorder: InputBorder.none,
                                            isDense: true,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                          onChanged: (_) => syncChartPreview(selectedType),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      buildStepperArrows(
                                        () => stepField(slController, 1, pointStep * 10),
                                        () => stepField(slController, -1, pointStep * 10),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 24,
                                  margin: const EdgeInsets.symmetric(horizontal: 8),
                                  color: scheme.outlineVariant.withValues(alpha: 0.45),
                                ),
                                Expanded(
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(color: const Color(0xFF16A36A).withValues(alpha: 0.75)),
                                        ),
                                        child: const Text(
                                          'TP',
                                          style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF16A36A)),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: TextField(
                                          controller: tpController,
                                          enabled: !submitting,
                                          textAlign: TextAlign.right,
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                                          decoration: InputDecoration(
                                            hintText: '0',
                                            hintStyle: TextStyle(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
                                            filled: false,
                                            border: InputBorder.none,
                                            enabledBorder: InputBorder.none,
                                            focusedBorder: InputBorder.none,
                                            isDense: true,
                                            contentPadding: EdgeInsets.zero,
                                          ),
                                          onChanged: (_) => syncChartPreview(selectedType),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      buildStepperArrows(
                                        () => stepField(tpController, 1, pointStep * 10),
                                        () => stepField(tpController, -1, pointStep * 10),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (isFullExpanded)
                            Builder(builder: (context) {
                              final entryRef = isMarket
                                  ? (_bid ?? _ask ?? (_candles.isNotEmpty ? _candles.last.close : 0.0))
                                  : (double.tryParse(priceController.text.trim()) ??
                                      _bid ??
                                      (_candles.isNotEmpty ? _candles.last.close : 0.0));
                              final slVal = double.tryParse(slController.text.trim()) ?? 0.0;
                              final tpVal = double.tryParse(tpController.text.trim()) ?? 0.0;
                              String formatProtectionMeta(double levelPrice, {required bool isSl}) {
                                if (levelPrice <= 0 || entryRef <= 0) return '';
                                if (_orderProtectionMode == 'pips') {
                                  final pips = ((levelPrice - entryRef).abs() / (pointStep * 10));
                                  return '${pips.toStringAsFixed(1)} pips';
                                }
                                final tick = _symbolTickSize > 0 ? _symbolTickSize : pointStep;
                                final tickVal = _symbolTickValue;
                                double amount;
                                if (tickVal > 0) {
                                  amount = ((levelPrice - entryRef).abs() / tick) * tickVal * currentLot;
                                } else {
                                  final spec = _symbolMarketDetails['specification'] is Map
                                      ? (_symbolMarketDetails['specification'] as Map)
                                      : const {};
                                  final contract = double.tryParse(
                                        (_symbolMarketDetails['contract_size'] ?? spec['contract_size'] ?? '1').toString(),
                                      ) ??
                                      1.0;
                                  amount = (levelPrice - entryRef).abs() * contract * currentLot;
                                }
                                final curr = _symbolProfitCurrency.isNotEmpty ? _symbolProfitCurrency : 'USD';
                                final sign = isSl ? '-' : '+';
                                return '$sign${amount.toStringAsFixed(2)} $curr';
                              }
                              final slMeta = formatProtectionMeta(slVal, isSl: true);
                              final tpMeta = formatProtectionMeta(tpVal, isSl: false);
                              if (slMeta.isEmpty && tpMeta.isEmpty) return const SizedBox.shrink();
                              return Padding(
                                padding: const EdgeInsets.only(top: 4, left: 2, right: 2),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      slMeta,
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFE34D59)),
                                    ),
                                    Text(
                                      tpMeta,
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF16A36A)),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          if (validationError != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              validationError,
                              style: const TextStyle(
                                color: Color(0xFFDC2626),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          if (isMarket)
                            Row(
                              children: [
                                Expanded(
                                  child: SizedBox(
                                    height: 46,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(0xFFE34D59),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      onPressed: submitting ? null : () => submitOrder(marketSide: 'sell'),
                                      child: submitting && submittingSide == 'sell'
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                            )
                                          : const Text('Sell', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SizedBox(
                                    height: 46,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(0xFF2563EB),
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      onPressed: submitting ? null : () => submitOrder(marketSide: 'buy'),
                                      child: submitting && submittingSide == 'buy'
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                            )
                                          : const Text('Buy', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                                    ),
                                  ),
                                ),
                              ],
                            )
                          else
                            SizedBox(
                              height: 46,
                              child: FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF2563EB),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: submitting ? null : () => submitOrder(),
                                child: submitting
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                      )
                                    : Text(
                                        'Place $activeLabel',
                                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                                      ),
                              ),
                            ),
                          if (isFullExpanded) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              height: math.max(195.0, (availableHeight ?? 620.0) - (isStopLimit ? 470.0 : (isMarket ? 370.0 : 420.0))),
                              child: _OrderLevelLadderChart(
                                isDark: isDark,
                                priceDigits: _priceDigits,
                                pointSize: pointStep,
                                tickSize: _symbolTickSize,
                                fallbackPrice: _candles.isNotEmpty ? _candles.last.close : 0.0,
                                liveBidListenable: _chartLiveBid,
                                liveAskListenable: _chartLiveAsk,
                                quoteRevision: _chartQuoteRevision,
                                pendingPreview: _pendingOrderPreview,
                                onLevelChanged: submitting ? null : _setPendingPreviewLevel,
                              ),
                            ),
                          ],
                          ],
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
              ),
            ),
          );
  }

  Future<void> _placeChartOrder(String side) async {
    if (_placingChartOrder) return;
    if (!_isQuoteFresh) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Live market price is stale. Wait for a fresh quote before placing an order.')));
      return;
    }
    final generation = _contextGeneration;
    final accountLogin = widget.accountLogin;
    final symbol = _activeSymbol;
    final spec = _symbolMarketDetails['specification'] is Map
        ? (_symbolMarketDetails['specification'] as Map).cast<String, dynamic>()
        : <String, dynamic>{};
    // Convert Manager API volume units (1/10,000 lot) to user-facing lots.
    double? specLots(String key) {
      final raw = spec[key];
      final units = raw is num ? raw.toDouble() : double.tryParse(raw?.toString() ?? '');
      return units == null ? null : units / 10000;
    }
    final minVolume = specLots('minimum_volume') ?? 0.01;
    final maxVolume = specLots('maximum_volume');
    final volumeStep = specLots('volume_step');
    final volumeController = TextEditingController(text: minVolume.toString());
    final slController = TextEditingController();
    final tpController = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var submitting = false;
    bool? resultSuccess;
    var resultTitle = '';
    var resultMessage = '';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setModalState) => PopScope(
          canPop: !submitting,
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(sheetContext).viewInsets.bottom + 24),
            child: resultSuccess != null
                ? _buildTradeResultContent(
                    sheetContext: sheetContext,
                    success: resultSuccess!,
                    title: resultTitle,
                    message: resultMessage,
                    onRetry: () => setModalState(() => resultSuccess = null),
                  )
                : Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Theme.of(sheetContext).colorScheme.onSurfaceVariant.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text('${side.toUpperCase()} ${_activeSymbol}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 5),
                        ValueListenableBuilder<int>(
                          valueListenable: _chartQuoteRevision,
                          builder: (context, revision, child) {
                            final fresh = _isQuoteFresh;
                            final executionPrice = side == 'buy' ? _ask : _bid;
                            final spread = _bid != null && _ask != null ? (_ask! - _bid!) : null;
                            final status = fresh ? 'LIVE QUOTE' : (!_ws.isConnected ? 'OFFLINE' : (_lastQuoteReceivedAt == null ? 'WAITING FOR QUOTE' : 'STALE QUOTE'));
                            final statusColor = fresh ? const Color(0xFF16A36A) : Theme.of(sheetContext).colorScheme.error;
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Theme.of(sheetContext).colorScheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: statusColor.withValues(alpha: 0.45)),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                Row(children: [
                                  Icon(Icons.circle, size: 8, color: statusColor),
                                  const SizedBox(width: 6),
                                  Text(status, style: TextStyle(fontSize: 10, color: statusColor, fontWeight: FontWeight.w900, letterSpacing: 0.4)),
                                  const Spacer(),
                                  Text(side == 'buy' ? 'BUY AT ASK' : 'SELL AT BID', style: TextStyle(fontSize: 10, color: Theme.of(sheetContext).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w800)),
                                ]),
                                const SizedBox(height: 10),
                                Row(children: [
                                  Expanded(child: _OrderQuoteValue(label: 'BID', value: fresh ? _bid?.toStringAsFixed(_priceDigits) ?? '—' : '—')),
                                  Expanded(child: _OrderQuoteValue(label: 'ASK', value: fresh ? _ask?.toStringAsFixed(_priceDigits) ?? '—' : '—')),
                                  Expanded(child: _OrderQuoteValue(label: 'SPREAD', value: fresh && spread != null ? spread.toStringAsFixed(_priceDigits) : '—')),
                                ]),
                                const SizedBox(height: 8),
                                Text(
                                  fresh && executionPrice != null
                                      ? 'Estimated execution price: ${executionPrice.toStringAsFixed(_priceDigits)}'
                                      : 'Waiting for a fresh market quote. Order confirmation is disabled.',
                                  style: TextStyle(fontSize: 11, color: fresh ? Theme.of(sheetContext).colorScheme.onSurfaceVariant : statusColor, fontWeight: FontWeight.w700),
                                ),
                              ]),
                            );
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: volumeController,
                          enabled: !submitting,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(
                            labelText: 'Volume (lots)',
                            helperText: 'Min ${minVolume.toString()}'
                                '${maxVolume == null ? '' : ' · Max ${maxVolume.toString()}'}'
                                '${volumeStep == null ? '' : ' · Step ${volumeStep.toString()}'}',
                            border: const OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final n = double.tryParse(value ?? '');
                            if (n == null || !n.isFinite || n <= 0) return 'Enter a valid volume';
                            if (n < minVolume) return 'Minimum volume is $minVolume lots';
                            if (maxVolume != null && n > maxVolume) return 'Maximum volume is $maxVolume lots';
                            if (volumeStep != null && volumeStep > 0) {
                              final steps = (n - minVolume) / volumeStep;
                              if ((steps - steps.round()).abs() > 0.000001) return 'Volume must follow $volumeStep lot steps';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 10),
                        Row(children: [
                          Expanded(child: TextFormField(controller: slController, enabled: !submitting, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Stop Loss (optional)', border: OutlineInputBorder()))),
                          const SizedBox(width: 10),
                          Expanded(child: TextFormField(controller: tpController, enabled: !submitting, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Take Profit (optional)', border: OutlineInputBorder()))),
                        ]),
                        const SizedBox(height: 16),
                        ValueListenableBuilder<int>(
                          valueListenable: _chartQuoteRevision,
                          builder: (context, revision, child) => FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(48),
                              backgroundColor: side == 'buy' ? const Color(0xFF16A34A) : const Color(0xFFEF4444),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                            ),
                            onPressed: submitting || !_isQuoteFresh
                                ? null
                                : () async {
                                    if (!(formKey.currentState?.validate() ?? false)) return;
                                    setModalState(() => submitting = true);
                                    if (mounted && generation == _contextGeneration) {
                                      setState(() => _placingChartOrder = true);
                                    }
                                    try {
                                      final sl = slController.text.trim().isEmpty ? 0.0 : double.parse(slController.text.trim());
                                      final tp = tpController.text.trim().isEmpty ? 0.0 : double.parse(tpController.text.trim());
                                      if (!sl.isFinite || !tp.isFinite || sl < 0 || tp < 0) {
                                        throw const FormatException('Stop Loss and Take Profit must be valid non-negative prices.');
                                      }
                                      final lotSize = double.parse(volumeController.text.trim());
                                      final result = await AuthApi.instance.placeMarketOrder(
                                        accountId: accountLogin,
                                        symbol: symbol,
                                        side: side,
                                        volume: lotSize,
                                        stopLoss: sl,
                                        takeProfit: tp,
                                      );
                                      if (result['success'] == false) {
                                        throw AuthApiException(result['message']?.toString() ?? 'MT5 rejected the order.');
                                      }
                                      await _loadChartPositions();
                                      if (!sheetContext.mounted) return;
                                      setModalState(() {
                                        submitting = false;
                                        resultSuccess = true;
                                        resultTitle = 'Order Successful!';
                                        resultMessage = '${side.toUpperCase()} ${lotSize.toStringAsFixed(2)} lots of $symbol\n${result['message']?.toString() ?? 'Order request accepted by MT5.'}';
                                      });
                                    } catch (error) {
                                      if (!sheetContext.mounted) return;
                                      setModalState(() {
                                        submitting = false;
                                        resultSuccess = false;
                                        resultTitle = 'Order Rejected';
                                        resultMessage = error.toString().replaceFirst('Exception: ', '').replaceFirst('Bad state: ', '');
                                      });
                                    } finally {
                                      if (mounted && generation == _contextGeneration) {
                                        setState(() => _placingChartOrder = false);
                                      }
                                    }
                                  },
                            child: submitting
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : Text(
                                    _isQuoteFresh ? 'Confirm ${side.toUpperCase()}' : 'Waiting for live price',
                                    style: const TextStyle(fontWeight: FontWeight.w800),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
    volumeController.dispose();
    slController.dispose();
    tpController.dispose();
  }

  Future<void> _loadHistory({bool silent = false}) async {
    final generation = ++_historyGeneration;
    // Invalidate any older-history request from the previous timeframe.
    _olderHistoryRequestId++;
    final timeframe = _timeframe;
    final requestId = 'chart_${DateTime.now().microsecondsSinceEpoch}_${++_requestSequence}';
    _activeRequestId = requestId;
    if (!silent || _candles.isEmpty) {
      setState(() {
        _loading = true;
        _loadingOlder = false;
        _hasMoreHistory = true;
        _error = null;
      });
    }
    try {
      final response = await _ws.requestChartHistory(
        accountId: widget.accountLogin,
        symbol: _activeSymbol,
        timeframe: timeframe,
        limit: 500,
      );
      if (!mounted || generation != _historyGeneration || _activeRequestId != requestId) return;
      if (response['success'] == false) {
        throw StateError((response['message'] ?? 'MT5 chart history is unavailable.').toString());
      }
      final raw = response['candles'];
      if (raw is! List) throw StateError('MT5 returned an invalid candle history response.');
      final parsed = raw.whereType<Map>().map((row) =>
        ChartCandle.fromJson(row.cast<String, dynamic>())
      ).where((candle) =>
        candle.time > 0 && candle.open > 0 && candle.high >= candle.low &&
        candle.low > 0 && candle.close > 0
      ).toList(growable: true);
      // Deduplicate timestamps and sort once before publishing history.
      final unique = <int, ChartCandle>{for (final candle in parsed) candle.time: candle};
      final normalized = unique.values.toList()
        ..sort((a, b) => a.time.compareTo(b.time));
      setState(() {
        _candles = normalized;
        _loading = false;
        _error = null;
        // A backend page can contain fewer than 500 candles (especially D1/W1/MN1)
        // because MT5 history is fetched in bounded time windows. Keep paging
        // until a request returns no older candles.
        _hasMoreHistory = normalized.isNotEmpty;
      });
    } catch (error) {
      if (!mounted || generation != _historyGeneration || _activeRequestId != requestId) return;
      setState(() {
        _loading = false;
        if (!silent || _candles.isEmpty) {
          _error = error.toString();
        }
      });
    }
  }

  Future<void> _loadOlderHistory() async {
    if (_loadingOlder || !_hasMoreHistory || _candles.isEmpty) return;
    final generation = _historyGeneration;
    final requestId = ++_olderHistoryRequestId;
    final timeframe = _timeframe;
    final beforeTime = _candles.first.time;
    _loadingOlder = true;
    try {
      final response = await _ws.requestChartHistory(
        accountId: widget.accountLogin,
        symbol: _activeSymbol,
        timeframe: timeframe,
        limit: 500,
        beforeTime: beforeTime,
      );
      if (!mounted || generation != _historyGeneration ||
          requestId != _olderHistoryRequestId || timeframe != _timeframe) return;
      if (response['success'] == false) {
        throw StateError((response['message'] ?? 'Unable to load older candles.').toString());
      }
      final raw = response['candles'];
      if (raw is! List) throw StateError('MT5 returned an invalid historical response.');
      final older = raw.whereType<Map>().map((row) =>
        ChartCandle.fromJson(row.cast<String, dynamic>())
      ).where((candle) =>
        candle.time > 0 && candle.open > 0 && candle.high >= candle.low &&
        candle.low > 0 && candle.close > 0 && candle.time < beforeTime
      ).toList(growable: true)
        ..sort((a, b) => a.time.compareTo(b.time));
      if (older.isEmpty) {
        setState(() => _hasMoreHistory = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No older candles are available for this timeframe.')),
        );
      } else {
        // Merge two sorted ranges in linear time, dropping duplicate timestamps.
        final current = _candles;
        final merged = <ChartCandle>[];
        var olderIndex = 0;
        var currentIndex = 0;
        while (olderIndex < older.length && currentIndex < current.length) {
          final oldCandle = older[olderIndex];
          final currentCandle = current[currentIndex];
          if (oldCandle.time < currentCandle.time) {
            merged.add(oldCandle);
            olderIndex++;
          } else if (oldCandle.time > currentCandle.time) {
            merged.add(currentCandle);
            currentIndex++;
          } else {
            merged.add(currentCandle);
            olderIndex++;
            currentIndex++;
          }
        }
        if (olderIndex < older.length) merged.addAll(older.skip(olderIndex));
        if (currentIndex < current.length) merged.addAll(current.skip(currentIndex));
        setState(() {
          _candles = merged;
          _hasMoreHistory = older.isNotEmpty;
        });
      }
    } catch (error) {
      if (mounted && generation == _historyGeneration &&
          requestId == _olderHistoryRequestId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Historical data error: $error')),
        );
      }
    } finally {
      if (mounted && requestId == _olderHistoryRequestId) {
        _loadingOlder = false;
      }
    }
  }

  void _handleMessage(Map<String, dynamic> message) {
    final type = (message['type'] ?? '').toString();
    if (type == 'symbols_list') {
      final account = (message['account_id'] ?? '').toString().trim();
      if (account.isNotEmpty && account != widget.accountLogin) return;
      final raw = message['symbols'];
      final items = <Map<String, dynamic>>[];
      if (raw is List) {
        for (final value in raw.whereType<Map>()) {
          final row = value.cast<String, dynamic>();
          final symbol = (row['symbol'] ?? '').toString().trim();
          if (symbol.isEmpty) continue;
          final description = (row['description'] ?? row['name'] ?? '').toString();
          final path = (row['path'] ?? row['group'] ?? row['folder'] ?? '').toString();
          final category = _resolveChartSymbolCategory(
            symbol: symbol,
            description: description,
            category: (row['category'] ?? '').toString(),
            path: path,
          );
          items.add({
            'symbol': symbol,
            'description': description.isNotEmpty ? description : path,
            'category': category,
            'path': path,
          });
        }
      }
      items.sort((x, y) => (x['symbol'] as String).compareTo(y['symbol'] as String));
      if (!mounted) return;
      setState(() { _availableChartSymbols = items; _chartSymbolsLoading = false; _chartSymbolsError = items.isEmpty ? 'No symbols returned for this account group.' : null; });
      _symbolPickerSetState?.call(() {});
      return;
    }
    if (type == 'symbols_list_error') {
      if (!mounted) return;
      setState(() { _chartSymbolsLoading = false; _chartSymbolsError = (message['message'] ?? 'Unable to load symbols.').toString(); });
      _symbolPickerSetState?.call(() {});
      return;
    }

    if (message['type'] == 'symbols_error') {
      if (mounted) {
        setState(() { _isLive = false; _bid = null; _ask = null; });
        _lastQuoteReceivedAt = null;
        _chartLiveBid.value = null;
        _chartLiveAsk.value = null;
        _chartQuoteRevision.value++;
      }
      return;
    }
    if (message['type'] != 'symbol_quote' ||
        (message['symbol'] ?? '').toString().toUpperCase() != _activeSymbol.toUpperCase() ||
        (message['account_id'] ?? widget.accountLogin).toString() != widget.accountLogin) {
      return;
    }

    final bid = (message['bid'] as num?)?.toDouble();
    final ask = (message['ask'] as num?)?.toDouble();
    final tickTime = (message['time'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (!mounted || bid == null || ask == null || !bid.isFinite || !ask.isFinite || bid <= 0 || ask < bid || nowSeconds - tickTime < -_maxQuoteTickAgeSeconds || nowSeconds - tickTime > _maxQuoteTickAgeSeconds) return;
    _lastQuoteReceivedAt = DateTime.now();

    // Keep the market state current for calculations, but do not rebuild the
    // complete page for every incoming quote. The chart is visually refreshed
    // at a bounded rate below.
    if (bid != null && bid > 0 && _previousBid != null) {
      if (bid > _previousBid!) {
        _uptickCount++;
      } else if (bid < _previousBid!) {
        _downtickCount++;
      }
    }
    if (bid != null && bid > 0) _previousBid = bid;
    _bid = bid;
    _ask = ask;
    _isLive = bid != null && bid > 0 && ask != null && ask > 0;

    if (bid != null && bid > 0 && !_loading) {
      _applyLiveBidTick(bid, tickTime);
    }

    // Refresh only the chart subtree. Market ticks must not rebuild the
    // surrounding page, toolbars, position panels, or account information.
    _quoteUiTimer ??= Timer(_quoteUiInterval, () {
      _quoteUiTimer = null;
      if (!mounted) return;
      _chartLiveBid.value = _bid;
      _chartLiveAsk.value = _ask;
      _chartQuoteRevision.value++;
    });
  }

  double _marketNumber(List<String> keys, {double fallback = 0}) {
    final specification = _symbolMarketDetails['specification'] is Map
        ? (_symbolMarketDetails['specification'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    for (final source in [_symbolMarketDetails, specification]) {
      for (final key in keys) {
        final raw = source[key];
        if (raw is num && raw.isFinite) return raw.toDouble();
        final parsed = double.tryParse(raw?.toString().replaceAll(',', '').trim() ?? '');
        if (parsed != null && parsed.isFinite) return parsed;
      }
    }
    return fallback;
  }

  double get _symbolPointSize => _marketNumber(
    ['point', 'point_size', 'trade_point'],
    fallback: math.pow(10, -_priceDigits).toDouble(),
  );
  double get _symbolTickSize => _marketNumber(['tick_size', 'trade_tick_size'], fallback: _symbolPointSize);
  double get _symbolTickValue => _marketNumber(['tick_value', 'trade_tick_value', 'trade_tick_value_profit', 'tick_value_profit']);
  String get _symbolProfitCurrency {
    final specification = _symbolMarketDetails['specification'] is Map ? (_symbolMarketDetails['specification'] as Map) : const {};
    return (_symbolMarketDetails['account_currency'] ?? specification['profit_currency'] ?? specification['currency_profit'] ?? _symbolMarketDetails['profit_currency'] ?? _symbolMarketDetails['currency_profit'] ?? '').toString();
  }

  int get _priceDigits {
    // Prefer the broker's MT5 symbol specification. Different brokers can
    // quote the same instrument with different precision.
    final specification = _symbolMarketDetails['specification'] is Map
        ? (_symbolMarketDetails['specification'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    for (final source in [_symbolMarketDetails, specification]) {
      final raw = source['digits'] ?? source['precision'] ?? source['price_digits'];
      final parsed = raw is num ? raw.toInt() : int.tryParse(raw?.toString() ?? '');
      if (parsed != null && parsed >= 0 && parsed <= 10) return parsed;
    }

    // Fallback only until the symbol specification has loaded.
    final symbol = _activeSymbol.toUpperCase();
    if (symbol.startsWith('XAU') || symbol.startsWith('XAG')) return 2;
    if (symbol.contains('JPY')) return 3;
    return 5;
  }

  int _bucketStart(int timestamp) {
    const seconds = <String, int>{
      'M1': 60, 'M5': 300, 'M15': 900, 'M30': 1800,
      'H1': 3600, 'H4': 14400, 'D1': 86400,
    };
    final step = seconds[_timeframe];
    if (step != null) return timestamp ~/ step * step;
    final date = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000, isUtc: true);
    if (_timeframe == 'W1') {
      final monday = date.subtract(Duration(days: date.weekday - 1));
      return DateTime.utc(monday.year, monday.month, monday.day).millisecondsSinceEpoch ~/ 1000;
    }
    if (_timeframe == 'MN1') {
      return DateTime.utc(date.year, date.month).millisecondsSinceEpoch ~/ 1000;
    }
    return timestamp;
  }

  void _applyLiveBidTick(double price, int timestamp) {
    if (_candles.isEmpty) return;
    final bucket = _bucketStart(timestamp);
    final last = _candles.last;
    if (bucket < last.time) return;
    if (bucket == last.time) {
      final nextHigh = math.max(last.high, price).toDouble();
      final nextLow = math.min(last.low, price).toDouble();
      if (last.close == price && last.high == nextHigh && last.low == nextLow) return;
      _candles[_candles.length - 1] = ChartCandle(
        time: last.time,
        open: last.open,
        high: nextHigh,
        low: nextLow,
        close: price,
        volume: last.volume,
      );
    } else {
      // Anchor each newly opened live candle to the previous candle's close.
      final openPrice = last.close;
      _candles.add(ChartCandle(
        time: bucket,
        open: openPrice,
        high: math.max(openPrice, price),
        low: math.min(openPrice, price),
        close: price,
      ));
      if (_candles.length > 500) _candles.removeAt(0);
    }
    // The candle list is updated in place; invalidate the visible slice and
    // indicator cache without rebuilding the entire parent page.
    _chartCandleRevision.value++;
  }

  Future<void> _openMt5IndicatorsSheet() async {
    final updated = await showMt5IndicatorsSheet(
      context,
      activeIndicators: _mt5Indicators,
    );
    if (updated != null && mounted) {
      setState(() => _mt5Indicators = updated);
    }
  }

  PopupMenuItem<String> _drawingModeMenuItem(
    String value,
    String label,
    bool selected,
  ) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 24,
            child: selected ? const Icon(Icons.check_rounded, size: 18) : null,
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
  }

    Widget _buildProtectionLevelCard({required String label, required double? value, required double? original, required Color color, required bool selected, required VoidCallback onTap}) {
    final changed = ((value ?? 0) - (original ?? 0)).abs() > 0.00000001;
    final formatted = value == null || value <= 0 ? 'Not set' : value.toStringAsFixed(_priceDigits);
    return Material(color: selected ? color.withValues(alpha: 0.10) : Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(12), child: InkWell(onTap: onTap, borderRadius: BorderRadius.circular(12), child: Container(constraints: const BoxConstraints(minHeight: 76), padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10), decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: selected ? color : Theme.of(context).colorScheme.outlineVariant, width: selected ? 1.6 : 1)), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [Row(children: [Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)), const SizedBox(width: 6), Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 9, letterSpacing: 0.5, fontWeight: FontWeight.w800, color: color))), if (changed) Icon(Icons.edit_rounded, size: 13, color: color)]), const SizedBox(height: 7), Text(formatted, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurface)), if (changed) Text('Unsaved change', style: TextStyle(fontSize: 9, color: color, fontWeight: FontWeight.w600))]))));
  }
@override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: null,
      body: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: Row(
              children: [
                for (final entry in const [(0, 'Chart'), (1, 'Info'), (2, 'Positions')])
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: _activeMarketTab == entry.$1,
                      label: '${entry.$2} tab',
                      child: InkWell(
                        onTap: () {
                          setState(() => _activeMarketTab = entry.$1);
                          if (entry.$1 == 2) _loadChartPositions();
                        },
                        child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(entry.$2, style: TextStyle(
                            fontSize: 14,
                            fontWeight: _activeMarketTab == entry.$1 ? FontWeight.w800 : FontWeight.w500,
                            color: _activeMarketTab == entry.$1 ? Theme.of(context).colorScheme.primary : muted,
                          )),
                          const SizedBox(height: 8),
                          Container(height: 3, width: 42, decoration: BoxDecoration(
                            color: _activeMarketTab == entry.$1 ? Theme.of(context).colorScheme.primary : Colors.transparent,
                            borderRadius: BorderRadius.circular(4),
                          )),
                        ]),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _activeMarketTab == 1
                ? _buildInfoTab(foreground, muted)
                : _activeMarketTab == 2
                    ? _buildPositionsTab(foreground, muted)
                    : Column(
                        children: [
          // Compact MT5-style chart header bar: symbol context on the left,
          // Indicator, Drawing, Timeframe, and Live controls on the right.
          Container(
            height: 44,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35)),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Text(
                  '$_activeSymbol · $_timeframe',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: muted,
                    letterSpacing: 0.2,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton(
                    tooltip: 'Crosshair measure',
                    padding: EdgeInsets.zero,
                    icon: _Mt5CrosshairIcon(
                      active: _crosshairToolActive,
                      color: _crosshairToolActive
                          ? theme.colorScheme.primary
                          : foreground.withValues(alpha: 0.85),
                    ),
                    onPressed: () => setState(() => _crosshairToolActive = !_crosshairToolActive),
                  ),
                ),
                const SizedBox(width: 2),
                SizedBox(
                  width: 40,
                  height: 40,
                  child: IconButton(
                    tooltip: 'Indicators',
                    padding: EdgeInsets.zero,
                    icon: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Icon(
                          Icons.functions_rounded,
                          size: 21,
                          color: _mt5Indicators.isNotEmpty
                              ? theme.colorScheme.primary
                              : foreground.withValues(alpha: 0.85),
                        ),
                        if (_mt5Indicators.isNotEmpty)
                          Positioned(
                            right: -5,
                            top: -4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${_mt5Indicators.length}',
                                style: const TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    onPressed: _openMt5IndicatorsSheet,
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 40,
                  height: 40,
                  child: PopupMenuButton<String>(
                    tooltip: 'Drawing tools',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 210),
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 19,
                      color: _drawingTool != _DrawingTool.none
                          ? theme.colorScheme.primary
                          : foreground.withValues(alpha: 0.85),
                    ),
                    onSelected: (value) {
                      if (value == 'undo') { _removeLastDrawing(); return; }
                      if (value == 'manager') { _showDrawingManager(); return; }
                      if (value == 'properties') { _showDrawingProperties(); return; }
                      if (value == 'delete') { _deleteSelectedDrawing(); return; }
                      setState(() => _drawingTool = _DrawingTool.values.firstWhere((tool) => tool.name == value));
                    },
                    itemBuilder: (context) => [
                      _drawingModeMenuItem(
                        'none',
                        'Cursor',
                        _drawingTool == _DrawingTool.none,
                      ),
                      _drawingModeMenuItem(
                        'horizontal',
                        'Horizontal line',
                        _drawingTool == _DrawingTool.horizontal,
                      ),
                      _drawingModeMenuItem(
                        'trendline',
                        'Trendline',
                        _drawingTool == _DrawingTool.trendline,
                      ),
                      _drawingModeMenuItem(
                        'fibonacci',
                        'Fibonacci',
                        _drawingTool == _DrawingTool.fibonacci,
                      ),
                      const PopupMenuDivider(),
                      PopupMenuItem(value: 'undo', enabled: _drawings.isNotEmpty, child: const Text('Undo last drawing')),
                      const PopupMenuItem(value: 'manager', child: Text('Drawing objects')),
                      PopupMenuItem(value: 'properties', enabled: _selectedDrawingIndex != null, child: const Text('Drawing properties')),
                      PopupMenuItem(value: 'delete', enabled: _selectedDrawingIndex != null, child: const Text('Delete selected')),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                PopupMenuButton<String>(
                  tooltip: 'Timeframe',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 110),
                  onSelected: (tf) {
                    if (_timeframe == tf) return;
                    setState(() {
                      _timeframe = tf;
                      _drawings.clear();
                      _selectedDrawingIndex = null;
                    });
                    _loadDrawings();
                    _loadHistory();
                  },
                  itemBuilder: (context) => [
                    for (final tf in _timeframes)
                      PopupMenuItem<String>(
                        value: tf,
                        height: 40,
                        child: Row(
                          children: [
                            Text(
                              tf,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: tf == _timeframe ? FontWeight.w800 : FontWeight.w500,
                                color: tf == _timeframe ? theme.colorScheme.primary : null,
                              ),
                            ),
                            if (tf == _timeframe) ...[
                              const Spacer(),
                              Icon(Icons.check_rounded, size: 16, color: theme.colorScheme.primary),
                            ],
                          ],
                        ),
                      ),
                  ],
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _timeframe,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: foreground,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton(
                    tooltip: 'Order ticket',
                    padding: EdgeInsets.zero,
                    icon: const _Mt5OrderClockIcon(),
                    onPressed: _openOrderEntrySheet,
                  ),
                ),
                const SizedBox(width: 2),
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton(
                    tooltip: _showQuickTradeBar ? 'Hide quick trade bar' : 'Show quick trade bar',
                    padding: EdgeInsets.zero,
                    icon: _Mt5QuickTradeToggleIcon(active: _showQuickTradeBar),
                    onPressed: () => setState(() => _showQuickTradeBar = !_showQuickTradeBar),
                  ),
                ),
                const SizedBox(width: 2),
                SizedBox(
                  width: 36,
                  height: 36,
                  child: IconButton(
                    tooltip: 'Jump to live',
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.my_location_rounded,
                      size: 19,
                      color: Color(0xFF16A36A),
                    ),
                    onPressed: () => _candleChartKey.currentState?._jumpToLatest(),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, chartConstraints) => Stack(
                children: [
                  Positioned.fill(
                    child: _loading
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 30,
                        height: 30,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.8,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Loading chart data…',
                        style: TextStyle(
                          color: muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                )
              : _error != null
                ? Center(child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.show_chart, size: 42),
                      const SizedBox(height: 12),
                      Text('Unable to load chart history', style: TextStyle(color: foreground, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 12)),
                      const SizedBox(height: 16),
                      FilledButton.icon(onPressed: _loadHistory, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                    ]),
                  ))
                : _candles.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: Container(
                            padding: const EdgeInsets.all(22),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6)),
                            ),
                            child: Column(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.query_stats_rounded, size: 42, color: muted),
                              const SizedBox(height: 12),
                              Text('No candle history yet', style: TextStyle(color: foreground, fontSize: 16, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 6),
                              Text(
                                'MT5 has not returned historical candles for ${_activeSymbol} on $_timeframe. Check market availability or retry.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: muted, fontSize: 12, height: 1.4),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(onPressed: _loading ? null : _loadHistory, icon: const Icon(Icons.refresh_rounded), label: const Text('Reload candles')),
                            ]),
                          ),
                        ),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                      child: _CandleChart(
                        key: _candleChartKey,
                        candles: _candles,
                        timeframe: _timeframe,
                        positions: _chartOpenPositions,
                        symbolMarketDetails: _symbolMarketDetails,
                        isDark: isDark,
                        priceDigits: _priceDigits,
                        indicators: _mt5Indicators,
                        drawings: _drawings,
                        drawingTool: _drawingTool,
                        selectedDrawingIndex: _selectedDrawingIndex,
                        onDrawingCreated: _appendDrawing,
                        onDrawingSelected: (index) =>
                            setState(() => _selectedDrawingIndex = index),
                        onDrawingUpdated: _updateDrawing,
                        selectedPosition: _selectedChartPosition,
                        pendingPreview: _pendingOrderPreview,
                        draftStopLoss: _draftStopLoss,
                        draftTakeProfit: _draftTakeProfit,
                        pointSize: _symbolPointSize,
                        tickSize: _symbolTickSize,
                        tickValue: _symbolTickValue,
                        profitCurrency: _symbolProfitCurrency,
                        quoteRevision: _chartQuoteRevision,
                        candleRevision: _chartCandleRevision,
                        liveBidListenable: _chartLiveBid,
                        liveAskListenable: _chartLiveAsk,
                        loadingOlder: _loadingOlder,
                        hasMoreHistory: _hasMoreHistory,
                        onLoadOlderHistory: _loadOlderHistory,
                        onPositionLevelChanged: _setChartDraftLevel,
                        onPendingPreviewLevelChanged: _setPendingPreviewLevel,
                        isOrderSheetOpen: _orderSheetVisible,
                        onOrderSheetDismissed: _closeOrderEntrySheet,
                        crosshairToolActive: _crosshairToolActive,
                        allowPositionLevelDrag: !_isChartInvestorAccount,
                        onPositionSelected: _selectChartPosition,
                        onPositionDismissed: _dismissChartPositionPanel,
                      ),
                    ),
                ),
                if (_orderSheetVisible)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _buildInlineOrderEntrySheet(context, availableHeight: chartConstraints.maxHeight),
                  ),
              ],
            ),
            ),
          ),
          if (_selectedChartPosition != null)
            Builder(builder: (context) {
              final position = _selectedChartPosition!;
              final sideText = (position['type'] ?? position['Type'] ?? position['side'] ?? '').toString().toLowerCase();
              final side = sideText.contains('buy') || sideText == '0' || sideText == 'long' ? 'BUY' : 'SELL';
              final isBuyPos = side == 'BUY';
              final sideAccent = isBuyPos ? const Color(0xFF0D9B6C) : const Color(0xFFE04452);
              final volume = _positionNumber(position, ['volume', 'Volume', 'lots', 'size']);
              final pnl = _positionNumber(position, ['profit', 'Profit', 'floating_profit', 'pnl']);
              final panelColor = isDark ? const Color(0xFF142238) : theme.colorScheme.surface;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragStart: (_) => _positionPanelDragDy = 0,
                onVerticalDragUpdate: (details) {
                  _positionPanelDragDy += details.delta.dy;
                },
                onVerticalDragEnd: (details) {
                  final velocity = details.primaryVelocity ?? 0;
                  if (_positionPanelDragDy > 36 || velocity > 280) {
                    _dismissChartPositionPanel();
                  }
                  _positionPanelDragDy = 0;
                },
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(16, 8, 16, MediaQuery.of(context).padding.bottom > 0 ? 12 : 16),
                  decoration: BoxDecoration(
                    color: panelColor,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
                    border: Border(top: BorderSide(color: theme.dividerColor.withValues(alpha: 0.35))),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.08), blurRadius: 16, offset: const Offset(0, -4))],
                  ),
                  child: _positionPanelResultSuccess != null
                      ? Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 8),
                          child: _buildTradeResultContent(
                            sheetContext: context,
                            success: _positionPanelResultSuccess!,
                            title: _positionPanelResultTitle,
                            message: _positionPanelResultMessage,
                            onDone: _dismissChartPositionPanel,
                            onRetry: () {
                              setState(() {
                                _positionPanelResultSuccess = null;
                              });
                            },
                          ),
                        )
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 40, height: 4, decoration: BoxDecoration(color: muted.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(8))),
                    const SizedBox(height: 10),
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: sideAccent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                        child: Text(
                          '$side ${volume == null ? '' : volume.toStringAsFixed(2)}'.trim(),
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: sideAccent),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _positionPanelModifyMode ? 'POSITION PROTECTION' : 'CLOSE POSITION',
                          style: TextStyle(fontSize: 10.5, letterSpacing: 0.7, fontWeight: FontWeight.w800, color: muted),
                        ),
                      ),
                      Text('#${_chartTicket(position)}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: muted)),
                      const SizedBox(width: 4),
                      InkWell(
                        onTap: _dismissChartPositionPanel,
                        borderRadius: BorderRadius.circular(14),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: muted),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    if (_positionPanelModifyMode) ...[
                      Row(children: [
                        Expanded(child: _buildProtectionLevelCard(label: 'STOP LOSS', value: _draftStopLoss, original: _positionNumber(position, ['stop_loss', 'sl', 'StopLoss', 'stopLoss']), color: const Color(0xFFE28A2B), selected: _editingStopLossLevel, onTap: () => _enableChartDraftLevel(true))),
                        const SizedBox(width: 10),
                        Expanded(child: _buildProtectionLevelCard(label: 'TAKE PROFIT', value: _draftTakeProfit, original: _positionNumber(position, ['take_profit', 'tp', 'TakeProfit', 'takeProfit']), color: const Color(0xFF25A568), selected: _editingTakeProfitLevel, onTap: () => _enableChartDraftLevel(false))),
                      ]),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _savingPositionChanges ? null : () {
                              setState(() {
                                _draftStopLoss = _positionNumber(position, ['stop_loss', 'sl', 'StopLoss', 'stopLoss']);
                                _draftTakeProfit = _positionNumber(position, ['take_profit', 'tp', 'TakeProfit', 'takeProfit']);
                                _editingStopLossLevel = false;
                                _editingTakeProfitLevel = false;
                              });
                            },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 42),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Reset', style: TextStyle(fontWeight: FontWeight.w700)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: FilledButton.icon(
                            onPressed: _savingPositionChanges ? null : _saveChartPositionChanges,
                            icon: _savingPositionChanges
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                : const Icon(Icons.check_rounded, size: 17),
                            label: const Text('Apply', style: TextStyle(fontWeight: FontWeight.w800)),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF5968C8),
                              foregroundColor: Colors.white,
                              minimumSize: const Size(0, 42),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton(
                            onPressed: _savingPositionChanges ? null : _closeSelectedChartPosition,
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFFFEEEE),
                              foregroundColor: const Color(0xFFD93645),
                              minimumSize: const Size(0, 42),
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Close', style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Text('Tap SL or TP, then drag its line on the chart. Drag down to dismiss.', textAlign: TextAlign.center, style: TextStyle(fontSize: 10.5, height: 1.3, color: muted)),
                    ] else ...[
                      Row(children: [
                        Expanded(child: ValueListenableBuilder<int>(valueListenable: _chartQuoteRevision, builder: (context, revision, child) { final estimatedPnl = _estimatedLivePositionProfit(position); final livePnl = estimatedPnl ?? pnl; return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('Floating P/L  ${livePnl == null ? '—' : '${livePnl >= 0 ? '+' : ''}${livePnl.toStringAsFixed(2)}'}${estimatedPnl == null && livePnl != null ? ' · last known' : ''}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: (livePnl ?? 0) >= 0 ? const Color(0xFF25A568) : const Color(0xFFE05A62)))]); })),
                        FilledButton(onPressed: _savingPositionChanges ? null : _closeSelectedChartPosition, style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD93645), foregroundColor: Colors.white, minimumSize: const Size(0, 42), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))), child: _savingPositionChanges ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text('Close $side')),
                      ]),
                      Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => setState(() => _positionPanelModifyMode = true), icon: const Icon(Icons.tune_rounded, size: 17), label: const Text('Modify SL / TP'))),
                    ],
                  ]),
                ),
              );
            }),
          // Live directional tick pressure. This is an uptick/downtick proxy,
          // not exchange-reported executed buy/sell volume.
          if (_selectedChartPosition == null && !_orderSheetVisible)
            Builder(builder: (context) {
              final totalTicks = _uptickCount + _downtickCount;
              final sellRatio = totalTicks == 0 ? 0.5 : _downtickCount / totalTicks;
              final sellPercent = (sellRatio * 100).round();
              final buyPercent = 100 - sellPercent;
              final bottomInset = (!_showQuickTradeBar || _fullscreen)
                  ? MediaQuery.of(context).padding.bottom + 14.0
                  : 8.0;
              return Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, bottomInset),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'SELL TICKS $sellPercent%',
                          style: const TextStyle(color: Color(0xFFE11D48), fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'BUY TICKS $buyPercent%',
                          style: const TextStyle(color: Color(0xFF16A36A), fontSize: 11, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: SizedBox(
                        width: double.infinity,
                        height: 8,
                        child: LinearProgressIndicator(
                          value: sellRatio.clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: const Color(0xFF16A36A),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFE11D48)),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          if (_showQuickTradeBar && _selectedChartPosition == null && !_orderSheetVisible && !_fullscreen)
            SafeArea(
              top: false,
              child: ValueListenableBuilder<int>(
                valueListenable: _chartQuoteRevision,
                builder: (context, revision, child) => Padding(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: SizedBox(
                          height: 46,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFE34D59),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: _bid == null || _placingChartOrder
                                ? null
                                : () => _placeDirectChartOrder('sell'),
                            child: _placingChartOrder && _placingChartSide == 'sell'
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              _bid?.toStringAsFixed(_priceDigits) ?? '—',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            const Icon(Icons.trending_down_rounded, size: 15),
                                          ],
                                        ),
                                        const Text(
                                          'SELL',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 5,
                        child: Container(
                          height: 46,
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF0F1B2E) : theme.colorScheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: theme.dividerColor.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Row(
                            children: [
                              InkWell(
                                borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                                onTap: _placingChartOrder ? null : () => _stepQuickLot(-1),
                                child: SizedBox(
                                  width: 30,
                                  height: 46,
                                  child: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    size: 19,
                                    color: foreground.withValues(alpha: 0.8),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _quickLotController,
                                  enabled: !_placingChartOrder,
                                  textAlign: TextAlign.center,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: foreground,
                                  ),
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(vertical: 8),
                                  ),
                                ),
                              ),
                              InkWell(
                                borderRadius: const BorderRadius.horizontal(right: Radius.circular(10)),
                                onTap: _placingChartOrder ? null : () => _stepQuickLot(1),
                                child: SizedBox(
                                  width: 30,
                                  height: 46,
                                  child: Icon(
                                    Icons.keyboard_arrow_up_rounded,
                                    size: 19,
                                    color: foreground.withValues(alpha: 0.8),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 5,
                        child: SizedBox(
                          height: 46,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF16A36A),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: _ask == null || _placingChartOrder
                                ? null
                                : () => _placeDirectChartOrder('buy'),
                            child: _placingChartOrder && _placingChartSide == 'buy'
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              _ask?.toStringAsFixed(_priceDigits) ?? '—',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            const Icon(Icons.trending_up_rounded, size: 15),
                                          ],
                                        ),
                                        const Text(
                                          'BUY',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                          ),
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
        ],
      ),
    );
  }
}

class _Mt5OrderClockIcon extends StatelessWidget {
  const _Mt5OrderClockIcon();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(20, 20),
      painter: _Mt5OrderClockPainter(),
    );
  }
}

class _Mt5OrderClockPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: size.width * 0.40);
    final leftArc = Paint()
      ..color = const Color(0xFFE34D59)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    final rightArc = Paint()
      ..color = const Color(0xFF3B82F6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi * 0.58, math.pi * 0.84, false, leftArc);
    canvas.drawArc(rect, -math.pi * 0.42, math.pi * 0.84, false, rightArc);
    final handPaint = Paint()
      ..color = const Color(0xFF94A3B8)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center, center + const Offset(0, -4.2), handPaint);
    canvas.drawLine(center, center + const Offset(3.0, 2.2), handPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Mt5QuickTradeToggleIcon extends StatelessWidget {
  const _Mt5QuickTradeToggleIcon({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: active ? 1.0 : 0.45,
      child: CustomPaint(
        size: const Size(22, 16),
        painter: _Mt5QuickTradeTogglePainter(),
      ),
    );
  }
}

class _Mt5QuickTradeTogglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(3.5),
    );
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width / 2, size.height),
      Paint()..color = const Color(0xFFE34D59),
    );
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2, 0, size.width / 2, size.height),
      Paint()..color = const Color(0xFF3B82F6),
    );
    canvas.restore();
    canvas.drawLine(
      Offset(size.width / 2, 0),
      Offset(size.width / 2, size.height),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..strokeWidth = 1.0,
    );
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height / 2),
        width: size.width * 0.46,
        height: size.height * 0.46,
      ),
      const Radius.circular(3),
    );
    canvas.drawRRect(pill, Paint()..color = const Color(0xFFCBD5E1));
    canvas.drawRRect(
      pill,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _QuoteValue extends StatelessWidget {
  const _QuoteValue({required this.label, required this.value, required this.digits, required this.color});
  final String label;
  final double? value;
  final int digits;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 3),
      Text(value?.toStringAsFixed(digits) ?? '—', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color)),
    ],
  );
}

class _ChartPositionsEmptyIllustration extends StatelessWidget {
  const _ChartPositionsEmptyIllustration();

  @override
  Widget build(BuildContext context) => const SizedBox(
    width: 150,
    height: 150,
    child: CustomPaint(painter: _ChartPositionsEmptyPainter()),
  );
}

class _ChartPositionsEmptyPainter extends CustomPainter {
  const _ChartPositionsEmptyPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 150, size.height / 150);
    canvas.save();
    canvas.translate((size.width - 150 * scale) / 2, (size.height - 150 * scale) / 2);
    canvas.scale(scale);

    final dotsPaint = Paint()..color = const Color(0xFFD7E5F8);
    for (final point in const [Offset(25, 55), Offset(37, 47), Offset(49, 40), Offset(62, 34), Offset(76, 29), Offset(91, 25)]) {
      canvas.drawCircle(point, 1.3, dotsPaint);
    }

    final planePaint = Paint()
      ..color = const Color(0xFFB9CDE8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round;
    final plane = Path()
      ..moveTo(103, 22)
      ..lineTo(126, 13)
      ..lineTo(115, 34)
      ..lineTo(111, 25)
      ..close();
    canvas.drawPath(plane, planePaint);
    canvas.drawLine(const Offset(111, 25), const Offset(126, 13), planePaint);

    final flapPaint = Paint()..color = const Color(0xFFE5EEF9);
    final flapLeft = Path()
      ..moveTo(75, 64)
      ..lineTo(49, 73)
      ..lineTo(75, 84)
      ..lineTo(101, 73)
      ..close();
    canvas.drawPath(flapLeft, flapPaint);
    final flapRight = Path()
      ..moveTo(75, 64)
      ..lineTo(103, 72)
      ..lineTo(115, 66)
      ..lineTo(91, 58)
      ..close();
    canvas.drawPath(flapRight, Paint()..color = const Color(0xFFEDF3FB));
    final flapBack = Path()
      ..moveTo(75, 64)
      ..lineTo(56, 57)
      ..lineTo(44, 62)
      ..lineTo(62, 70)
      ..close();
    canvas.drawPath(flapBack, Paint()..color = const Color(0xFFF0F5FC));

    final leftSide = Path()
      ..moveTo(62, 72)
      ..lineTo(87, 82)
      ..lineTo(87, 117)
      ..lineTo(62, 107)
      ..close();
    canvas.drawPath(leftSide, Paint()..color = const Color(0xFFD7E5F6));
    final rightSide = Path()
      ..moveTo(87, 82)
      ..lineTo(111, 72)
      ..lineTo(111, 107)
      ..lineTo(87, 117)
      ..close();
    canvas.drawPath(rightSide, Paint()..color = const Color(0xFFC3D7EF));
    final frontSide = Path()
      ..moveTo(62, 72)
      ..lineTo(87, 82)
      ..lineTo(111, 72)
      ..lineTo(87, 62)
      ..close();
    canvas.drawPath(frontSide, Paint()..color = const Color(0xFFE5EEF9));
    final detailPaint = Paint()
      ..color = const Color(0xFFB5CBE7)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(const Offset(62, 72), const Offset(87, 82), detailPaint);
    canvas.drawLine(const Offset(87, 82), const Offset(111, 72), detailPaint);
    canvas.drawLine(const Offset(87, 82), const Offset(87, 117), detailPaint);
    final smallPlane = Path()
      ..moveTo(115, 112)
      ..lineTo(126, 108)
      ..lineTo(120, 116)
      ..close();
    canvas.drawPath(smallPlane, Paint()..color = const Color(0xFFAFC9EA));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ChartPositionsEmptyPainter oldDelegate) => false;
}

class _CandleChart extends StatefulWidget {
  const _CandleChart({
    super.key,
    required this.candles,
    required this.timeframe,
    required this.positions,
    required this.symbolMarketDetails,
    required this.isDark,
    required this.priceDigits,
    required this.indicators,
    required this.drawings,
    required this.drawingTool,
    required this.selectedDrawingIndex,
    required this.onDrawingCreated,
    required this.onDrawingSelected,
    required this.onDrawingUpdated,
    required this.onPositionLevelChanged,
    this.onPendingPreviewLevelChanged,
    this.isOrderSheetOpen = false,
    this.onOrderSheetDismissed,
    this.crosshairToolActive = false,
    required this.onPositionSelected,
    required this.onPositionDismissed,
    this.selectedPosition,
    this.pendingPreview,
    this.draftStopLoss,
    this.draftTakeProfit,
    this.allowPositionLevelDrag = true,
    this.pointSize = 0.01,
    this.tickSize = 0.01,
    this.tickValue = 0,
    this.profitCurrency = '',
    required this.quoteRevision,
    required this.candleRevision,
    required this.liveBidListenable,
    required this.liveAskListenable,
    this.loadingOlder = false,
    this.hasMoreHistory = false,
    this.onLoadOlderHistory,
  });
  final List<ChartCandle> candles;
  final String timeframe;
  final List<Map<String, dynamic>> positions;
  final Map<String, dynamic> symbolMarketDetails;
  final bool isDark;
  final int priceDigits;
  final List<Mt5IndicatorConfig> indicators;
  final List<_ChartDrawing> drawings;
  final _DrawingTool drawingTool;
  final int? selectedDrawingIndex;
  final ValueChanged<_ChartDrawing> onDrawingCreated;
  final ValueChanged<int?> onDrawingSelected;
  final void Function(int index, _ChartDrawing drawing) onDrawingUpdated;
  final void Function(Map<String, dynamic> position, bool isStopLoss, double price) onPositionLevelChanged;
  final void Function(String field, double price)? onPendingPreviewLevelChanged;
  final bool isOrderSheetOpen;
  final VoidCallback? onOrderSheetDismissed;
  final bool crosshairToolActive;
  final bool allowPositionLevelDrag;
  final ValueChanged<Map<String, dynamic>> onPositionSelected;
  final VoidCallback onPositionDismissed;
  final Map<String, dynamic>? selectedPosition;
  final _ChartPendingOrderPreview? pendingPreview;
  final double? draftStopLoss;
  final double? draftTakeProfit;
  final double pointSize;
  final double tickSize;
  final double tickValue;
  final String profitCurrency;
  final ValueListenable<int> quoteRevision;
  final ValueListenable<int> candleRevision;
  final ValueListenable<double?> liveBidListenable;
  final ValueListenable<double?> liveAskListenable;
  final bool loadingOlder;
  final bool hasMoreHistory;
  final VoidCallback? onLoadOlderHistory;

  @override
  State<_CandleChart> createState() => _CandleChartState();
}

class _CandleChartState extends State<_CandleChart> with SingleTickerProviderStateMixin {
  Timer? _candleCountdownTimer;
  AnimationController? _flingController;

  @override
  void initState() {
    super.initState();
    _knownCandleCount = widget.candles.length;
    _knownLastCandleTime =
        widget.candles.isEmpty ? null : widget.candles.last.time;
    _flingController = AnimationController.unbounded(vsync: this)
      ..addListener(_onFlingTick);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _maybePrefetchOlderHistory();
    });
    // Refresh the live-candle countdown independently of quote frequency.
    _candleCountdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _showCandleCountdown) setState(() {});
    });
  }

  @override
  void dispose() {
    _flingController?.dispose();
    _candleCountdownTimer?.cancel();
    super.dispose();
  }

  // Start with a closer candle view; users can still pinch to zoom out.
  int _visibleCount = 40;
  List<ChartCandle>? _cachedVisibleCandles;
  List<Mt5IndicatorSeries> _cachedIndicatorSeries = const [];
  List<ChartCandle>? _cachedIndicatorSource;
  DateTime? _cachedIndicatorComputedAt;
  int? _cachedIndicatorLastTime;
  int? _cachedIndicatorLength;
  int _cachedIndicatorCandleRevision = -1;
  String _cachedIndicatorSignature = '';
  List<ChartCandle>? _cachedVisibleSource;
  int _cachedVisibleStart = -1;
  int _cachedVisibleEnd = -1;
  int _cachedVisibleCandleRevision = -1;
  int _endOffset = 0;
   int _knownCandleCount = 0;
  int? _knownLastCandleTime;
  int? _selectedIndex;
  double? _crosshairPrice;
  double? _gestureStartX;
  double? _gestureStartY;
  double _gestureStartScaleFactor = 1.0;
  double _gestureStartScaleOffset = 0.0;
   Offset? _drawStart;
  Offset? _drawCurrent;
  bool _movingDrawing = false;
  int? _movingDrawingEndpoint;
  String? _draggingPendingField;
  double _pendingDragYOffset = 0.0;
  int? _measureAnchorGlobalIndex;
  double? _measureAnchorPrice;
  int? _measureTargetGlobalIndex;
  double? _measureTargetPrice;
  bool _draggingMeasureAnchor = false;
  Offset? _moveStartPoint;
  double? _moveStartPrice;
  _ChartDrawing? _moveOriginal;
  int _gestureStartCount = 40;
  int _gestureStartEndOffset = 0;
  Offset? _gestureStartFocalPoint;
  double _subPixelPanX = 0.0;
  double _gestureStartPanOffsetPx = 0.0;
  double _flingBasePanPx = 0.0;
  int _flingBaseEndOffset = 0;
  double _lastChartWidth = 0.0;
  bool _hadPinchInGesture = false;
  double _priceScaleFactor = 1.0;
  double _priceScaleOffset = 0.0;
  bool _showCandleCountdown = true;

  bool _hitTestLivePriceTag(Offset point, double width, double height) {
    final visible = _visibleCandles;
    if (visible.isEmpty || point.dx < width - 48) return false;
    final current = widget.liveBidListenable.value ?? visible.last.close;
    final currentY = _priceToScreenY(current, width, height);
    if (currentY == null) return false;
    final halfHitHeight = _showCandleCountdown ? 20.0 : 14.0;
    return (point.dy - currentY).abs() <= halfHitHeight;
  }
  ({Map<String, dynamic> position, bool isStopLoss})? _draggingPositionLevel;
  double _positionDragYOffset = 0;

  List<Map<String, dynamic>> get _displayPositions {
    final selected = widget.selectedPosition;
    final selectedTicket = selected == null ? '' : (selected['ticket'] ?? selected['Ticket'] ?? selected['position_id'] ?? selected['id'] ?? '').toString();
    return widget.positions.map((row) {
      final ticket = (row['ticket'] ?? row['Ticket'] ?? row['position_id'] ?? row['id'] ?? '').toString();
      if (selected == null || ticket != selectedTicket) return row;
      return <String, dynamic>{
        ...row,
        'stop_loss': widget.draftStopLoss ?? 0,
        'take_profit': widget.draftTakeProfit ?? 0,
       };
    }).toList(growable: false);
  }

  int get _maxEndOffset => math.max(0, widget.candles.length - _visibleCount);
  int get _minEndOffset => -math.max(0, _visibleCount - 2);
  int get _futurePaddingSlots => math.max(0, -_endOffset);

  List<ChartCandle> get _visibleCandles {
    final futureSlots = _futurePaddingSlots;
    final end = (widget.candles.length - math.max(0, _endOffset)).clamp(0, widget.candles.length).toInt();
    final activeSlots = math.max(1, _visibleCount - futureSlots);
    final start = math.max(0, end - activeSlots).toInt();
    final cached = _cachedVisibleCandles;
    if (cached != null &&
        identical(_cachedVisibleSource, widget.candles) &&
        _cachedVisibleStart == start &&
        _cachedVisibleEnd == end &&
        _cachedVisibleCandleRevision == widget.candleRevision.value) {
      return cached;
    }
    final visible = widget.candles.sublist(start, end);
    _cachedVisibleSource = widget.candles;
    _cachedVisibleStart = start;
    _cachedVisibleEnd = end;
    _cachedVisibleCandleRevision = widget.candleRevision.value;
    _cachedVisibleCandles = visible;
    return visible;
  }
 
  List<Mt5IndicatorSeries> _indicatorSeriesForFullHistory() {
    if (widget.indicators.isEmpty || widget.candles.isEmpty) {
      return const [];
    }
    final signature = widget.indicators.map((e) => e.signature).join(';');
    final now = DateTime.now();
    final computedAt = _cachedIndicatorComputedAt;
    final withinRefreshWindow = computedAt != null &&
        now.difference(computedAt) >= Duration.zero &&
        now.difference(computedAt) < const Duration(milliseconds: 500);
    final sameHistory = identical(_cachedIndicatorSource, widget.candles) &&
        _cachedIndicatorLength == widget.candles.length &&
        _cachedIndicatorLastTime == widget.candles.last.time &&
        (_cachedIndicatorCandleRevision == widget.candleRevision.value || withinRefreshWindow);
    if (sameHistory && _cachedIndicatorSignature == signature) {
      return _cachedIndicatorSeries;
    }

    final len = widget.candles.length;
    final opens = List<double>.generate(len, (i) => widget.candles[i].open, growable: false);
    final highs = List<double>.generate(len, (i) => widget.candles[i].high, growable: false);
    final lows = List<double>.generate(len, (i) => widget.candles[i].low, growable: false);
    final closes = List<double>.generate(len, (i) => widget.candles[i].close, growable: false);
    final volumes = List<double>.generate(len, (i) => widget.candles[i].volume.toDouble(), growable: false);
    final series = widget.indicators
        .map(
          (config) => Mt5IndicatorEngine.calculateOne(
            config,
            opens: opens,
            highs: highs,
            lows: lows,
            closes: closes,
            volumes: volumes,
          ),
        )
        .toList(growable: false);

    _cachedIndicatorSource = widget.candles;
    _cachedIndicatorComputedAt = now;
    _cachedIndicatorLastTime = widget.candles.last.time;
    _cachedIndicatorLength = widget.candles.length;
    _cachedIndicatorCandleRevision = widget.candleRevision.value;
    _cachedIndicatorSignature = signature;
    _cachedIndicatorSeries = series;
    return series;
  }

  @override
  void didUpdateWidget(covariant _CandleChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.crosshairToolActive != oldWidget.crosshairToolActive) {
      if (widget.crosshairToolActive) {
        final visible = _visibleCandles;
        _measureAnchorGlobalIndex = null;
        _measureAnchorPrice = null;
        _measureTargetGlobalIndex = null;
        _measureTargetPrice = null;
        if (visible.isNotEmpty) {
          _selectedIndex = (visible.length ~/ 2).clamp(0, visible.length - 1).toInt();
          _crosshairPrice = visible[_selectedIndex!].close;
        }
      } else {
        _selectedIndex = null;
        _crosshairPrice = null;
        _measureAnchorGlobalIndex = null;
        _measureAnchorPrice = null;
        _measureTargetGlobalIndex = null;
        _measureTargetPrice = null;
      }
    }
    // When the user is browsing history, keep the same historical time range
    // in place as new live candles arrive. At the live edge (_endOffset == 0),
    // the newest candle continues updating at the right edge.
    final latestCandleTime =
        widget.candles.isEmpty ? null : widget.candles.last.time;
    if (_knownLastCandleTime != null &&
        latestCandleTime != null &&
        latestCandleTime > _knownLastCandleTime! &&
        _endOffset > 0) {
      final appendedCount =
          math.max(1, widget.candles.length - _knownCandleCount).toInt();
      final maxOffset = math.max(0, widget.candles.length - _visibleCount);
      _endOffset = (_endOffset + appendedCount).clamp(0, maxOffset).toInt();
      _gestureStartEndOffset = (_gestureStartEndOffset + appendedCount).clamp(0, maxOffset).toInt();
      _flingBaseEndOffset = (_flingBaseEndOffset + appendedCount).clamp(0, maxOffset).toInt();
    }
    _knownCandleCount = widget.candles.length;
    _knownLastCandleTime = latestCandleTime;

    final prependedCount = widget.candles.length - oldWidget.candles.length;
    final historyWasPrepended = prependedCount > 0 &&
        oldWidget.candles.isNotEmpty &&
        widget.candles.isNotEmpty &&
        widget.candles.first.time < oldWidget.candles.first.time &&
        widget.candles.last.time == oldWidget.candles.last.time;
    if (historyWasPrepended) {
      // Keep the same candle anchored under the viewport after older bars arrive,
      // including active drag/fling anchors so mid-scroll fetches never snap back.
      final maxOffset = math.max(0, widget.candles.length - _visibleCount);
      _endOffset = (_endOffset + prependedCount).clamp(0, maxOffset).toInt();
      _gestureStartEndOffset = (_gestureStartEndOffset + prependedCount).clamp(0, maxOffset).toInt();
      _flingBaseEndOffset = (_flingBaseEndOffset + prependedCount).clamp(0, maxOffset).toInt();
      _selectedIndex = null;
    } else {
      _endOffset = _endOffset.clamp(_minEndOffset, _maxEndOffset).toInt();
    }
    final historyChanged = oldWidget.candles.length != widget.candles.length ||
        (oldWidget.loadingOlder && !widget.loadingOlder);
    if (historyChanged && widget.hasMoreHistory && !widget.loadingOlder) {
      // Continue paging when a short batch was prepended while the viewport
      // is still near the oldest loaded candle (common on W1/MN1).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _maybePrefetchOlderHistory();
      });
    }
  }

  // Prefetch before the viewport reaches the oldest loaded candle. The
  // end-offset anchor keeps the visible time range stable when data is prepended.
  void _maybePrefetchOlderHistory() {
    if (!widget.hasMoreHistory || widget.loadingOlder || widget.onLoadOlderHistory == null) return;
    // Start loading well before the viewport reaches the oldest cached bars.
    // This gives the history request time to complete while the user is still
    // browsing the current batch, avoiding a hard stop at the history edge.
    final firstVisibleIndex = widget.candles.length - _endOffset - _visibleCount;
    if (firstVisibleIndex <= 150) widget.onLoadOlderHistory!();
  }

  void _onFlingTick() {
    if (!mounted || _flingController == null || _lastChartWidth <= 0) return;
    _applyPanPixelDelta(
      _flingController!.value,
      _flingBaseEndOffset,
      _flingBasePanPx,
      _lastChartWidth,
    );
  }

  void _applyPanPixelDelta(
    double totalDx,
    int baseEndOffset,
    double basePanPx,
    double width,
  ) {
    final plotWidth = math.max(1.0, width - 56.0);
    final candleWidth = plotWidth / _visibleCount;
    if (candleWidth <= 0) return;
    final combinedPx = totalDx + basePanPx;
    final exactShift = combinedPx / candleWidth;
    final candleShift = exactShift.truncate();
    var nextEndOffset = baseEndOffset + candleShift;
    var nextPanPx = (exactShift - candleShift) * candleWidth;
    if (nextEndOffset <= _minEndOffset) {
      nextEndOffset = _minEndOffset;
      if (combinedPx <= 0) {
        nextPanPx = 0.0;
        _flingController?.stop();
      }
    } else if (nextEndOffset >= _maxEndOffset) {
      nextEndOffset = _maxEndOffset;
      if (combinedPx >= 0) {
        nextPanPx = 0.0;
        _flingController?.stop();
      }
    }
    if (nextEndOffset != _endOffset || (nextPanPx - _subPixelPanX).abs() > 0.1) {
      setState(() {
        _endOffset = nextEndOffset;
        _subPixelPanX = nextPanPx;
        _selectedIndex = null;
      });
      _maybePrefetchOlderHistory();
    }
  }

  void _shiftViewport(int candleCount) {
    if (widget.candles.isEmpty) return;
    setState(() {
      _endOffset = (_endOffset + candleCount)
          .clamp(0, _maxEndOffset)
          .toInt();
      _selectedIndex = null;
    });
    _maybePrefetchOlderHistory();
  }

  void _jumpToLatest() {
    _flingController?.stop();
    if (_endOffset == 0 && _subPixelPanX == 0.0) return;
    setState(() {
      _endOffset = 0;
      _subPixelPanX = 0.0;
      _selectedIndex = null;
    });
  }

  double? _chartPriceValue(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final raw = row[key];
      if (raw is num) return raw.toDouble();
      if (raw != null) {
        final value = double.tryParse(raw.toString().replaceAll(',', '').trim());
        if (value != null && value.isFinite) return value;
      }
    }
    return null;
  }

  double? _priceAt(Offset point, double width, double height) {
    if (_visibleCandles.isEmpty || point.dx < 8 || point.dx > width - 56) return null;
    final values = <double>[..._visibleCandles.expand((c) => <double>[c.low, c.high])];
    final liveBid = widget.liveBidListenable.value;
    if (liveBid != null && liveBid > 0) values.add(liveBid);
    for (final row in _displayPositions) {
      for (final keys in <List<String>>[
        ['price_open', 'open_price', 'openPrice', 'entry_price', 'price'],
        ['stop_loss', 'sl', 'StopLoss', 'stopLoss'],
        ['take_profit', 'tp', 'TakeProfit', 'takeProfit'],
      ]) {
        final value = _chartPriceValue(row, keys);
        if (value != null && value > 0) values.add(value);
      }
    }
    final minPrice = values.reduce(math.min);
    final maxPrice = values.reduce(math.max);
    final range = (maxPrice - minPrice).abs();
    final pad = range == 0 ? maxPrice.abs() * 0.001 + 0.01 : range * 0.08;
    final baseRange = range + 2 * pad;
    final center = (maxPrice + minPrice) / 2 + _priceScaleOffset * baseRange;
    final half = baseRange / (2 * _priceScaleFactor.clamp(0.35, 5.0));
    final oscillatorCount = widget.indicators.where((i) => !i.type.isOverlay).length;
    final plotTop = 12.0;
    final plotBottom = _computeChartPricePaneBottom(height, oscillatorCount);
    if (point.dy < plotTop || point.dy > plotBottom) return null;
    final fraction = (plotBottom - point.dy) / (plotBottom - plotTop);
    return center - half + fraction * half * 2;
  }

  double? _priceToScreenY(double price, double width, double height) {
    final visible = _visibleCandles;
    if (visible.isEmpty) return null;
    final values = <double>[...visible.expand((c) => <double>[c.low, c.high])];
    final liveBid = widget.liveBidListenable.value;
    if (liveBid != null && liveBid > 0) values.add(liveBid);
    for (final row in _displayPositions) {
      for (final keys in <List<String>>[
        ['price_open', 'open_price', 'openPrice', 'entry_price', 'price'],
        ['stop_loss', 'sl', 'StopLoss', 'stopLoss'],
        ['take_profit', 'tp', 'TakeProfit', 'takeProfit'],
      ]) {
        final value = _chartPriceValue(row, keys);
        if (value != null && value > 0) values.add(value);
      }
    }
    final minPrice = values.reduce(math.min), maxPrice = values.reduce(math.max);
    final range = (maxPrice - minPrice).abs();
    final pad = range == 0 ? maxPrice.abs() * 0.001 + 0.01 : range * 0.08;
    final baseRange = range + 2 * pad;
    final center = (maxPrice + minPrice) / 2 + _priceScaleOffset * baseRange;
    final half = baseRange / (2 * _priceScaleFactor.clamp(0.35, 5.0));
    final oscillatorCount = widget.indicators.where((i) => !i.type.isOverlay).length;
    final top = 12.0;
    final bottom = _computeChartPricePaneBottom(height, oscillatorCount);
    final fraction = (price - (center - half)) / (half * 2);
    return bottom - fraction * (bottom - top);
  }

  ({String field, double value})? _hitTestPendingPreviewLevel(Offset point, double width, double height) {
    final preview = widget.pendingPreview;
    if (preview == null || point.dx < 0 || point.dx > width) return null;
    ({String field, double value})? nearest;
    var distance = 22.0;
    final candidates = <({String field, double? value})>[
      (field: 'sl', value: preview.sl),
      (field: 'tp', value: preview.tp),
      (field: 'triggerPrice', value: preview.triggerPrice),
      (field: 'price', value: preview.price > 0 ? preview.price : null),
    ];
    for (final item in candidates) {
      final value = item.value;
      if (value == null || !value.isFinite || value <= 0) continue;
      final y = _priceToScreenY(value, width, height);
      if (y == null) continue;
      final delta = (point.dy - y).abs();
      if (delta < distance) {
        distance = delta;
        nearest = (field: item.field, value: value);
      }
    }
    return nearest;
  }

  ({Map<String, dynamic> position, bool isStopLoss})? _hitTestPositionLevel(Offset point, double width, double height) {
    // The level tag is painted on the right-hand price axis. Accept
    // touches across the full chart width, not only inside the candle plot.
    if (point.dx < 0 || point.dx > width) return null;
    ({Map<String, dynamic> position, bool isStopLoss})? nearest;
    var distance = 20.0;
    for (final row in _displayPositions) {
      for (final level in <({List<String> keys, bool isSl})>[
        (keys: ['stop_loss', 'sl', 'StopLoss', 'stopLoss'], isSl: true),
        (keys: ['take_profit', 'tp', 'TakeProfit', 'takeProfit'], isSl: false),
      ]) {
        final value = _chartPriceValue(row, level.keys);
        if (value == null || value <= 0) continue;
        final y = _priceToScreenY(value, width, height);
        if (y == null) continue;
        final delta = (point.dy - y).abs();
        if (delta < distance) { distance = delta; nearest = (position: row, isStopLoss: level.isSl); }
      }
    }
    return nearest;
  }

  Map<String, dynamic>? _hitTestPositionEntry(Offset point, double width, double height) {
    if (point.dx < 0 || point.dx > width) return null;
    Map<String, dynamic>? nearest;
    var distance = 34.0;
    for (final row in _displayPositions) {
      final entry = _chartPriceValue(row, ['price_open', 'open_price', 'openPrice', 'entry_price', 'price']);
      if (entry == null || entry <= 0) continue;
      final y = _priceToScreenY(entry, width, height);
      if (y == null) continue;
      final delta = (point.dy - y).abs();
      if (delta < distance) { distance = delta; nearest = row; }
    }
    return nearest;
  }

  double _snapPriceToCandleExtremum(double price) {
    final visible = _visibleCandles;
    if (visible.isEmpty) return price;
    final minPrice = visible.map((candle) => candle.low).reduce(math.min);
    final maxPrice = visible.map((candle) => candle.high).reduce(math.max);
    final range = (maxPrice - minPrice).abs();
    final tolerance =
        range == 0 ? price.abs() * 0.001 + 0.01 : range * 0.035;
    var snappedPrice = price;
    var nearestDistance = tolerance;
    for (final candle in visible) {
      for (final candidate in [candle.high, candle.low]) {
        final distance = (candidate - price).abs();
        if (distance < nearestDistance) {
          nearestDistance = distance;
          snappedPrice = candidate;
        }
      }
    }
    return snappedPrice;
  }

   double _drawingAnchorX(int? t,double x,double w) {
    final v=_visibleCandles;
    final plotWidth = w - 56;
    if (v.isEmpty || plotWidth <= 0) return 8 + plotWidth * x;
    if(t==null)return 8 + plotWidth * x;
    if(v.length==1)return 8 + plotWidth * 0.5;
    var i=0;while(i<v.length-2&&v[i+1].time<t){i++;}
    final j=math.min(i+1,v.length-1).toInt(),a=v[i].time,b=v[j].time;
    final f=b==a?0.0:(t-a)/(b-a);
    return 8 + plotWidth * ((i+f+0.5)/v.length);
  }
  int? _timeAtChartX(Offset p,double w) {
    final v=_visibleCandles,pw=w-56;if(v.isEmpty||pw<=0)return null;
    final i=((p.dx-8)/pw*v.length-0.5).clamp(0.0,v.length-1.0).toDouble();
    final a=i.floor(),b=math.min(a+1,v.length-1).toInt();
    return (v[a].time+(v[b].time-v[a].time)*(i-a)).round();
  }
  int? _hitTestDrawingEndpoint(
    int drawingIndex,
    Offset point,
    double width,
    double height,
  ) {
    if (drawingIndex < 0 || drawingIndex >= widget.drawings.length) return null;
    final drawing = widget.drawings[drawingIndex];
    if (drawing.type != _DrawingTool.trendline &&
        drawing.type != _DrawingTool.fibonacci) return null;
    final visible = _visibleCandles;
    if (visible.isEmpty) return null;
    final currentPrice = _priceAt(point, width, height);
    if (currentPrice == null) return null;
    final minPrice = visible.map((candle) => candle.low).reduce(math.min);
    final maxPrice = visible.map((candle) => candle.high).reduce(math.max);
    final range = (maxPrice - minPrice).abs();
    final priceTolerance =
        (range == 0 ? maxPrice.abs() * 0.001 + 0.01 : range * 0.08) * 0.16;
    final normalizedX =
        ((point.dx - 8) / (width - 56)).clamp(0.0, 1.0).toDouble();
    final ax1=(_drawingAnchorX(drawing.time1,drawing.x1,width)-8)/(width-56);
    final ax2=(_drawingAnchorX(drawing.time2,drawing.x2,width)-8)/(width-56);
    final xTolerance = 18 / (width - 56);
    final firstDistance = math.sqrt(
      math.pow((normalizedX - ax1) / xTolerance, 2) +
          math.pow((currentPrice - drawing.price1) / priceTolerance, 2),
    );
    final secondDistance = math.sqrt(
      math.pow((normalizedX - ax2) / xTolerance, 2) +
          math.pow((currentPrice - drawing.price2) / priceTolerance, 2),
    );
    if (firstDistance > 1 && secondDistance > 1) return null;
    return firstDistance <= secondDistance ? 1 : 2;
  }

  int? _hitTestDrawing(Offset point, double width, double height) {
    if (widget.drawings.isEmpty || point.dx < 8 || point.dx > width - 56) return null;
    final price = _priceAt(point, width, height);
    if (price == null) return null;
    final visible = _visibleCandles;
    final minPrice = visible.map((c) => c.low).reduce(math.min);
    final maxPrice = visible.map((c) => c.high).reduce(math.max);
    final range = (maxPrice - minPrice).abs();
    final tolerance = (range == 0 ? maxPrice.abs() * 0.001 + 0.01 : range * 0.08) * 0.08;
    final x = ((point.dx - 8) / (width - 56)).clamp(0.0, 1.0);
    for (var i = widget.drawings.length - 1; i >= 0; i--) {
      final d = widget.drawings[i];
      final dx1=(_drawingAnchorX(d.time1,d.x1,width)-8)/(width-56);
      final dx2=(_drawingAnchorX(d.time2,d.x2,width)-8)/(width-56);
      if (d.type == _DrawingTool.horizontal && (price - d.price1).abs() <= tolerance) return i;
      if (d.type == _DrawingTool.trendline) {
        final span = dx2 - dx1;
        final t = span.abs() < 0.0001 ? 0.0 : ((x - dx1) / span).clamp(0.0, 1.0);
        final expected = d.price1 + (d.price2 - d.price1) * t;
        if (x >= math.min(dx1, dx2) - 0.02 && x <= math.max(dx1, dx2) + 0.02 && (price - expected).abs() <= tolerance) return i;
      }
      if (d.type == _DrawingTool.fibonacci) {
        for (final level in const [0.0, 0.236, 0.382, 0.5, 0.618, 0.786, 1.0]) {
          final levelPrice = d.price1 + (d.price2 - d.price1) * level;
          if ((price - levelPrice).abs() <= tolerance) return i;
        }
      }
    }
    return null;
  }

  void _selectAt(double localX, double width, {double? localY, double? height}) {
    final plotWidth = width - 56;
    final visible = _visibleCandles;
    if (plotWidth <= 0 || visible.isEmpty) return;
    // Candles use the full plot width; horizontal dragging controls history.
    final totalSlots = math.max(1, visible.length + _futurePaddingSlots);
    final index = ((localX - 8) / plotWidth * totalSlots)
        .floor()
        .clamp(0, visible.length - 1).toInt();
    final pointerPrice = localY != null && height != null
        ? _priceAt(Offset(localX, localY), width, height)
        : null;
    final nextPrice = pointerPrice ?? visible[index].close;
    if (_selectedIndex != index || _crosshairPrice != nextPrice) {
      setState(() {
        _selectedIndex = index;
        _crosshairPrice = nextPrice;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: widget.quoteRevision,
      builder: (context, quoteRevision, child) {
        final visible = _visibleCandles;
        final muted = Theme.of(context).colorScheme.onSurfaceVariant;
        return Column(
      children: [
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.candlestick_chart, size: 38, color: muted),
                      const SizedBox(height: 8),
                      Text('Waiting for MT5 candle history', style: TextStyle(color: muted, fontWeight: FontWeight.w600)),
                    ],
                  ),
                )
              : LayoutBuilder(
            builder: (context, constraints) => GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                if (widget.crosshairToolActive && widget.drawingTool == _DrawingTool.none) {
                  return;
                }
                if (_hitTestLivePriceTag(
                  details.localPosition,
                  constraints.maxWidth,
                  constraints.maxHeight,
                )) {
                  setState(() => _showCandleCountdown = !_showCandleCountdown);
                  return;
                }
                // Recognize SL/TP touches on both the dashed line and its
                // price-axis label. This also makes the level visibly selectable.
                if (widget.drawingTool == _DrawingTool.none) {
                  if (widget.pendingPreview != null &&
                      _hitTestPendingPreviewLevel(
                        details.localPosition,
                        constraints.maxWidth,
                        constraints.maxHeight,
                      ) != null) {
                    return;
                  }
                  // Resolve SL/TP before the entry line so a nearby
                  // protection level remains directly selectable.
                  final level = _hitTestPositionLevel(
                    details.localPosition,
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  if (level != null) {
                    widget.onPositionSelected(level.position);
                    return;
                  }
                  final entryPosition = _hitTestPositionEntry(
                    details.localPosition,
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  if (entryPosition != null) {
                    widget.onPositionSelected(entryPosition);
                    return;
                  }
                  if (widget.selectedPosition != null) {
                    // Empty chart space dismisses the sheet; entry and SL/TP
                    // hit targets above remain interactive.
                    widget.onPositionDismissed();
                    return;
                  }
                }
                if (widget.drawingTool == _DrawingTool.horizontal) {
                  final price = _priceAt(details.localPosition, constraints.maxWidth, constraints.maxHeight);
                  if (price != null) {
                    final snapped = _snapPriceToCandleExtremum(price);
                    widget.onDrawingCreated(_ChartDrawing(
                      type: _DrawingTool.horizontal,
                      price1: snapped,
                      price2: snapped,
                    ));
                  }
                } else if (widget.drawingTool == _DrawingTool.none) {
                  final hit = _hitTestDrawing(details.localPosition, constraints.maxWidth, constraints.maxHeight);
                  widget.onDrawingSelected(hit);
                  if (hit == null && _selectedIndex != null) {
                    setState(() {
                      _selectedIndex = null;
                      _crosshairPrice = null;
                    });
                  }
                }
              },
              onTapUp: (details) {
                if (widget.crosshairToolActive && widget.drawingTool == _DrawingTool.none) {
                  final visible = _visibleCandles;
                  if (visible.isEmpty) return;
                  final visibleStart = _cachedVisibleStart < 0 ? 0 : _cachedVisibleStart;
                  if (_measureAnchorGlobalIndex == null) {
                    final anchorLocal = (_selectedIndex ?? (visible.length ~/ 2)).clamp(0, visible.length - 1).toInt();
                    final anchorPrice = _crosshairPrice ?? visible[anchorLocal].close;
                    _measureAnchorGlobalIndex = visibleStart + anchorLocal;
                    _measureAnchorPrice = anchorPrice;
                  }
                  _selectAt(
                    details.localPosition.dx,
                    constraints.maxWidth,
                    localY: details.localPosition.dy,
                    height: constraints.maxHeight,
                  );
                  if (_selectedIndex != null) {
                    setState(() {
                      _measureTargetGlobalIndex = visibleStart + _selectedIndex!;
                      _measureTargetPrice = _crosshairPrice ?? visible[_selectedIndex!].close;
                    });
                  }
                  return;
                }
                if (!widget.isOrderSheetOpen ||
                    widget.onOrderSheetDismissed == null ||
                    widget.drawingTool != _DrawingTool.none) {
                  return;
                }
                if (_hitTestLivePriceTag(
                  details.localPosition,
                  constraints.maxWidth,
                  constraints.maxHeight,
                )) {
                  return;
                }
                if (widget.pendingPreview != null &&
                    _hitTestPendingPreviewLevel(
                      details.localPosition,
                      constraints.maxWidth,
                      constraints.maxHeight,
                    ) != null) {
                  return;
                }
                if (_hitTestPositionLevel(
                      details.localPosition,
                      constraints.maxWidth,
                      constraints.maxHeight,
                    ) != null ||
                    _hitTestPositionEntry(
                      details.localPosition,
                      constraints.maxWidth,
                      constraints.maxHeight,
                    ) != null) {
                  return;
                }
                widget.onOrderSheetDismissed!();
              },
              onLongPressStart: (details) => _selectAt(details.localPosition.dx, constraints.maxWidth, localY: details.localPosition.dy, height: constraints.maxHeight),
              onLongPressMoveUpdate: (details) => _selectAt(details.localPosition.dx, constraints.maxWidth, localY: details.localPosition.dy, height: constraints.maxHeight),
              onScaleStart: (details) {
                _flingController?.stop();
                _hadPinchInGesture = details.pointerCount >= 2;
                _lastChartWidth = constraints.maxWidth;
                _movingDrawing = false;
                _movingDrawingEndpoint = null;
                _draggingPendingField = null;
                _pendingDragYOffset = 0.0;
                _draggingPositionLevel = null;
                _positionDragYOffset = 0;
                _draggingMeasureAnchor = false;
                if (widget.crosshairToolActive &&
                    _measureAnchorGlobalIndex != null &&
                    _measureAnchorPrice != null &&
                    details.pointerCount == 1) {
                  final visible = _visibleCandles;
                  final visibleStart = _cachedVisibleStart < 0 ? 0 : _cachedVisibleStart;
                  final localAnchorIdx = _measureAnchorGlobalIndex! - visibleStart;
                  final totalSlots = math.max(1, visible.length + _futurePaddingSlots);
                  final step = (constraints.maxWidth - 56) / totalSlots;
                  final x1 = 8.0 + step * (localAnchorIdx + 0.5) + _subPixelPanX;
                  final y1 = _priceToScreenY(_measureAnchorPrice!, constraints.maxWidth, constraints.maxHeight);
                  if (y1 != null && (details.localFocalPoint - Offset(x1, y1)).distance <= 32.0) {
                    _draggingMeasureAnchor = true;
                  }
                }
                if (widget.pendingPreview != null &&
                    widget.onPendingPreviewLevelChanged != null &&
                    widget.drawingTool == _DrawingTool.none &&
                    details.pointerCount == 1) {
                  final hit = _hitTestPendingPreviewLevel(details.localFocalPoint, constraints.maxWidth, constraints.maxHeight);
                  if (hit != null) {
                    _draggingPendingField = hit.field;
                    final lineY = _priceToScreenY(hit.value, constraints.maxWidth, constraints.maxHeight);
                    if (lineY != null) _pendingDragYOffset = details.localFocalPoint.dy - lineY;
                  }
                }
                if (_draggingPendingField == null &&
                    widget.allowPositionLevelDrag &&
                    widget.drawingTool == _DrawingTool.none &&
                    details.pointerCount == 1) {
                  _draggingPositionLevel = _hitTestPositionLevel(details.localFocalPoint, constraints.maxWidth, constraints.maxHeight);
                  if (_draggingPositionLevel != null) {
                    final levelKeys = _draggingPositionLevel!.isStopLoss
                        ? ['stop_loss', 'sl', 'StopLoss', 'stopLoss']
                        : ['take_profit', 'tp', 'TakeProfit', 'takeProfit'];
                    final currentLevel = _chartPriceValue(_draggingPositionLevel!.position, levelKeys);
                    final lineY = currentLevel == null ? null : _priceToScreenY(currentLevel, constraints.maxWidth, constraints.maxHeight);
                    if (lineY != null) _positionDragYOffset = details.localFocalPoint.dy - lineY;
                    widget.onPositionSelected(_draggingPositionLevel!.position);
                  }
                }
                final selected = widget.selectedDrawingIndex;
                if (_draggingPendingField == null &&
                    _draggingPositionLevel == null &&
                    widget.drawingTool == _DrawingTool.none &&
                    selected != null &&
                    selected >= 0 &&
                    selected < widget.drawings.length &&
                    _hitTestDrawing(
                          details.localFocalPoint,
                          constraints.maxWidth,
                          constraints.maxHeight,
                        ) == selected) {
                  final startPrice = _priceAt(
                    details.localFocalPoint,
                    constraints.maxWidth,
                    constraints.maxHeight,
                  );
                  if (startPrice != null) {
                    _movingDrawing = true;
                    _movingDrawingEndpoint = _hitTestDrawingEndpoint(
                      selected,
                      details.localFocalPoint,
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    _moveStartPoint = details.localFocalPoint;
                    _moveStartPrice = startPrice;
                    _moveOriginal = widget.drawings[selected];
                  }
                }
                if ((widget.drawingTool == _DrawingTool.trendline || widget.drawingTool == _DrawingTool.fibonacci) && details.pointerCount == 1) {
                  _drawStart = details.localFocalPoint;
                  _drawCurrent = details.localFocalPoint;
                }
                _gestureStartX = details.focalPoint.dx;
                _gestureStartY = details.focalPoint.dy;
                _gestureStartFocalPoint = details.focalPoint;
                _gestureStartCount = _visibleCount;
                _gestureStartEndOffset = _endOffset;
                _gestureStartPanOffsetPx = _subPixelPanX;
                _gestureStartScaleFactor = _priceScaleFactor;
                _gestureStartScaleOffset = _priceScaleOffset;
               },
              onScaleUpdate: (details) {
                if (_draggingPendingField != null && details.pointerCount == 1) {
                  final adjustedPoint = Offset(details.localFocalPoint.dx, details.localFocalPoint.dy - _pendingDragYOffset);
                  final rawPrice = _priceAt(adjustedPoint, constraints.maxWidth, constraints.maxHeight);
                  final increment = widget.tickSize > 0
                      ? widget.tickSize
                      : widget.pointSize > 0
                          ? widget.pointSize
                          : math.pow(10, -widget.priceDigits).toDouble();
                  final price = rawPrice == null || !rawPrice.isFinite
                      ? null
                      : (rawPrice / increment).roundToDouble() * increment;
                  if (price != null && price.isFinite && price > 0) {
                    widget.onPendingPreviewLevelChanged?.call(_draggingPendingField!, price);
                  }
                } else if (_draggingPositionLevel != null && details.pointerCount == 1) {
                  // Keep the initial finger-to-line offset to prevent a jump
                  // when the user grabs the line by its touch target.
                  final adjustedPoint = Offset(details.localFocalPoint.dx, details.localFocalPoint.dy - _positionDragYOffset);
                  final rawPrice = _priceAt(adjustedPoint, constraints.maxWidth, constraints.maxHeight);
                  final increment = widget.tickSize > 0
                      ? widget.tickSize
                      : widget.pointSize > 0
                          ? widget.pointSize
                          : math.pow(10, -widget.priceDigits).toDouble();
                  final price = rawPrice == null || !rawPrice.isFinite
                      ? null
                      : (rawPrice / increment).roundToDouble() * increment;
                  if (price != null && price.isFinite && price > 0) {
                    widget.onPositionLevelChanged(_draggingPositionLevel!.position, _draggingPositionLevel!.isStopLoss, price);
                  }
                } else if (_movingDrawing && _moveStartPoint != null && _moveStartPrice != null && _moveOriginal != null && details.pointerCount == 1) {
                  final selected = widget.selectedDrawingIndex;
                  final currentPrice = _priceAt(details.localFocalPoint, constraints.maxWidth, constraints.maxHeight);
                  if (selected != null && currentPrice != null) {
                    final deltaPrice = currentPrice - _moveStartPrice!;
                    final deltaX = (details.localFocalPoint.dx - _moveStartPoint!.dx) / (constraints.maxWidth - 56);
                    final original = _moveOriginal!;
                    if (_movingDrawingEndpoint == 1) {
                      widget.onDrawingUpdated(
                        selected,
                        original.copyWith(
                          price1: currentPrice,
                          x1: ((details.localFocalPoint.dx - 8) /
                                  (constraints.maxWidth - 56)).clamp(0.0, 1.0).toDouble(),
                          time1: _timeAtChartX(details.localFocalPoint,constraints.maxWidth),
                        ),
                      );
                    } else if (_movingDrawingEndpoint == 2) {
                      widget.onDrawingUpdated(
                        selected,
                        original.copyWith(
                          price2: currentPrice,
                          x2: ((details.localFocalPoint.dx - 8) /
                                  (constraints.maxWidth - 56)).clamp(0.0, 1.0).toDouble(),
                          time2: _timeAtChartX(details.localFocalPoint,constraints.maxWidth),
                        ),
                      );
                    } else {
                      final ct=_timeAtChartX(details.localFocalPoint,constraints.maxWidth);
                      final st=_timeAtChartX(_moveStartPoint!,constraints.maxWidth);
                      final dt=ct!=null&&st!=null?ct-st:0;
                      widget.onDrawingUpdated(selected,original.copyWith(
                        price1:original.price1+deltaPrice,price2:original.price2+deltaPrice,
                        x1:(original.x1+deltaX).clamp(0.0,1.0).toDouble(),
                        x2:(original.x2+deltaX).clamp(0.0,1.0).toDouble(),
                        time1:original.time1==null?null:original.time1!+dt,
                        time2:original.time2==null?null:original.time2!+dt,
                      ));
                    }
                  }
                } else if ((widget.drawingTool == _DrawingTool.trendline || widget.drawingTool == _DrawingTool.fibonacci) && details.pointerCount == 1 && _drawStart != null) {
                  setState(() => _drawCurrent = details.localFocalPoint);
                } else if (details.pointerCount >= 2) {
                  _hadPinchInGesture = true;
                  // Multi-touch chart navigation: pinch on the plot zooms time;
                  // pinch on the price axis zooms price. Vertical panning is disabled.
                  final startPoint = _gestureStartFocalPoint ?? details.focalPoint;
                  final delta = details.focalPoint - startPoint;
                  if (startPoint.dx >= constraints.maxWidth - 56) {
                    final nextScale = (_gestureStartScaleFactor * details.scale)
                        .clamp(0.35, 5.0)
                        .toDouble();
                    setState(() {
                      _priceScaleFactor = nextScale;
                    });
                  } else {
                    // Allow closer horizontal zoom while retaining enough
                    // candles for stable rendering and selection.
                    final nextCount = (_gestureStartCount / details.scale)
                        .round()
                        .clamp(5, 500)
                        .toInt();
                    final candleWidth =
                        (constraints.maxWidth - 56) / _gestureStartCount;
                    // Match direct-manipulation chart panning:
                    // dragging right moves candles right and reveals older bars.
                    final horizontalShift = candleWidth <= 0
                        ? 0
                        : (delta.dx / candleWidth).round();
                    setState(() {
                      _visibleCount = nextCount;
                      _endOffset = (_gestureStartEndOffset + horizontalShift)
                          .clamp(-math.max(0, nextCount - 2), math.max(0, widget.candles.length - nextCount))
                          .toInt();
                      _selectedIndex = null;
                    });
                    _maybePrefetchOlderHistory();
                  }
                } else if (widget.crosshairToolActive && details.pointerCount == 1) {
                  _selectAt(
                    details.localFocalPoint.dx,
                    constraints.maxWidth,
                    localY: details.localFocalPoint.dy,
                    height: constraints.maxHeight,
                  );
                  if (_measureAnchorGlobalIndex != null && _selectedIndex != null) {
                    final visibleStart = _cachedVisibleStart < 0 ? 0 : _cachedVisibleStart;
                    setState(() {
                      if (_draggingMeasureAnchor) {
                        _measureAnchorGlobalIndex = visibleStart + _selectedIndex!;
                        _measureAnchorPrice = _crosshairPrice;
                      } else {
                        _measureTargetGlobalIndex = visibleStart + _selectedIndex!;
                        _measureTargetPrice = _crosshairPrice;
                      }
                    });
                  }
                } else if (_gestureStartX != null &&
                    _gestureStartX! < constraints.maxWidth - 56 &&
                    !_hadPinchInGesture) {
                  _applyPanPixelDelta(
                    details.focalPoint.dx - _gestureStartX!,
                    _gestureStartEndOffset,
                    _gestureStartPanOffsetPx,
                    constraints.maxWidth,
                  );
                }
              },
              onScaleEnd: (details) async {
                final canFling = !_movingDrawing &&
                    !widget.crosshairToolActive &&
                    _draggingPendingField == null &&
                    _draggingPositionLevel == null &&
                    !_hadPinchInGesture &&
                    widget.drawingTool == _DrawingTool.none &&
                    _gestureStartX != null &&
                    _gestureStartX! < constraints.maxWidth - 56;
                _movingDrawing = false;
                _movingDrawingEndpoint = null;
                _draggingMeasureAnchor = false;
                _draggingPendingField = null;
                _pendingDragYOffset = 0.0;
                _draggingPositionLevel = null;
                _moveStartPoint = null;
                _moveStartPrice = null;
                _moveOriginal = null;
                if ((widget.drawingTool == _DrawingTool.trendline || widget.drawingTool == _DrawingTool.fibonacci) && _drawStart != null && _drawCurrent != null) {
                  final rawA = _priceAt(_drawStart!, constraints.maxWidth, constraints.maxHeight);
                  final rawB = _priceAt(_drawCurrent!, constraints.maxWidth, constraints.maxHeight);
                  if (rawA != null && rawB != null) {
                    final a = _snapPriceToCandleExtremum(rawA);
                    final b = _snapPriceToCandleExtremum(rawB);
                    final plotWidth = constraints.maxWidth - 56;
                    final x1 = ((_drawStart!.dx - 8) / plotWidth).clamp(0.0, 1.0).toDouble();
                    final x2 = ((_drawCurrent!.dx - 8) / plotWidth).clamp(0.0, 1.0).toDouble();
                    widget.onDrawingCreated(_ChartDrawing(type:widget.drawingTool,price1:a,price2:b,x1:x1,x2:x2,
                      time1:_timeAtChartX(_drawStart!,constraints.maxWidth),
                      time2:_timeAtChartX(_drawCurrent!,constraints.maxWidth)));
                  }
                  setState(() { _drawStart = null; _drawCurrent = null; });
                }
                _gestureStartX = null;
                _gestureStartY = null;
                _gestureStartFocalPoint = null;
                _hadPinchInGesture = false;
                final vx = details.velocity.pixelsPerSecond.dx;
                if (canFling && vx.abs() > 60 && _flingController != null) {
                  _flingBaseEndOffset = _endOffset;
                  _flingBasePanPx = _subPixelPanX;
                  _lastChartWidth = constraints.maxWidth;
                  _flingController!.animateWith(
                    FrictionSimulation(0.018, 0.0, vx),
                  );
                }
              },
              child: RepaintBoundary(
                child: CustomPaint(
                size: Size(constraints.maxWidth, constraints.maxHeight),
                painter: _CandlePainter(
                  candles: visible,
                  indicatorSeries: _indicatorSeriesForFullHistory(),
                  indicatorStartIndex: _cachedVisibleStart < 0 ? 0 : _cachedVisibleStart,
                  positions: _displayPositions,
                  symbolMarketDetails: widget.symbolMarketDetails,
                  isDark: widget.isDark,
                  selectedIndex: _selectedIndex,
                  crosshairPrice: _crosshairPrice,
                  allCandles: widget.candles,
                  measureAnchorGlobalIndex: _measureAnchorGlobalIndex,
                  measureAnchorPrice: _measureAnchorPrice,
                  measureTargetGlobalIndex: _measureTargetGlobalIndex,
                  measureTargetPrice: _measureTargetPrice,
                  priceDigits: widget.priceDigits,
                  pointSize: widget.pointSize,
                  tickSize: widget.tickSize,
                  tickValue: widget.tickValue,
                  profitCurrency: widget.profitCurrency,
                  liveBid: widget.liveBidListenable.value,
                  liveAsk: widget.liveAskListenable.value,
                  timeframe: widget.timeframe,
                  drawings: widget.drawings,
                  selectedDrawingIndex: widget.selectedDrawingIndex,
                  drawingTool: widget.drawingTool,
                  previewStart: _drawStart,
                  previewEnd: _drawCurrent,
                  priceScaleFactor: _priceScaleFactor,
                  priceScaleOffset: _priceScaleOffset,
                  panOffsetPx: _subPixelPanX,
                  pendingPreview: widget.pendingPreview,
                  showCountdown: _showCandleCountdown,
                  rightPaddingSlots: _futurePaddingSlots,
                ),
                ),
              ),
            ),
          ),
        ),
        ],
        );
      },
    );
  }
}

class _OrderQuoteValue extends StatelessWidget {
  const _OrderQuoteValue({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(fontSize: 9, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w700)),
      const SizedBox(height: 3),
      Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()])),
    ],
  );
}

class _ChartToolButton extends StatelessWidget {
  const _ChartToolButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 42, height: 34),
        padding: EdgeInsets.zero,
        icon: Icon(icon, size: 18),
      );
}

class _OhlcValue extends StatelessWidget {
  const _OhlcValue({required this.label, required this.value, required this.digits, required this.color});
  final String label;
  final double value;
  final int digits;
  final Color color;

  @override
  Widget build(BuildContext context) => RichText(
    text: TextSpan(
      children: [
        TextSpan(text: '$label ', style: TextStyle(fontSize: 10, color: color.withValues(alpha: 0.75))),
        TextSpan(text: value.toStringAsFixed(digits), style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 4),
      Text(label, style: TextStyle(fontSize: 9, color: Theme.of(context).colorScheme.onSurfaceVariant)),
    ],
  );
}

enum _DrawingTool { none, horizontal, trendline, fibonacci }

class _ChartDrawing {
  const _ChartDrawing({
    required this.type,
    required this.price1,
    required this.price2,
    this.x1 = 0,
    this.x2 = 1,
    this.time1,
    this.time2,
    this.colorValue = 0xFF3B82F6,
    this.lineWidth = 1.5,
    this.lineStyle = 1,
    this.visible = true,
  });
  final _DrawingTool type;
  final double price1;
  final double price2;
  final double x1;
  final double x2;
  final int? time1;
  final int? time2;
  final int colorValue;
  final double lineWidth;
  final int lineStyle; // 0 solid, 1 dashed, 2 dotted
  final bool visible;

  Color get color => Color(colorValue);

  _ChartDrawing copyWith({
    double? price1, double? price2, double? x1, double? x2,
    int? time1, int? time2,
    int? colorValue, double? lineWidth, int? lineStyle, bool? visible,
  }) => _ChartDrawing(
    type: type,
    price1: price1 ?? this.price1,
    price2: price2 ?? this.price2,
    x1: x1 ?? this.x1,
    x2: x2 ?? this.x2,
    time1: time1 ?? this.time1,
    time2: time2 ?? this.time2,
    colorValue: colorValue ?? this.colorValue,
    lineWidth: lineWidth ?? this.lineWidth,
    lineStyle: lineStyle ?? this.lineStyle,
    visible: visible ?? this.visible,
  );

  Map<String, dynamic> toJson() => {
    'type': type.name, 'price1': price1, 'price2': price2, 'x1': x1, 'x2': x2,
    'time1': time1, 'time2': time2,
    'colorValue': colorValue, 'lineWidth': lineWidth, 'lineStyle': lineStyle,
    'visible': visible,
  };

  factory _ChartDrawing.fromJson(Map<String, dynamic> json) => _ChartDrawing(
    type: _DrawingTool.values.firstWhere((tool) => tool.name == json['type'], orElse: () => _DrawingTool.horizontal),
    price1: (json['price1'] as num).toDouble(),
    price2: (json['price2'] as num).toDouble(),
    x1: (json['x1'] as num?)?.toDouble() ?? 0,
    x2: (json['x2'] as num?)?.toDouble() ?? 1,
    time1: (json['time1'] as num?)?.toInt(),
    time2: (json['time2'] as num?)?.toInt(),
    colorValue: (json['colorValue'] as num?)?.toInt() ?? 0xFF3B82F6,
    lineWidth: (json['lineWidth'] as num?)?.toDouble() ?? 1.5,
    lineStyle: (json['lineStyle'] as num?)?.toInt() ?? 1,
    visible: json['visible'] as bool? ?? true,
  );
}

double _computeChartPaneHeight(double height, int oscillatorCount) {
  if (oscillatorCount <= 0) return 0.0;
  return (height * (oscillatorCount == 1 ? 0.16 : oscillatorCount == 2 ? 0.12 : 0.095))
      .clamp(32.0, 84.0)
      .toDouble();
}

double _computeChartPricePaneBottom(double height, int oscillatorCount) {
  final plotBottomBase = height - 18.0;
  if (oscillatorCount <= 0) return plotBottomBase - 10.0;
  final paneHeight = _computeChartPaneHeight(height, oscillatorCount);
  return (plotBottomBase - oscillatorCount * (paneHeight + 14.0) - 10.0)
      .clamp(90.0, plotBottomBase - 10.0)
      .toDouble();
}

class _CandlePainter extends CustomPainter {
  _CandlePainter({
    required this.candles,
    this.indicatorSeries = const [],
    this.indicatorStartIndex = 0,
    this.positions = const [],
    required this.symbolMarketDetails,
    required this.isDark,
    this.selectedIndex,
    this.crosshairPrice,
    this.allCandles = const [],
    this.measureAnchorGlobalIndex,
    this.measureAnchorPrice,
    this.measureTargetGlobalIndex,
    this.measureTargetPrice,
    this.priceDigits = 2,
    this.pointSize = 0.01,
    this.tickSize = 0.01,
    this.tickValue = 0,
    this.profitCurrency = '',
    this.liveBid,
    this.liveAsk,
    required this.timeframe,
    this.drawings = const [],
    this.selectedDrawingIndex,
    this.drawingTool = _DrawingTool.none,
    this.previewStart,
    this.previewEnd,
    this.priceScaleFactor = 1.0,
    this.priceScaleOffset = 0.0,
    this.panOffsetPx = 0.0,
    this.pendingPreview,
    this.rightPaddingSlots = 0,
    this.showCountdown = true,
  });
  final List<ChartCandle> candles;
  final List<Mt5IndicatorSeries> indicatorSeries;
  final int indicatorStartIndex;
  final List<Map<String, dynamic>> positions;
  final Map<String, dynamic> symbolMarketDetails;
  final bool isDark;
  final int? selectedIndex;
  final double? crosshairPrice;
  final List<ChartCandle> allCandles;
  final int? measureAnchorGlobalIndex;
  final double? measureAnchorPrice;
  final int? measureTargetGlobalIndex;
  final double? measureTargetPrice;
  final int priceDigits;
  final double pointSize;
  final double tickSize;
  final double tickValue;
  final String profitCurrency;
  final double? liveBid;
  final double? liveAsk;
  final String timeframe;
  final List<_ChartDrawing> drawings;
  final int? selectedDrawingIndex;
  final _DrawingTool drawingTool;
  final Offset? previewStart;
  final Offset? previewEnd;
  final double priceScaleFactor;
  final double priceScaleOffset;
  final double panOffsetPx;
  final _ChartPendingOrderPreview? pendingPreview;
  // Nullable for compatibility with existing CustomPainter instances
  // retained during Flutter hot reload after this field was introduced.
  final int? rightPaddingSlots;
  final bool showCountdown;

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.isEmpty) return;
    const left = 8.0, right = 48.0, top = 12.0, bottom = 18.0;
    final plotBottomBase = size.height - bottom;
    final overlaySeries = indicatorSeries.where((s) => s.config.type.isOverlay).toList(growable: false);
    final oscillatorSeries = indicatorSeries.where((s) => !s.config.type.isOverlay).toList(growable: false);
    final paneHeight = _computeChartPaneHeight(size.height, oscillatorSeries.length);
    final pricePaneBottom = _computeChartPricePaneBottom(size.height, oscillatorSeries.length);
    final plot = Rect.fromLTRB(left, top, size.width - right, pricePaneBottom);
    if (plot.width <= 0 || plot.height <= 0) return;

    double? positionValue(Map<String, dynamic> row, List<String> keys) {
      for (final key in keys) {
        final raw = row[key];
        if (raw is num) return raw.toDouble();
        if (raw != null) {
          final parsed = double.tryParse(raw.toString().replaceAll(',', '').trim());
          if (parsed != null && parsed.isFinite) return parsed;
        }
      }
      return null;
    }
    final chartPrices = <double>[
      ...candles.expand((c) => <double>[c.low, c.high]),
    ];
    if (liveBid != null && liveBid! > 0) chartPrices.add(liveBid!);
    for (final position in positions) {
      for (final keys in <List<String>>[
        ['price_open', 'open_price', 'openPrice', 'entry_price', 'price'],
        ['stop_loss', 'sl', 'StopLoss', 'stopLoss'],
        ['take_profit', 'tp', 'TakeProfit', 'takeProfit'],
      ]) {
        final value = positionValue(position, keys);
        if (value != null && value > 0) chartPrices.add(value);
      }
    }
    if (pendingPreview != null) {
      if (pendingPreview!.price > 0) chartPrices.add(pendingPreview!.price);
      if (pendingPreview!.triggerPrice != null && pendingPreview!.triggerPrice! > 0) {
        chartPrices.add(pendingPreview!.triggerPrice!);
      }
      if (pendingPreview!.sl != null && pendingPreview!.sl! > 0) chartPrices.add(pendingPreview!.sl!);
      if (pendingPreview!.tp != null && pendingPreview!.tp! > 0) chartPrices.add(pendingPreview!.tp!);
    }
    final minPrice = chartPrices.reduce((a, b) => a < b ? a : b);
    final maxPrice = chartPrices.reduce((a, b) => a > b ? a : b);
    final range = (maxPrice - minPrice).abs();
    final pad = range == 0 ? maxPrice.abs() * 0.001 + 0.01 : range * 0.08;
    final baseLow = minPrice - pad;
    final baseHigh = maxPrice + pad;
    final baseRange = baseHigh - baseLow;
    final center = (baseHigh + baseLow) / 2 + priceScaleOffset * baseRange;
    final halfRange = baseRange / (2 * priceScaleFactor.clamp(0.35, 5.0));
    final low = center - halfRange;
    final high = center + halfRange;
    final priceRange = high - low;
    double priceY(double value) => plot.bottom - (value - low) / priceRange * plot.height;

    final axisColor = isDark ? Colors.white60 : Colors.black54;
    final axisBackground = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.025);
    canvas.drawRect(
      Rect.fromLTRB(plot.right, plot.top, size.width, plotBottomBase),
      axisBackground,
    );
    canvas.drawLine(
      Offset(plot.right, plot.top),
      Offset(plot.right, plotBottomBase),
      Paint()
        ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.12)
        ..strokeWidth = 0.8,
    );
    final axisStyle = TextStyle(color: axisColor, fontSize: 9);
    // Match dense trading-terminal price scales: keep labels roughly
    // 32–36 px apart and adapt the number of price levels to chart height.
    final priceDivisions = (plot.height / 34).round().clamp(8, 40).toInt();
    for (var i = 0; i <= priceDivisions; i++) {
      final fraction = i / priceDivisions;
      final y = plot.top + plot.height * fraction;
      final value = high - priceRange * fraction;
      final label = TextPainter(
        text: TextSpan(text: value.toStringAsFixed(priceDigits), style: axisStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: right - 5);
      final labelY = (y - label.height / 2)
          .clamp(plot.top, plot.bottom - label.height)
          .toDouble();
      label.paint(canvas, Offset(plot.right + 5, labelY));
    }

    // Distribute visible candles + any MT5-style right-side future slots across the plot width.
    final totalSlots = math.max(1, candles.length + (rightPaddingSlots ?? 0));
    final step = plot.width / totalSlots;
    // Leave a subtle, consistent gutter between adjacent candle bodies.
    // 92% width gives each candle a visible 8% slot gap while keeping the
    // chart dense and avoiding the disconnected look of wider spacing.
    final bodyWidth = math.max(1.0, step * 0.92).toDouble();
    const up = Color(0xFF16A36A);
    const down = Color(0xFFE34D59);

    // Price candles and overlays are clipped to the price pane only.
    canvas.save();
    canvas.clipRect(plot);

    int? visibleHighIdx;
    int? visibleLowIdx;
    var visibleHighPrice = double.negativeInfinity;
    var visibleLowPrice = double.infinity;
    for (var i = 0; i < candles.length; i++) {
      final candle = candles[i];
      final x = plot.left + step * (i + 0.5) + panOffsetPx;
      if (x >= plot.left && x <= plot.right) {
        if (candle.high > visibleHighPrice) {
          visibleHighPrice = candle.high;
          visibleHighIdx = i;
        }
        if (candle.low < visibleLowPrice) {
          visibleLowPrice = candle.low;
          visibleLowIdx = i;
        }
      }
      final color = candle.close >= candle.open ? up : down;
      canvas.drawLine(
        Offset(x, priceY(candle.high)),
        Offset(x, priceY(candle.low)),
        Paint()..color = color..strokeWidth = 1.15,
      );
      final bodyTop = math.min(priceY(candle.open), priceY(candle.close)).toDouble();
      final bodyHeight = math.max(1.3, (priceY(candle.open) - priceY(candle.close)).abs()).toDouble();
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x - bodyWidth / 2, bodyTop, bodyWidth, bodyHeight),
          const Radius.circular(0.7),
        ),
        Paint()..color = color,
      );
    }

    void drawScreenExtremum(int idx, double price, bool isHigh) {
      final x = plot.left + step * (idx + 0.5) + panOffsetPx;
      final tipY = priceY(price).clamp(plot.top + 10.0, plot.bottom - 10.0).toDouble();
      final labelColor = isDark ? Colors.white70 : const Color(0xFF475569);
      final tp = TextPainter(
        text: TextSpan(
          text: price.toStringAsFixed(priceDigits),
          style: TextStyle(color: labelColor, fontSize: 10, fontWeight: FontWeight.w500),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final linePaint = Paint()
        ..color = labelColor.withValues(alpha: 0.85)
        ..strokeWidth = 1.0
        ..strokeCap = StrokeCap.round;

      final dirY = isHigh ? -1.0 : 1.0;
      final arrowTipY = tipY + dirY * 2.0;
      final elbowY = (tipY + dirY * 8.0).clamp(plot.top + 6.0, plot.bottom - 6.0).toDouble();
      final placeRight = x + 14 + tp.width <= plot.right - 4;
      final endX = placeRight ? x + 8.0 : x - 8.0;

      // Vertical stem + elbow
      canvas.drawLine(Offset(x, arrowTipY), Offset(x, elbowY), linePaint);
      canvas.drawLine(Offset(x, elbowY), Offset(endX, elbowY), linePaint);
      // Small arrowhead pointing to the candle wick
      canvas.drawLine(Offset(x, arrowTipY), Offset(x - 2.2, arrowTipY + dirY * 2.5), linePaint);
      canvas.drawLine(Offset(x, arrowTipY), Offset(x + 2.2, arrowTipY + dirY * 2.5), linePaint);

      final textX = placeRight ? endX + 4.0 : endX - 4.0 - tp.width;
      final textY = (elbowY - tp.height / 2).clamp(plot.top + 1.0, plot.bottom - tp.height - 1.0).toDouble();
      tp.paint(canvas, Offset(textX, textY));
    }

    if (visibleHighIdx != null) {
      drawScreenExtremum(visibleHighIdx, visibleHighPrice, true);
    }
    if (visibleLowIdx != null && (visibleLowIdx != visibleHighIdx || visibleLowPrice != visibleHighPrice)) {
      drawScreenExtremum(visibleLowIdx, visibleLowPrice, false);
    }

    void drawLineSeries(
      List<double?> values,
      Rect pane,
      double Function(double) toY,
      Color color, {
      double strokeWidth = 1.2,
    }) {
      final path = Path();
      var started = false;
      for (var i = 0; i < candles.length; i++) {
        final srcIdx = indicatorStartIndex + i;
        if (srcIdx < 0 || srcIdx >= values.length) continue;
        final val = values[srcIdx];
        if (val == null) continue;
        final x = pane.left + step * (i + 0.5) + panOffsetPx;
        final y = toY(val);
        if (!started) {
          path.moveTo(x, y);
          started = true;
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );
    }

    for (final series in overlaySeries) {
      final color = series.config.color;
      switch (series.config.type) {
        case Mt5IndicatorType.ma:
          drawLineSeries(series.primary, plot, priceY, color, strokeWidth: 1.5);
        case Mt5IndicatorType.bollinger:
          drawLineSeries(series.primary, plot, priceY, color.withValues(alpha: 0.8), strokeWidth: 1.1);
          drawLineSeries(series.secondary, plot, priceY, color.withValues(alpha: 0.45), strokeWidth: 0.9);
          drawLineSeries(series.tertiary, plot, priceY, color.withValues(alpha: 0.8), strokeWidth: 1.1);
        case Mt5IndicatorType.envelopes:
          drawLineSeries(series.primary, plot, priceY, color.withValues(alpha: 0.85), strokeWidth: 1.1);
          drawLineSeries(series.secondary, plot, priceY, const Color(0xFFEF4444).withValues(alpha: 0.85), strokeWidth: 1.1);
        case Mt5IndicatorType.ichimoku:
          // Senkou Span A & B cloud fill + lines
          final spanA = series.tertiary;
          final spanB = series.quaternary;
          for (var i = 1; i < candles.length; i++) {
            final idx0 = indicatorStartIndex + i - 1;
            final idx1 = indicatorStartIndex + i;
            if (idx0 < 0 || idx1 >= spanA.length || idx1 >= spanB.length) continue;
            final a0 = spanA[idx0];
            final b0 = spanB[idx0];
            final a1 = spanA[idx1];
            final b1 = spanB[idx1];
            if (a0 == null || b0 == null || a1 == null || b1 == null) continue;
            final x0 = plot.left + step * (i - 0.5);
            final x1 = plot.left + step * (i + 0.5);
            final cloud = Path()
              ..moveTo(x0, priceY(a0))
              ..lineTo(x1, priceY(a1))
              ..lineTo(x1, priceY(b1))
              ..lineTo(x0, priceY(b0))
              ..close();
            final bullish = (a0 + a1) >= (b0 + b1);
            canvas.drawPath(
              cloud,
              Paint()..color = (bullish ? up : down).withValues(alpha: 0.14),
            );
          }
          drawLineSeries(series.primary, plot, priceY, const Color(0xFFEF4444), strokeWidth: 1.15);
          drawLineSeries(series.secondary, plot, priceY, color, strokeWidth: 1.15);
          drawLineSeries(series.tertiary, plot, priceY, up.withValues(alpha: 0.75), strokeWidth: 0.9);
          drawLineSeries(series.quaternary, plot, priceY, down.withValues(alpha: 0.75), strokeWidth: 0.9);
          drawLineSeries(series.quinary, plot, priceY, const Color(0xFF10B981).withValues(alpha: 0.7), strokeWidth: 1.0);
        case Mt5IndicatorType.sar:
          final dotPaint = Paint()..color = color;
          final radius = math.max(1.6, math.min(3.0, step * 0.22)).toDouble();
          for (var i = 0; i < candles.length; i++) {
            final srcIdx = indicatorStartIndex + i;
            if (srcIdx < 0 || srcIdx >= series.primary.length) continue;
            final val = series.primary[srcIdx];
            if (val == null) continue;
            canvas.drawCircle(Offset(plot.left + step * (i + 0.5), priceY(val)), radius, dotPaint);
          }
        case Mt5IndicatorType.alligator:
          drawLineSeries(series.primary, plot, priceY, const Color(0xFF2563EB), strokeWidth: 1.2);
          drawLineSeries(series.secondary, plot, priceY, const Color(0xFFEF4444), strokeWidth: 1.2);
          drawLineSeries(series.tertiary, plot, priceY, const Color(0xFF10B981), strokeWidth: 1.2);
        case Mt5IndicatorType.fractals:
          final upPaint = Paint()..color = up;
          final downPaint = Paint()..color = down;
          final triSize = math.max(3.0, math.min(5.0, step * 0.35)).toDouble();
          for (var i = 0; i < candles.length; i++) {
            final srcIdx = indicatorStartIndex + i;
            if (srcIdx < 0 || srcIdx >= series.primary.length) continue;
            final x = plot.left + step * (i + 0.5);
            final highFrac = series.primary[srcIdx];
            if (highFrac != null) {
              final y = priceY(highFrac) - 4;
              final tri = Path()
                ..moveTo(x, y - triSize)
                ..lineTo(x - triSize * 0.8, y)
                ..lineTo(x + triSize * 0.8, y)
                ..close();
              canvas.drawPath(tri, upPaint);
            }
            final lowFrac = series.secondary[srcIdx];
            if (lowFrac != null) {
              final y = priceY(lowFrac) + 4;
              final tri = Path()
                ..moveTo(x, y + triSize)
                ..lineTo(x - triSize * 0.8, y)
                ..lineTo(x + triSize * 0.8, y)
                ..close();
              canvas.drawPath(tri, downPaint);
            }
          }
        default:
          break;
      }
    }

    canvas.restore();

    void drawOscAxisLevels(Rect pane, List<(double y, String label)> levels) {
      final levelGrid = Paint()
        ..color = axisColor.withValues(alpha: 0.24)
        ..strokeWidth = 0.7;
      for (final (y, text) in levels) {
        canvas.drawLine(Offset(pane.left, y), Offset(pane.right, y), levelGrid);
        final tp = TextPainter(
          text: TextSpan(text: text, style: axisStyle.copyWith(fontSize: 8)),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: right - 5);
        tp.paint(canvas, Offset(pane.right + 5, (y - tp.height / 2).clamp(pane.top - 2, pane.bottom - tp.height).toDouble()));
      }
    }

    (double minV, double maxV) visibleMinMax(List<List<double?>> lists) {
      var minV = double.infinity;
      var maxV = double.negativeInfinity;
      for (final list in lists) {
        for (var i = 0; i < candles.length; i++) {
          final srcIdx = indicatorStartIndex + i;
          if (srcIdx < 0 || srcIdx >= list.length) continue;
          final v = list[srcIdx];
          if (v == null) continue;
          minV = math.min(minV, v);
          maxV = math.max(maxV, v);
        }
      }
      return (minV, maxV);
    }

    double visibleAbsExtent(List<List<double?>> lists, {double floor = 0.0}) {
      var extent = floor;
      for (final list in lists) {
        for (var i = 0; i < candles.length; i++) {
          final srcIdx = indicatorStartIndex + i;
          if (srcIdx < 0 || srcIdx >= list.length) continue;
          final v = list[srcIdx];
          if (v != null) extent = math.max(extent, v.abs()).toDouble();
        }
      }
      return extent == 0 ? 1e-8 : extent * 1.15;
    }

    void drawZeroHistogram(
      List<double?> values,
      Rect pane,
      double Function(double) toY, {
      Color? fixedColor,
      bool directionalColors = false,
    }) {
      final zero = toY(0);
      for (var i = 0; i < candles.length; i++) {
        final srcIdx = indicatorStartIndex + i;
        if (srcIdx < 0 || srcIdx >= values.length) continue;
        final v = values[srcIdx];
        if (v == null) continue;
        final prev = srcIdx > 0 ? values[srcIdx - 1] : null;
        final barColor = directionalColors
            ? ((prev == null || v >= prev) ? up.withValues(alpha: 0.72) : down.withValues(alpha: 0.72))
            : (fixedColor ?? const Color(0xFF2563EB)).withValues(alpha: 0.62);
        final x = pane.left + step * (i + 0.5) + panOffsetPx;
        final barY = toY(v);
        canvas.drawRect(
          Rect.fromLTRB(x - bodyWidth / 2, math.min(zero, barY), x + bodyWidth / 2, math.max(zero, barY)),
          Paint()..color = barColor,
        );
      }
    }

    for (var paneIdx = 0; paneIdx < oscillatorSeries.length; paneIdx++) {
      final series = oscillatorSeries[paneIdx];
      final paneTop = pricePaneBottom + 10.0 + paneIdx * (paneHeight + 14.0);
      final panePlot = Rect.fromLTRB(left, paneTop + 12.0, size.width - right, paneTop + paneHeight + 10.0);
      if (panePlot.height <= 4) continue;

      canvas.drawLine(
        Offset(panePlot.left, paneTop + 2),
        Offset(panePlot.right, paneTop + 2),
        Paint()
          ..color = axisColor.withValues(alpha: 0.22)
          ..strokeWidth = 0.7,
      );

      final titlePainter = TextPainter(
        text: TextSpan(
          text: series.config.shortLabel,
          style: axisStyle.copyWith(fontSize: 8.5, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      titlePainter.paint(canvas, Offset(panePlot.left, paneTop + 3));

      canvas.save();
      canvas.clipRect(panePlot);

      switch (series.config.type) {
        case Mt5IndicatorType.rsi:
        case Mt5IndicatorType.mfi:
          double toY(double v) => panePlot.bottom - v.clamp(0.0, 100.0) / 100.0 * panePlot.height;
          drawLineSeries(series.primary, panePlot, toY, series.config.color, strokeWidth: 1.25);
        case Mt5IndicatorType.stochastic:
          double stochY(double v) => panePlot.bottom - v.clamp(0.0, 100.0) / 100.0 * panePlot.height;
          drawLineSeries(series.primary, panePlot, stochY, series.config.color, strokeWidth: 1.25);
          drawLineSeries(series.secondary, panePlot, stochY, const Color(0xFFEF4444), strokeWidth: 1.0);
        case Mt5IndicatorType.wpr:
          double wprY(double v) => panePlot.bottom - (v.clamp(-100.0, 0.0) + 100.0) / 100.0 * panePlot.height;
          drawLineSeries(series.primary, panePlot, wprY, series.config.color, strokeWidth: 1.25);
        case Mt5IndicatorType.demarker:
          double demY(double v) => panePlot.bottom - v.clamp(0.0, 1.0) * panePlot.height;
          drawLineSeries(series.primary, panePlot, demY, series.config.color, strokeWidth: 1.25);
        case Mt5IndicatorType.macd:
          final extent = visibleAbsExtent([series.primary, series.secondary]);
          double macdY(double v) => panePlot.center.dy - v / extent * panePlot.height / 2;
          drawZeroHistogram(series.primary, panePlot, macdY, fixedColor: series.config.color);
          drawLineSeries(series.secondary, panePlot, macdY, const Color(0xFFEF4444), strokeWidth: 1.2);
        case Mt5IndicatorType.osma:
        case Mt5IndicatorType.bulls:
        case Mt5IndicatorType.bears:
          final extent = visibleAbsExtent([series.primary]);
          double barY(double v) => panePlot.center.dy - v / extent * panePlot.height / 2;
          drawZeroHistogram(series.primary, panePlot, barY, fixedColor: series.config.color);
        case Mt5IndicatorType.ao:
        case Mt5IndicatorType.ac:
          final extent = visibleAbsExtent([series.primary]);
          double aoY(double v) => panePlot.center.dy - v / extent * panePlot.height / 2;
          drawZeroHistogram(series.primary, panePlot, aoY, directionalColors: true);
        case Mt5IndicatorType.gator:
          final extent = visibleAbsExtent([series.primary, series.secondary]);
          double gatorY(double v) => panePlot.center.dy - v / extent * panePlot.height / 2;
          drawZeroHistogram(series.primary, panePlot, gatorY, directionalColors: true);
          drawZeroHistogram(series.secondary, panePlot, gatorY, directionalColors: true);
        case Mt5IndicatorType.rvi:
          final extent = visibleAbsExtent([series.primary, series.secondary]);
          double rviY(double v) => panePlot.center.dy - v / extent * panePlot.height / 2;
          drawLineSeries(series.primary, panePlot, rviY, series.config.color, strokeWidth: 1.2);
          drawLineSeries(series.secondary, panePlot, rviY, const Color(0xFFEF4444), strokeWidth: 1.0);
        case Mt5IndicatorType.force:
        case Mt5IndicatorType.trix:
          final extent = visibleAbsExtent([series.primary]);
          double zeroY(double v) => panePlot.center.dy - v / extent * panePlot.height / 2;
          drawLineSeries(series.primary, panePlot, zeroY, series.config.color, strokeWidth: 1.25);
        case Mt5IndicatorType.cci:
          final extent = visibleAbsExtent([series.primary], floor: 110.0);
          double cciY(double v) => panePlot.center.dy - v / extent * panePlot.height / 2;
          drawLineSeries(series.primary, panePlot, cciY, series.config.color, strokeWidth: 1.25);
        case Mt5IndicatorType.atr:
        case Mt5IndicatorType.stddev:
        case Mt5IndicatorType.momentum:
        case Mt5IndicatorType.obv:
        case Mt5IndicatorType.ad:
          final (minV, maxV) = visibleMinMax([series.primary]);
          if (minV.isFinite && maxV.isFinite) {
            final span = (maxV - minV).abs();
            final lo = minV - (span == 0 ? 1e-6 : span * 0.1);
            final hi = maxV + (span == 0 ? 1e-6 : span * 0.1);
            double lineY(double v) => panePlot.bottom - (v - lo) / (hi - lo) * panePlot.height;
            drawLineSeries(series.primary, panePlot, lineY, series.config.color, strokeWidth: 1.25);
          }
        case Mt5IndicatorType.volumes:
          final (_, maxV) = visibleMinMax([series.primary]);
          if (maxV.isFinite && maxV > 0) {
            for (var i = 0; i < candles.length; i++) {
              final srcIdx = indicatorStartIndex + i;
              if (srcIdx < 0 || srcIdx >= series.primary.length) continue;
              final v = series.primary[srcIdx];
              if (v == null) continue;
              final prev = srcIdx > 0 ? series.primary[srcIdx - 1] : null;
              final isUpBar = prev == null || v >= prev;
              final x = panePlot.left + step * (i + 0.5);
              final barTop = panePlot.bottom - (v / (maxV * 1.08)) * panePlot.height;
              canvas.drawRect(
                Rect.fromLTRB(x - bodyWidth / 2, barTop, x + bodyWidth / 2, panePlot.bottom),
                Paint()..color = (isUpBar ? up : down).withValues(alpha: 0.7),
              );
            }
          }
        case Mt5IndicatorType.adx:
          final (_, rawMax) = visibleMinMax([series.primary, series.secondary, series.tertiary]);
          final maxV = rawMax.isFinite ? math.max(40.0, rawMax * 1.08) : 40.0;
          double adxY(double v) => panePlot.bottom - v.clamp(0.0, maxV) / maxV * panePlot.height;
          drawLineSeries(series.secondary, panePlot, adxY, const Color(0xFF10B981), strokeWidth: 1.0);
          drawLineSeries(series.tertiary, panePlot, adxY, const Color(0xFFEF4444), strokeWidth: 1.0);
          drawLineSeries(series.primary, panePlot, adxY, series.config.color, strokeWidth: 1.35);
        default:
          break;
      }
      canvas.restore();

      switch (series.config.type) {
        case Mt5IndicatorType.rsi:
          drawOscAxisLevels(panePlot, [
            (panePlot.bottom - 0.70 * panePlot.height, '70'),
            (panePlot.bottom - 0.30 * panePlot.height, '30'),
          ]);
        case Mt5IndicatorType.stochastic:
        case Mt5IndicatorType.mfi:
          drawOscAxisLevels(panePlot, [
            (panePlot.bottom - 0.80 * panePlot.height, '80'),
            (panePlot.bottom - 0.20 * panePlot.height, '20'),
          ]);
        case Mt5IndicatorType.wpr:
          drawOscAxisLevels(panePlot, [
            (panePlot.bottom - 0.80 * panePlot.height, '-20'),
            (panePlot.bottom - 0.20 * panePlot.height, '-80'),
          ]);
        case Mt5IndicatorType.demarker:
          drawOscAxisLevels(panePlot, [
            (panePlot.bottom - 0.70 * panePlot.height, '0.7'),
            (panePlot.bottom - 0.30 * panePlot.height, '0.3'),
          ]);
        case Mt5IndicatorType.macd:
        case Mt5IndicatorType.osma:
        case Mt5IndicatorType.rvi:
        case Mt5IndicatorType.force:
        case Mt5IndicatorType.bulls:
        case Mt5IndicatorType.bears:
        case Mt5IndicatorType.trix:
        case Mt5IndicatorType.ao:
        case Mt5IndicatorType.ac:
        case Mt5IndicatorType.gator:
          drawOscAxisLevels(panePlot, [(panePlot.center.dy, '0')]);
        case Mt5IndicatorType.cci:
          final extent = visibleAbsExtent([series.primary], floor: 110.0);
          drawOscAxisLevels(panePlot, [
            (panePlot.center.dy - 100.0 / extent * panePlot.height / 2, '100'),
            (panePlot.center.dy + 100.0 / extent * panePlot.height / 2, '-100'),
          ]);
        case Mt5IndicatorType.adx:
          final (_, rawMax) = visibleMinMax([series.primary, series.secondary, series.tertiary]);
          final maxV = rawMax.isFinite ? math.max(40.0, rawMax * 1.08) : 40.0;
          drawOscAxisLevels(panePlot, [
            (panePlot.bottom - 25.0 / maxV * panePlot.height, '25'),
          ]);
        default:
          break;
      }
    }

    // Crosshair follows the selected candle and aligns with its closing price.
    final hasMeasureBox = measureAnchorGlobalIndex != null &&
        measureAnchorPrice != null &&
        measureTargetGlobalIndex != null &&
        measureTargetPrice != null &&
        allCandles.isNotEmpty;
    if (hasMeasureBox) {
      final localAnchorIdx = measureAnchorGlobalIndex! - indicatorStartIndex;
      final localTargetIdx = measureTargetGlobalIndex! - indicatorStartIndex;
      final x1 = plot.left + step * (localAnchorIdx + 0.5) + panOffsetPx;
      final y1 = priceY(measureAnchorPrice!);
      final x2 = plot.left + step * (localTargetIdx + 0.5) + panOffsetPx;
      final y2 = priceY(measureTargetPrice!);

      final boxRect = Rect.fromPoints(Offset(x1, y1), Offset(x2, y2));
      canvas.drawRect(
        boxRect,
        Paint()..color = const Color(0xFF3B82F6).withValues(alpha: isDark ? 0.20 : 0.14),
      );

      final crossPaint = Paint()
        ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.65)
        ..strokeWidth = 0.85;
      const dash = 4.0;
      const gap = 3.0;
      for (final cx in [x1, x2]) {
        if (cx < plot.left || cx > plot.right) continue;
        for (var y = plot.top; y < plot.bottom; y += dash + gap) {
          canvas.drawLine(Offset(cx, y), Offset(cx, math.min(y + dash, plot.bottom)), crossPaint);
        }
      }
      for (final cy in [y1, y2]) {
        if (cy < plot.top || cy > plot.bottom) continue;
        for (var x = plot.left; x < plot.right; x += dash + gap) {
          canvas.drawLine(Offset(x, cy), Offset(math.min(x + dash, plot.right), cy), crossPaint);
        }
      }

      // Anchor circle marker (Point 1) and blue crosshair marker (Point 2).
      canvas.drawCircle(Offset(x1, y1), 3.6, Paint()..color = isDark ? const Color(0xFF0F172A) : Colors.white);
      canvas.drawCircle(
        Offset(x1, y1),
        3.6,
        Paint()
          ..color = isDark ? Colors.white : Colors.black87
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      final targetMarkerPaint = Paint()
        ..color = const Color(0xFF3B82F6)
        ..strokeWidth = 1.8;
      canvas.drawLine(Offset(x2 - 5, y2), Offset(x2 + 5, y2), targetMarkerPaint);
      canvas.drawLine(Offset(x2, y2 - 5), Offset(x2, y2 + 5), targetMarkerPaint);

      // Compute points, %, price diff, bars, and duration.
      final aIdx = measureAnchorGlobalIndex!.clamp(0, allCandles.length - 1).toInt();
      final tIdx = measureTargetGlobalIndex!.clamp(0, allCandles.length - 1).toInt();
      final bars = (tIdx - aIdx).abs();
      final priceDiff = measureTargetPrice! - measureAnchorPrice!;
      final inc = pointSize > 0 ? pointSize : math.pow(10, -priceDigits).toDouble();
      final points = (priceDiff.abs() / inc).round();
      final pct = measureAnchorPrice! > 0 ? (priceDiff / measureAnchorPrice!) * 100.0 : 0.0;
      final durationSec = (allCandles[tIdx].time - allCandles[aIdx].time).abs();
      final totalMins = (durationSec / 60).round();
      final days = totalMins ~/ (24 * 60);
      final hours = (totalMins % (24 * 60)) ~/ 60;
      final mins = totalMins % 60;
      final durationLabel = days > 0
          ? '${days}d ${hours}h'
          : (hours > 0 ? '${hours}h ${mins}m' : '${mins}m');
      final signPct = pct >= 0 ? '+' : '';
      final signDiff = priceDiff >= 0 ? '+' : '';
      final line1 = '$points points ($signPct${pct.toStringAsFixed(2)}%, $signDiff${priceDiff.toStringAsFixed(priceDigits)})';
      final line2 = '$bars bars, $durationLabel';

      final tp1 = TextPainter(
        text: TextSpan(
          text: line1,
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF0F172A),
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final tp2 = TextPainter(
        text: TextSpan(
          text: line2,
          style: TextStyle(
            color: isDark ? Colors.white.withValues(alpha: 0.85) : const Color(0xFF334155),
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final boxW = math.max(tp1.width, tp2.width) + 16;
      final boxH = tp1.height + tp2.height + 14;
      final tipX = (x2 - boxW - 8) >= plot.left
          ? (x2 - boxW - 8)
          : (x2 + 8).clamp(plot.left + 4, plot.right - boxW - 4).toDouble();
      final tipY = (y2 - boxH - 8) >= plot.top
          ? (y2 - boxH - 8)
          : (y2 + 8).clamp(plot.top + 4, plot.bottom - boxH - 4).toDouble();
      final tipRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(tipX, tipY, boxW, boxH),
        const Radius.circular(6),
      );
      canvas.drawRRect(
        tipRect,
        Paint()..color = isDark ? const Color(0xFF1E293B).withValues(alpha: 0.94) : Colors.white.withValues(alpha: 0.95),
      );
      canvas.drawRRect(
        tipRect,
        Paint()
          ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.16)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      tp1.paint(canvas, Offset(tipRect.left + 8, tipRect.top + 6));
      tp2.paint(canvas, Offset(tipRect.left + 8, tipRect.top + 8 + tp1.height));
    } else if (selectedIndex != null && selectedIndex! >= 0 && selectedIndex! < candles.length) {
      final index = selectedIndex!;
      final candle = candles[index];
      final crossX = plot.left + step * (index + 0.5) + panOffsetPx;
      final crossY = priceY(crosshairPrice ?? candle.close);
      final crossPaint = Paint()
        ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.58)
        ..strokeWidth = 0.8;
      const dash = 4.0;
      const gap = 3.0;
      for (var y = plot.top; y < plot.bottom; y += dash + gap) {
        canvas.drawLine(Offset(crossX, y), Offset(crossX, math.min(y + dash, plot.bottom)), crossPaint);
      }
      for (var x = plot.left; x < plot.right; x += dash + gap) {
        canvas.drawLine(Offset(x, crossY), Offset(math.min(x + dash, plot.right), crossY), crossPaint);
      }
      canvas.drawCircle(Offset(crossX, crossY), 3.2, Paint()..color = candle.close >= candle.open ? up : down);
      canvas.drawCircle(Offset(crossX, crossY), 1.4, Paint()..color = Colors.white);
    }

    // Axis labels remain outside the plot clip so the selected value and time
    // are readable without covering candles or indicator panes.
    if (hasMeasureBox) {
      const labelColor = Color(0xFF263238);
      final aIdx = measureAnchorGlobalIndex!.clamp(0, allCandles.length - 1).toInt();
      final tIdx = measureTargetGlobalIndex!.clamp(0, allCandles.length - 1).toInt();
      final points = [
        (idx: aIdx, localIdx: measureAnchorGlobalIndex! - indicatorStartIndex, price: measureAnchorPrice!),
        (idx: tIdx, localIdx: measureTargetGlobalIndex! - indicatorStartIndex, price: measureTargetPrice!),
      ];
      for (final pt in points) {
        final cy = priceY(pt.price);
        final vp = TextPainter(
          text: TextSpan(
            text: pt.price.toStringAsFixed(priceDigits),
            style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: right - 6);
        final vr = Rect.fromLTWH(
          plot.right + 3,
          (cy - 9).clamp(plot.top, plot.bottom - 18).toDouble(),
          right - 6,
          18,
        );
        canvas.drawRRect(RRect.fromRectAndRadius(vr, const Radius.circular(3)), Paint()..color = labelColor);
        vp.paint(canvas, Offset(vr.left + 3, vr.top + 4));

        final cx = plot.left + step * (pt.localIdx + 0.5) + panOffsetPx;
        final dt = DateTime.fromMillisecondsSinceEpoch(allCandles[pt.idx].time * 1000, isUtc: true);
        const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
        final timeStr = '${dt.day.toString().padLeft(2, '0')} ${months[dt.month - 1]} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
        final tp = TextPainter(
          text: TextSpan(
            text: timeStr,
            style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final tw = tp.width + 10;
        final tl = (cx - tw / 2).clamp(plot.left, plot.right - tw).toDouble();
        final tr = Rect.fromLTWH(tl, plot.bottom + 2, tw, 17);
        canvas.drawRRect(RRect.fromRectAndRadius(tr, const Radius.circular(3)), Paint()..color = labelColor);
        tp.paint(canvas, Offset(tr.left + 5, tr.top + 3));
      }
    } else if (selectedIndex != null && selectedIndex! >= 0 && selectedIndex! < candles.length) {
      final index = selectedIndex!;
      final candle = candles[index];
      final crossX = plot.left + step * (index + 0.5) + panOffsetPx;
      final selectedValue = crosshairPrice ?? candle.close;
      final crossY = priceY(selectedValue);
      final labelColor = isDark ? const Color(0xFF263238) : const Color(0xFF263238);
      final valuePainter = TextPainter(
        text: TextSpan(
          text: selectedValue.toStringAsFixed(priceDigits),
          style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: right - 6);
      final valueRect = Rect.fromLTWH(
        plot.right + 3,
        (crossY - 9).clamp(plot.top, plot.bottom - 18).toDouble(),
        right - 6,
        18,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(valueRect, const Radius.circular(3)), Paint()..color = labelColor);
      valuePainter.paint(canvas, Offset(valueRect.left + 3, valueRect.top + 4));

      final timeText = DateTime.fromMillisecondsSinceEpoch(candle.time * 1000, isUtc: true)
          .toString().substring(11, 16);
      final timePainter = TextPainter(
        text: TextSpan(
          text: timeText,
          style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final timeWidth = timePainter.width + 10;
      final timeLeft = (crossX - timeWidth / 2)
          .clamp(plot.left, plot.right - timeWidth).toDouble();
      final timeRect = Rect.fromLTWH(timeLeft, plot.bottom + 2, timeWidth, 17);
      canvas.drawRRect(RRect.fromRectAndRadius(timeRect, const Radius.circular(3)), Paint()..color = labelColor);
      timePainter.paint(canvas, Offset(timeRect.left + 5, timeRect.top + 3));
    }

    // Open position overlays are drawn with the same price transform as candles.
    for (final position in positions) {
      final entry = positionValue(position, ['price_open', 'open_price', 'openPrice', 'entry_price', 'price']);
      if (entry == null || entry <= 0) continue;
      final sideText = (position['type'] ?? position['Type'] ?? position['side'] ?? position['trade_type'] ?? '').toString().toLowerCase();
      final isBuy = sideText.contains('buy') || sideText == '0' || sideText == 'long';
      final color = isBuy ? const Color(0xFF2196F3) : const Color(0xFFE34D59);
      final volume = positionValue(position, ['volume', 'Volume', 'lots', 'size']);
      final ticket = (position['ticket'] ?? position['Ticket'] ?? position['position_id'] ?? position['id'] ?? '').toString();
      String money(double value) {
        final currency = profitCurrency.isEmpty ? '' : ' $profitCurrency';
        return '${value >= 0 ? '+' : '-'}${value.abs().toStringAsFixed(2)}$currency';
      }
      // SL/TP P/L is a fixed scenario measured from the original entry
      // price, not a live floating-P/L projection. It must not move when the
      // bid/ask quote changes.
      double? estimatedProfit(double target) {
        if (volume == null || volume <= 0) return null;
        final signedMove = (target - entry) * (isBuy ? 1 : -1);
        // Primary: MT5 tick economics are account-currency aware.
        if (tickSize > 0 && tickValue > 0) {
          final estimate = signedMove / tickSize * tickValue * volume;
          if (estimate.isFinite) return estimate;
        }
        // Fallback for symbols such as XAUUSD when the broker omits
        // trade_tick_value: contract size converts price movement to the
        // symbol's profit/quote currency. This remains anchored to entry.
        final contractSize = positionValue(
          symbolMarketDetails,
          ['contract_size', 'contractSize', 'trade_contract_size'],
        ) ?? positionValue(
          symbolMarketDetails['specification'] is Map
              ? (symbolMarketDetails['specification'] as Map)
                    .cast<String, dynamic>()
              : const <String, dynamic>{},
          ['contract_size', 'contractSize', 'trade_contract_size'],
        );
        if (contractSize != null && contractSize > 0) {
          final estimate = signedMove * contractSize * volume;
          if (estimate.isFinite) return estimate;
        }
        return null;
      }
      final livePrice = isBuy ? liveBid : liveAsk;
      final actualProfit = positionValue(position, ['profit', 'Profit', 'floating_profit', 'pnl']);
      int pointsFromEntry(double target) {
        final point = pointSize > 0 ? pointSize : math.pow(10, -priceDigits).toDouble();
        return ((target - entry).abs() / point).round();
      }
      void drawLevel(double price, String label, Color levelColor, {bool strong = false, String? detail}) {
        if (price < low || price > high) return;
        final y = priceY(price);
        final linePaint = Paint()..color = levelColor.withValues(alpha: strong ? 0.95 : 0.78)..strokeWidth = strong ? 1.7 : 1.35;
        for (var x = plot.left; x < plot.right; x += 11) {
          canvas.drawLine(Offset(x, y), Offset(math.min(x + 7, plot.right), y), linePaint);
        }
        canvas.drawCircle(Offset(plot.left + 5, y), strong ? 3.2 : 2.8, Paint()..color = levelColor);
        final rightTag = TextPainter(text: TextSpan(text: price.toStringAsFixed(priceDigits), style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800)), textDirection: TextDirection.ltr)..layout(maxWidth: right - 7);
        const tagHeight = 17.0;
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(plot.right + 2, y - tagHeight / 2, right - 4, tagHeight), const Radius.circular(3)), Paint()..color = levelColor);
        rightTag.paint(canvas, Offset(plot.right + 4, y - rightTag.height / 2));
        final lineLabel = detail == null || detail.isEmpty ? label : '$label  $detail';
        final labelPainter = TextPainter(
          text: TextSpan(text: lineLabel, style: TextStyle(color: levelColor, fontSize: strong ? 10 : 9, fontWeight: FontWeight.w800)),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: math.max(40, plot.width - 18));
        final labelY = (y - labelPainter.height - 3).clamp(plot.top, plot.bottom - labelPainter.height).toDouble();
        labelPainter.paint(canvas, Offset(plot.left + 3, labelY));
      }
      final sizeLabel = volume == null ? '' : ' ${volume.toStringAsFixed(2)}';
      final ticketLabel = ticket.isEmpty ? '' : ' #$ticket';
      final floatingProfit = livePrice == null ? actualProfit : (estimatedProfit(livePrice) ?? actualProfit);
      final floatingPoints = livePrice == null ? null : pointsFromEntry(livePrice);
      final entryDetail = floatingProfit == null ? '' : '${money(floatingProfit)}${floatingPoints == null ? '' : '  $floatingPoints points'}';
      drawLevel(entry, '${isBuy ? 'BUY' : 'SELL'}$sizeLabel$ticketLabel', color, strong: true, detail: entryDetail);
      final sl = positionValue(position, ['stop_loss', 'sl', 'StopLoss', 'stopLoss']);
      final tp = positionValue(position, ['take_profit', 'tp', 'TakeProfit', 'takeProfit']);
      if (sl != null && sl > 0) {
        final estimate = estimatedProfit(sl);
        drawLevel(sl, 'SL', const Color(0xFFE28A2B), detail: '${estimate == null ? '' : money(estimate) + '  '}${pointsFromEntry(sl)} points');
      }
      if (tp != null && tp > 0) {
        final estimate = estimatedProfit(tp);
        drawLevel(tp, 'TP', const Color(0xFF25A568), detail: '${estimate == null ? '' : money(estimate) + '  '}${pointsFromEntry(tp)} points');
      }
    }

    if (pendingPreview != null) {
      final preview = pendingPreview!;
      void drawPreviewLine(double price, String label, Color lineColor, {bool dashed = false}) {
        if (price < low || price > high) return;
        final y = priceY(price);
        final paint = Paint()
          ..color = lineColor
          ..strokeWidth = 1.4;
        if (dashed) {
          for (var x = plot.left; x < plot.right; x += 10) {
            canvas.drawLine(Offset(x, y), Offset(math.min(x + 6, plot.right), y), paint);
          }
        } else {
          canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), paint);
        }
        final handleX = plot.left + plot.width * 0.45;
        canvas.drawCircle(
          Offset(handleX, y),
          3.4,
          Paint()..color = isDark ? const Color(0xFF0B1220) : Colors.white,
        );
        canvas.drawCircle(
          Offset(handleX, y),
          3.4,
          Paint()
            ..color = lineColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
        final tagText = price.toStringAsFixed(priceDigits);
        final tagTp = TextPainter(
          text: TextSpan(
            text: tagText,
            style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w800),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: right - 7);
        const tagHeight = 17.0;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(plot.right + 2, y - tagHeight / 2, right - 4, tagHeight),
            const Radius.circular(3),
          ),
          Paint()..color = lineColor,
        );
        tagTp.paint(canvas, Offset(plot.right + 4, y - tagTp.height / 2));

        final labelTp = TextPainter(
          text: TextSpan(
            text: label,
            style: TextStyle(color: lineColor, fontSize: 9.5, fontWeight: FontWeight.w800),
          ),
          textDirection: TextDirection.ltr,
        )..layout(maxWidth: math.max(40, plot.width - 18));
        final labelY = (y - labelTp.height - 3).clamp(plot.top, plot.bottom - labelTp.height).toDouble();
        labelTp.paint(canvas, Offset(plot.left + 4, labelY));
      }

      final entryColor = preview.isBuy ? const Color(0xFF2563EB) : const Color(0xFFE34D59);
      if (preview.price > 0) {
        drawPreviewLine(
          preview.price,
          '${preview.label.toUpperCase()} ${preview.volume.toStringAsFixed(2)}',
          entryColor,
        );
      }
      if (preview.triggerPrice != null && preview.triggerPrice! > 0) {
        drawPreviewLine(
          preview.triggerPrice!,
          'STOP LIMIT PRICE',
          isDark ? Colors.white : const Color(0xFF334155),
        );
      }
      if (preview.sl != null && preview.sl! > 0) {
        drawPreviewLine(preview.sl!, 'SL', const Color(0xFFF59E0B), dashed: true);
      }
      if (preview.tp != null && preview.tp! > 0) {
        drawPreviewLine(preview.tp!, 'TP', const Color(0xFF16A36A), dashed: true);
      }
    }

    double drawingY(double value) => priceY(value).clamp(plot.top, plot.bottom).toDouble();
    void drawStyledLine(Canvas target, Offset a, Offset b, Paint paint, int style) {
      if (style == 0) {
        target.drawLine(a, b, paint);
        return;
      }
      final delta = b - a;
      final length = delta.distance;
      if (length <= 0) return;
      final direction = delta / length;
      final dashLength = style == 1 ? 8.0 : 2.0;
      final gapLength = style == 1 ? 5.0 : 4.0;
      for (var distance = 0.0; distance < length; distance += dashLength + gapLength) {
        final end = math.min(distance + dashLength, length);
        target.drawLine(a + direction * distance, a + direction * end, paint);
      }
    }

    double drawingX(int? t,double legacyX) {
      if(t==null||candles.isEmpty)return plot.left+plot.width*legacyX;
      if(candles.length==1)return plot.left+step*0.5;
      var i=0;while(i<candles.length-2&&candles[i+1].time<t){i++;}
      final j=math.min(i+1,candles.length-1).toInt(),a=candles[i].time,b=candles[j].time;
      final f=b==a?0.0:(t-a)/(b-a);
      return plot.left+step*(i+f+0.5);
    }
    for (final drawing in drawings) {
      if (!drawing.visible) continue;
      if (drawing.type == _DrawingTool.horizontal) {
        final y = drawingY(drawing.price1);
        drawStyledLine(canvas, Offset(plot.left, y), Offset(plot.right, y), Paint()..color = drawing.color..strokeWidth = drawing.lineWidth, drawing.lineStyle);
        final tag = TextPainter(text: TextSpan(text: drawing.price1.toStringAsFixed(priceDigits), style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.w700)), textDirection: TextDirection.ltr)..layout(maxWidth: right - 5);
        canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(plot.right + 2, y - 9, right - 3, 18), const Radius.circular(3)), Paint()..color = drawing.color);
        tag.paint(canvas, Offset(plot.right + 4, y - 5));
      } else if (drawing.type == _DrawingTool.trendline) {
        final x1 = drawingX(drawing.time1,drawing.x1);
        final x2 = drawingX(drawing.time2,drawing.x2);
        final selected = drawings.indexOf(drawing) == selectedDrawingIndex;
        final linePaint = Paint()
          ..color = drawing.color
          ..strokeWidth = drawing.lineWidth + (selected ? 0.7 : 0)
          ..style = PaintingStyle.stroke;
        drawStyledLine(canvas, Offset(x1, drawingY(drawing.price1)), Offset(x2, drawingY(drawing.price2)), linePaint, drawing.lineStyle);
        if (selected) {
          canvas.drawCircle(Offset(x1, drawingY(drawing.price1)), 5, Paint()..color = drawing.color);
          canvas.drawCircle(Offset(x2, drawingY(drawing.price2)), 5, Paint()..color = drawing.color);
        }
      } else {
        const levels = <double>[0, 0.236, 0.382, 0.5, 0.618, 0.786, 1];
        final selected = drawings.indexOf(drawing) == selectedDrawingIndex;
        for (final level in levels) {
          final value = drawing.price1 + (drawing.price2 - drawing.price1) * level;
          final y = drawingY(value);
          final levelPaint = Paint()
            ..color = drawing.color
            ..strokeWidth = drawing.lineWidth
            ..style = PaintingStyle.stroke;
          drawStyledLine(canvas, Offset(plot.left, y), Offset(plot.right, y), levelPaint, drawing.lineStyle);
          final label = TextPainter(
            text: TextSpan(
              text: '${(level * 100).toStringAsFixed(level == 0 || level == 1 ? 0 : 1)}%  ${value.toStringAsFixed(priceDigits)}',
              style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontSize: 8, fontWeight: FontWeight.w700),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: plot.width * 0.45);
          canvas.drawRect(
            Rect.fromLTWH(plot.left + 3, y - 9, label.width + 6, 16),
            Paint()..color = (isDark ? Colors.black : Colors.white).withValues(alpha: 0.72),
          );
          label.paint(canvas, Offset(plot.left + 6, y - 7));
        }
        final x1 = drawingX(drawing.time1,drawing.x1);
        final x2 = drawingX(drawing.time2,drawing.x2);
        drawStyledLine(canvas, Offset(x1, drawingY(drawing.price1)), Offset(x2, drawingY(drawing.price2)), Paint()..color = drawing.color..strokeWidth = drawing.lineWidth, drawing.lineStyle);
        if (selected) {
          canvas.drawCircle(Offset(x1, drawingY(drawing.price1)), 5, Paint()..color = drawing.color);
          canvas.drawCircle(Offset(x2, drawingY(drawing.price2)), 5, Paint()..color = drawing.color);
        }
      }
    }
    if (previewStart != null && previewEnd != null && (drawingTool == _DrawingTool.trendline || drawingTool == _DrawingTool.fibonacci)) {
      canvas.drawLine(previewStart!, previewEnd!, Paint()..color = const Color(0xFF3B82F6)..strokeWidth = 1.5..style = PaintingStyle.stroke);
    }


    // Do not label a historical candle close as the current market price.
    final current = liveBid;
    if (current != null && current > 0) {
      final currentY = priceY(current).clamp(plot.top, plot.bottom).toDouble();
      final currentLine = Paint()
        ..color = up.withValues(alpha: 0.85)
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;
      for (var x = plot.left; x < plot.right; x += 8) {
        canvas.drawLine(Offset(x, currentY), Offset(math.min(x + 4, plot.right).toDouble(), currentY), currentLine);
      }

      // Countdown to the close of the active broker timeframe candle.
      final now = DateTime.now().toUtc();
      final nowSeconds = now.millisecondsSinceEpoch ~/ 1000;
      final fixedSeconds = <String, int>{
        'M1': 60, 'M5': 300, 'M15': 900, 'M30': 1800,
        'H1': 3600, 'H4': 14400, 'D1': 86400, 'W1': 604800,
      };
      int remainingSeconds;
      if (timeframe == 'MN1') {
        final nextMonth = DateTime.utc(now.year, now.month + 1, 1);
        remainingSeconds = (nextMonth.millisecondsSinceEpoch ~/ 1000) - nowSeconds;
      } else {
        final duration = fixedSeconds[timeframe] ?? 3600;
        remainingSeconds = duration - (nowSeconds % duration);
      }
      remainingSeconds = remainingSeconds.clamp(0, 31 * 24 * 60 * 60).toInt();
      final hours = remainingSeconds ~/ 3600;
      final minutes = (remainingSeconds % 3600) ~/ 60;
      final seconds = remainingSeconds % 60;
      final countdown = hours > 0
          ? '${hours.toString().padLeft(2, '0')}:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}'
          : '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';

      final priceText = current.toStringAsFixed(priceDigits);
      final tagText = showCountdown ? '$priceText\n$countdown' : priceText;
      final tagHeight = showCountdown ? 34.0 : 18.0;
      final priceTag = Rect.fromLTWH(
        plot.right + 2,
        currentY - tagHeight / 2,
        right - 3,
        tagHeight,
      );
      canvas.drawRRect(RRect.fromRectAndRadius(priceTag, const Radius.circular(3)), Paint()..color = const Color(0xFF26A69A));
      final currentLabel = TextPainter(
        text: TextSpan(
          text: tagText,
          style: const TextStyle(color: Colors.white, fontSize: 8, height: 1.2, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.left,
      )..layout(maxWidth: right - 5);
      currentLabel.paint(canvas, Offset(plot.right + 4, currentY - currentLabel.height / 2));
    }

    // Show a denser bottom time scale, similar to a trading terminal.
    // Keep labels spaced far enough apart to avoid collisions on mobile.
    final timeLabelCount = (plot.width / 88).floor().clamp(4, 10).toInt();
    final labels = <int>{};
    for (var tick = 0; tick <= timeLabelCount; tick++) {
      labels.add((tick * (candles.length - 1) / timeLabelCount)
          .round()
          .clamp(0, candles.length - 1));
    }
    double? lastLabelRight;
    for (final index in labels) {
      final date = DateTime.fromMillisecondsSinceEpoch(candles[index].time * 1000, isUtc: true);
      final text = candles[index].time == 0 ? '' : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
      if (text.isEmpty) continue;
      final tp = TextPainter(text: TextSpan(text: text, style: axisStyle.copyWith(fontSize: 8)), textDirection: TextDirection.ltr)..layout();
      final x = (plot.left + step * (index + 0.5) + panOffsetPx - tp.width / 2).clamp(plot.left, plot.right - tp.width).toDouble();
      if (lastLabelRight != null && x < lastLabelRight + 8.0) continue;
      tp.paint(canvas, Offset(x, size.height - bottom + 3));
      lastLabelRight = x + tp.width;
    }
  }

  @override
  bool shouldRepaint(covariant _CandlePainter oldDelegate) =>
    !identical(oldDelegate.candles, candles) ||
    oldDelegate.isDark != isDark ||
    !listEquals(oldDelegate.positions, positions) ||
    !mapEquals(oldDelegate.symbolMarketDetails, symbolMarketDetails) ||
    oldDelegate.selectedIndex != selectedIndex ||
    oldDelegate.crosshairPrice != crosshairPrice ||
    oldDelegate.measureAnchorGlobalIndex != measureAnchorGlobalIndex ||
    oldDelegate.measureAnchorPrice != measureAnchorPrice ||
    oldDelegate.measureTargetGlobalIndex != measureTargetGlobalIndex ||
    oldDelegate.measureTargetPrice != measureTargetPrice ||
    oldDelegate.priceDigits != priceDigits ||
    oldDelegate.pointSize != pointSize ||
    oldDelegate.tickSize != tickSize ||
    oldDelegate.tickValue != tickValue ||
    oldDelegate.profitCurrency != profitCurrency ||
    oldDelegate.liveBid != liveBid ||
    oldDelegate.liveAsk != liveAsk ||
    oldDelegate.timeframe != timeframe ||
    !listEquals(oldDelegate.indicatorSeries, indicatorSeries) ||
    oldDelegate.indicatorStartIndex != indicatorStartIndex ||
    !listEquals(oldDelegate.drawings, drawings) ||
    oldDelegate.selectedDrawingIndex != selectedDrawingIndex ||
    oldDelegate.drawingTool != drawingTool ||
    oldDelegate.previewStart != previewStart ||
    oldDelegate.previewEnd != previewEnd ||
    oldDelegate.priceScaleFactor != priceScaleFactor ||
    oldDelegate.priceScaleOffset != priceScaleOffset ||
    oldDelegate.panOffsetPx != panOffsetPx ||
    oldDelegate.pendingPreview != pendingPreview ||
    oldDelegate.rightPaddingSlots != rightPaddingSlots ||
    oldDelegate.showCountdown != showCountdown;
}

class _OrderLevelLadderChart extends StatefulWidget {
  const _OrderLevelLadderChart({
    required this.isDark,
    required this.priceDigits,
    required this.pointSize,
    required this.tickSize,
    required this.fallbackPrice,
    required this.liveBidListenable,
    required this.liveAskListenable,
    required this.quoteRevision,
    required this.pendingPreview,
    this.onLevelChanged,
  });

  final bool isDark;
  final int priceDigits;
  final double pointSize;
  final double tickSize;
  final double fallbackPrice;
  final ValueListenable<double?> liveBidListenable;
  final ValueListenable<double?> liveAskListenable;
  final ValueListenable<int> quoteRevision;
  final _ChartPendingOrderPreview? pendingPreview;
  final void Function(String field, double price)? onLevelChanged;

  @override
  State<_OrderLevelLadderChart> createState() => _OrderLevelLadderChartState();
}

class _OrderLevelLadderChartState extends State<_OrderLevelLadderChart> {
  String? _draggingField;
  double _dragYOffset = 0.0;

  ({double min, double max}) _computeRange(double? bid, double? ask) {
    final prices = <double>[];
    if (bid != null && bid > 0) prices.add(bid);
    if (ask != null && ask > 0) prices.add(ask);
    final preview = widget.pendingPreview;
    if (preview != null) {
      if (preview.price > 0) prices.add(preview.price);
      if (preview.triggerPrice != null && preview.triggerPrice! > 0) prices.add(preview.triggerPrice!);
      if (preview.sl != null && preview.sl! > 0) prices.add(preview.sl!);
      if (preview.tp != null && preview.tp! > 0) prices.add(preview.tp!);
    }
    if (prices.isEmpty && widget.fallbackPrice > 0) prices.add(widget.fallbackPrice);
    if (prices.isEmpty) return (min: 0.0, max: 1.0);
    var minP = prices.reduce(math.min);
    var maxP = prices.reduce(math.max);
    final minSpan = math.max(widget.pointSize * 120, minP * 0.0015);
    if (maxP - minP < minSpan) {
      final mid = (minP + maxP) * 0.5;
      minP = mid - minSpan * 0.5;
      maxP = mid + minSpan * 0.5;
    }
    final pad = (maxP - minP) * 0.18;
    return (min: minP - pad, max: maxP + pad);
  }

  double _priceToY(double price, double minP, double maxP, double height) {
    const topPad = 14.0;
    const bottomPad = 14.0;
    final plotH = math.max(20.0, height - topPad - bottomPad);
    final norm = (price - minP) / math.max(1e-9, maxP - minP);
    return topPad + (1.0 - norm) * plotH;
  }

  double _yToPrice(double y, double minP, double maxP, double height) {
    const topPad = 14.0;
    const bottomPad = 14.0;
    final plotH = math.max(20.0, height - topPad - bottomPad);
    final norm = (1.0 - ((y - topPad) / plotH)).clamp(0.0, 1.0);
    return minP + norm * (maxP - minP);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: widget.quoteRevision,
      builder: (context, _, _) {
        final bid = widget.liveBidListenable.value;
        final ask = widget.liveAskListenable.value;
        final range = _computeRange(bid, ask);
        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final height = constraints.maxHeight;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragStart: (details) {
                final preview = widget.pendingPreview;
                if (preview == null || widget.onLevelChanged == null) return;
                String? nearestField;
                var bestDist = 24.0;
                for (final item in <({String field, double? val})>[
                  (field: 'sl', val: preview.sl),
                  (field: 'tp', val: preview.tp),
                  (field: 'triggerPrice', val: preview.triggerPrice),
                  (field: 'price', val: preview.price > 0 ? preview.price : null),
                ]) {
                  if (item.val == null || item.val! <= 0) continue;
                  final y = _priceToY(item.val!, range.min, range.max, height);
                  final dist = (details.localPosition.dy - y).abs();
                  if (dist < bestDist) {
                    bestDist = dist;
                    nearestField = item.field;
                    _dragYOffset = details.localPosition.dy - y;
                  }
                }
                _draggingField = nearestField;
              },
              onVerticalDragUpdate: (details) {
                if (_draggingField == null || widget.onLevelChanged == null) return;
                final raw = _yToPrice(details.localPosition.dy - _dragYOffset, range.min, range.max, height);
                final inc = widget.tickSize > 0
                    ? widget.tickSize
                    : (widget.pointSize > 0 ? widget.pointSize : math.pow(10, -widget.priceDigits).toDouble());
                final snapped = (raw / inc).roundToDouble() * inc;
                if (snapped.isFinite && snapped > 0) {
                  widget.onLevelChanged!(_draggingField!, snapped);
                }
              },
              onVerticalDragEnd: (_) {
                _draggingField = null;
                _dragYOffset = 0.0;
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: CustomPaint(
                  size: Size(width, height),
                  painter: _OrderLevelLadderPainter(
                    isDark: widget.isDark,
                    priceDigits: widget.priceDigits,
                    minPrice: range.min,
                    maxPrice: range.max,
                    bid: bid,
                    ask: ask,
                    preview: widget.pendingPreview,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _OrderLevelLadderPainter extends CustomPainter {
  const _OrderLevelLadderPainter({
    required this.isDark,
    required this.priceDigits,
    required this.minPrice,
    required this.maxPrice,
    required this.bid,
    required this.ask,
    required this.preview,
  });

  final bool isDark;
  final int priceDigits;
  final double minPrice;
  final double maxPrice;
  final double? bid;
  final double? ask;
  final _ChartPendingOrderPreview? preview;

  double _toY(double price, double height) {
    const topPad = 14.0;
    const bottomPad = 14.0;
    final plotH = math.max(20.0, height - topPad - bottomPad);
    final norm = (price - minPrice) / math.max(1e-9, maxPrice - minPrice);
    return topPad + (1.0 - norm) * plotH;
  }

  void _drawDashedLine(Canvas canvas, double x1, double x2, double y, Paint paint) {
    const dash = 4.0;
    const gap = 3.0;
    var x = x1;
    while (x < x2) {
      final end = math.min(x + dash, x2);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x += dash + gap;
    }
  }

  void _drawAxisTag(Canvas canvas, double rightX, double y, String text, Color bg) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final boxW = tp.width + 10;
    final boxH = 17.0;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(rightX - boxW - 2, y - boxH * 0.5, boxW, boxH),
      const Radius.circular(4),
    );
    canvas.drawRRect(rect, Paint()..color = bg);
    tp.paint(canvas, Offset(rect.left + 5, y - tp.height * 0.5));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bg = isDark ? const Color(0xFF0E1624) : const Color(0xFFF8FAFC);
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    final plotRight = size.width - 68;
    final gridPaint = Paint()
      ..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08)
      ..strokeWidth = 1;
    const gridRows = 7;
    for (var i = 0; i <= gridRows; i++) {
      final t = i / gridRows;
      final p = minPrice + (maxPrice - minPrice) * t;
      final y = _toY(p, size.height);
      _drawDashedLine(canvas, 8, plotRight, y, gridPaint);
      final tp = TextPainter(
        text: TextSpan(
          text: p.toStringAsFixed(priceDigits),
          style: TextStyle(
            color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.55),
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(size.width - tp.width - 6, y - tp.height * 0.5));
    }

    if (ask != null && ask! > 0) {
      final y = _toY(ask!, size.height);
      canvas.drawLine(Offset(8, y), Offset(plotRight, y), Paint()..color = const Color(0xFFE34D59)..strokeWidth = 1.1);
      _drawAxisTag(canvas, size.width - 2, y, ask!.toStringAsFixed(priceDigits), const Color(0xFFE34D59));
    }
    if (bid != null && bid! > 0) {
      final y = _toY(bid!, size.height);
      canvas.drawLine(Offset(8, y), Offset(plotRight, y), Paint()..color = const Color(0xFF2563EB)..strokeWidth = 1.2);
      _drawAxisTag(canvas, size.width - 2, y, bid!.toStringAsFixed(priceDigits), const Color(0xFF2563EB));
    }

    final p = preview;
    if (p == null) return;

    void drawDraggableLevel(double price, String label, Color color) {
      if (price <= 0) return;
      final y = _toY(price, size.height);
      _drawDashedLine(canvas, 8, plotRight, y, Paint()..color = color..strokeWidth = 1.3);
      final cx = plotRight * 0.48;
      canvas.drawCircle(Offset(cx, y), 6.5, Paint()..color = color);
      canvas.drawCircle(Offset(cx, y), 6.5, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 1.5);
      final lp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(color: color, fontSize: 10.5, fontWeight: FontWeight.w800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      lp.paint(canvas, Offset(12, y - lp.height - 2));
      _drawAxisTag(canvas, size.width - 2, y, price.toStringAsFixed(priceDigits), color);
    }

    if (p.price > 0) drawDraggableLevel(p.price, 'Price', const Color(0xFF64748B));
    if (p.triggerPrice != null && p.triggerPrice! > 0) {
      drawDraggableLevel(p.triggerPrice!, 'Stop Limit', const Color(0xFFF59E0B));
    }
    if (p.tp != null && p.tp! > 0) drawDraggableLevel(p.tp!, 'TP', const Color(0xFF16A36A));
    if (p.sl != null && p.sl! > 0) drawDraggableLevel(p.sl!, 'SL', const Color(0xFFF59E0B));
  }

  @override
  bool shouldRepaint(covariant _OrderLevelLadderPainter oldDelegate) =>
      oldDelegate.isDark != isDark ||
      oldDelegate.minPrice != minPrice ||
      oldDelegate.maxPrice != maxPrice ||
      oldDelegate.bid != bid ||
      oldDelegate.ask != ask ||
      oldDelegate.preview != preview;
}

class _Mt5CrosshairIcon extends StatelessWidget {
  const _Mt5CrosshairIcon({required this.active, required this.color});
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: active
          ? BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(7),
            )
          : null,
      child: CustomPaint(
        painter: _Mt5CrosshairIconPainter(color: color),
      ),
    );
  }
}

class _Mt5CrosshairIconPainter extends CustomPainter {
  const _Mt5CrosshairIconPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * 0.5, size.height * 0.5);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    const inner = 3.6;
    const outer = 7.8;
    canvas.drawLine(Offset(c.dx, c.dy - outer), Offset(c.dx, c.dy - inner), paint);
    canvas.drawLine(Offset(c.dx, c.dy + inner), Offset(c.dx, c.dy + outer), paint);
    canvas.drawLine(Offset(c.dx - outer, c.dy), Offset(c.dx - inner, c.dy), paint);
    canvas.drawLine(Offset(c.dx + inner, c.dy), Offset(c.dx + outer, c.dy), paint);
    canvas.drawCircle(c, 1.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _Mt5CrosshairIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
