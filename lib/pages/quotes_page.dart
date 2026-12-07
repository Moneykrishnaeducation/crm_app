import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/auth_api.dart';
import '../services/flutter_app_websocket_service.dart';

/// Account entry from Trading, Demo, PAMM, or MAM used to load group quotes.
class QuotesAccountSource {
  const QuotesAccountSource({
    required this.login,
    required this.label,
    required this.category,
    this.groupName = '',
  });

  final String login;
  final String label;
  final String category; // 'Trading' | 'Demo' | 'PAMM' | 'MAM'
  final String groupName;
}

class _QuoteItem {
  const _QuoteItem({
    required this.symbol,
    required this.category,
    required this.tab,
    required this.digits,
    required this.accountLogin,
    this.sell = '—',
    this.buy = '—',
    this.sellPrice = 0,
    this.buyPrice = 0,
    this.sellColor,
    this.buyColor,
    this.change = '—',
    this.time = 'MT5',
  });

  final String symbol;
  final String category;
  final String tab;
  final int digits;
  final String accountLogin;
  final String sell;
  final String buy;
  final double sellPrice;
  final double buyPrice;
  final Color? sellColor;
  final Color? buyColor;
  final String change;
  final String time;

  _QuoteItem copyWith({
    String? sell,
    String? buy,
    double? sellPrice,
    double? buyPrice,
    Color? sellColor,
    Color? buyColor,
    String? change,
    String? time,
  }) {
    return _QuoteItem(
      symbol: symbol,
      category: category,
      tab: tab,
      digits: digits,
      accountLogin: accountLogin,
      sell: sell ?? this.sell,
      buy: buy ?? this.buy,
      sellPrice: sellPrice ?? this.sellPrice,
      buyPrice: buyPrice ?? this.buyPrice,
      sellColor: sellColor,
      buyColor: buyColor,
      change: change ?? this.change,
      time: time ?? this.time,
    );
  }
}

typedef QuotesTradeCallback = void Function({
  required String symbol,
  required double sellPrice,
  required double buyPrice,
  required String sellDisplay,
  required String buyDisplay,
  required int digits,
  required String accountLogin,
});

/// Standalone Quotes page loading MT5 group-based live quotes for
/// Trading, Demo, PAMM, and MAM account logins.
class QuotesPage extends StatefulWidget {
  const QuotesPage({
    super.key,
    this.initialAccounts = const <QuotesAccountSource>[],
    this.initialSelectedLogin,
    this.initialSelectedCategory,
    this.onRefreshAccounts,
    this.onOpenTrade,
  });

  final List<QuotesAccountSource> initialAccounts;
  final String? initialSelectedLogin;
  final String? initialSelectedCategory;
  final Future<void> Function()? onRefreshAccounts;
  final QuotesTradeCallback? onOpenTrade;

  @override
  State<QuotesPage> createState() => _QuotesPageState();
}

class _QuotesPageState extends State<QuotesPage> {
  static const String _favoriteStorageKey = 'dashboard_market_favorites_v1';
  static const List<String> _sourceCategories = <String>[
    'All',
    'Trading',
    'Demo',
    'PAMM',
    'MAM',
  ];
  static const List<String> _marketTabs = <String>[
    'Favorites',
    'Metals',
    'Energy',
    'Forex',
    'Index',
    'Cryptos',
    'Other',
    'All',
  ];

  final FlutterAppWebSocketService _flutterWs =
      FlutterAppWebSocketService.instance;
  final TextEditingController _searchController = TextEditingController();

  List<QuotesAccountSource> _accounts = const [];
  String _selectedSourceCategory = 'All';
  QuotesAccountSource? _selectedAccount;
  bool _accountsLoading = true;

  List<_QuoteItem> _items = const [];
  bool _symbolsLoading = true;
  String? _symbolsError;
  String _activeGroupName = '';
  int _selectedMarketTabIndex = 0;
  String _searchQuery = '';
  final Set<String> _favoriteSymbols = <String>{};

  int _symbolsRequestId = 0;
  bool _symbolsRequestSent = false;
  StreamSubscription<Map<String, dynamic>>? _wsSubscription;

  @override
  void initState() {
    super.initState();
    _accounts = List<QuotesAccountSource>.of(widget.initialAccounts);
    final requestedLogin = widget.initialSelectedLogin?.trim() ?? '';
    final requestedCategory = widget.initialSelectedCategory?.trim() ?? '';
    if (requestedCategory.isNotEmpty &&
        _sourceCategories.contains(requestedCategory)) {
      _selectedSourceCategory = requestedCategory;
    }
    if (requestedLogin.isNotEmpty) {
      final match = _accounts.where(
        (a) =>
            a.login == requestedLogin &&
            (requestedCategory.isEmpty || a.category == requestedCategory),
      );
      _selectedAccount = match.isNotEmpty
          ? match.first
          : QuotesAccountSource(
              login: requestedLogin,
              label: '${requestedCategory.isEmpty ? 'Trading' : requestedCategory} #$requestedLogin',
              category: requestedCategory.isEmpty ? 'Trading' : requestedCategory,
            );
    } else if (_accounts.isNotEmpty) {
      _selectedAccount = _accounts.first;
    }
    _wsSubscription = _flutterWs.messages.listen(_handleWsMessage);
    _flutterWs.connectionState.addListener(_onWsConnectionChanged);
    unawaited(_loadFavorites());
    unawaited(_loadAllAccounts());
  }

  @override
  void dispose() {
    _flutterWs.connectionState.removeListener(_onWsConnectionChanged);
    _wsSubscription?.cancel();
    _flutterWs.sendJson(<String, dynamic>{'type': 'symbols_unsubscribe'});
    _searchController.dispose();
    _symbolsRequestId++;
    super.dispose();
  }

  void _onWsConnectionChanged() {
    if (_flutterWs.isConnected && !_symbolsRequestSent) {
      _requestSymbols();
    }
  }

  Future<void> _loadFavorites() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getStringList(_favoriteStorageKey) ?? const [];
      if (!mounted) return;
      setState(() {
        _favoriteSymbols
          ..clear()
          ..addAll(
            stored
                .map((s) => s.trim().toUpperCase())
                .where((s) => s.isNotEmpty),
          );
      });
    } catch (_) {}
  }

  Future<void> _toggleFavorite(String symbol) async {
    final normalized = symbol.trim().toUpperCase();
    if (normalized.isEmpty) return;
    setState(() {
      if (!_favoriteSymbols.add(normalized)) {
        _favoriteSymbols.remove(normalized);
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(
        _favoriteStorageKey,
        _favoriteSymbols.toList()..sort(),
      );
    } catch (_) {}
  }

  String _pickString(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final value = (map[key] ?? '').toString().trim();
      if (value.isNotEmpty && value.toLowerCase() != 'null') return value;
    }
    return '';
  }

  List<Map<String, dynamic>> _extractList(dynamic raw, List<String> keys) {
    if (raw is List) {
      return raw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
    }
    if (raw is Map) {
      for (final key in keys) {
        final candidate = raw[key];
        if (candidate is List) {
          return candidate
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList();
        }
      }
      if (raw['data'] is Map) {
        return _extractList(raw['data'], keys);
      }
    }
    return const [];
  }

  Future<void> _loadAllAccounts({bool refresh = false}) async {
    if (mounted) setState(() => _accountsLoading = true);

    final collected = <QuotesAccountSource>[];
    final seen = <String>{};

    void addAccount(QuotesAccountSource account) {
      final login = account.login.trim();
      if (login.isEmpty) return;
      final key = '${account.category}:$login';
      if (seen.add(key)) collected.add(account);
    }

    // 1. Trading & Demo accounts from API (fallback to initialAccounts)
    try {
      final response = await AuthApi.instance.getUserTradingAccounts(
        fresh: refresh,
      );
      final rows = _extractList(response, const [
        'accounts',
        'results',
        'data',
      ]);
      for (final row in rows) {
        final login = _pickString(row, const [
          'account_id',
          'login',
          'mt5_login',
          'id',
        ]);
        if (login.isEmpty) continue;
        final accountType = _pickString(row, const [
          'account_type',
          'type',
          'mode',
        ]).toLowerCase();
        final isDemo = accountType.contains('demo');
        final category = isDemo ? 'Demo' : 'Trading';
        final label = _pickString(row, const [
          'account_name',
          'name',
          'alias',
          'account_type',
        ]);
        final group = _pickString(row, const [
          'group_name',
          'group',
          'mt5_group',
        ]);
        addAccount(
          QuotesAccountSource(
            login: login,
            label: label.isEmpty ? '$category #$login' : label,
            category: category,
            groupName: group,
          ),
        );
      }
    } catch (_) {
      for (final acc in widget.initialAccounts) {
        addAccount(acc);
      }
    }

    // Ensure initialAccounts are also present if API omitted any
    for (final acc in widget.initialAccounts) {
      addAccount(acc);
    }

    // 2. PAMM (managed + investments)
    try {
      final results = await Future.wait([
        AuthApi.instance.getPammManaged().catchError((_) => <String, dynamic>{}),
        AuthApi.instance
            .getPammInvestments()
            .catchError((_) => <String, dynamic>{}),
      ]);
      for (final row in _extractList(results[0], const [
        'pools',
        'managed',
        'results',
        'data',
      ])) {
        final login = _pickString(row, const [
          'mt5_account_id',
          'pamm_mt5_account_id',
          'login',
          'account_id',
        ]);
        final label = _pickString(row, const ['name', 'pool_name', 'title']);
        final group = _pickString(row, const ['group_name', 'group']);
        addAccount(
          QuotesAccountSource(
            login: login,
            label: label.isEmpty ? 'PAMM #$login' : label,
            category: 'PAMM',
            groupName: group,
          ),
        );
      }
      for (final row in _extractList(results[1], const [
        'investments',
        'results',
        'data',
      ])) {
        final nested = row['pamm'] is Map
            ? (row['pamm'] as Map).cast<String, dynamic>()
            : const <String, dynamic>{};
        var login = _pickString(row, const [
          'pamm_mt5_account_id',
          'mt5_account_id',
          'login',
          'account_id',
        ]);
        if (login.isEmpty && nested.isNotEmpty) {
          login = _pickString(nested, const [
            'mt5_account_id',
            'pamm_mt5_account_id',
            'login',
          ]);
        }
        final label = _pickString(row, const [
          'pamm_name',
          'pool_name',
          'investor_name',
        ]);
        final group = _pickString(row, const ['group_name', 'group']);
        addAccount(
          QuotesAccountSource(
            login: login,
            label: label.isEmpty ? 'PAMM #$login' : label,
            category: 'PAMM',
            groupName: group,
          ),
        );
      }
    } catch (_) {}

    // 3. MAM (master + investments)
    try {
      final results = await Future.wait([
        AuthApi.instance
            .getUserMamAccounts()
            .catchError((_) => <Map<String, dynamic>>[]),
        AuthApi.instance
            .getUserMamInvestments()
            .catchError((_) => <String, dynamic>{}),
      ]);
      for (final row in (results[0] as List<Map<String, dynamic>>)) {
        final login = _pickString(row, const [
          'account_id',
          'login',
          'mt5_account_id',
          'id',
        ]);
        final label = _pickString(row, const [
          'account_name',
          'name',
          'mam_name',
        ]);
        final group = _pickString(row, const ['group_name', 'group']);
        addAccount(
          QuotesAccountSource(
            login: login,
            label: label.isEmpty ? 'MAM #$login' : label,
            category: 'MAM',
            groupName: group,
          ),
        );
      }
      for (final row in _extractList(results[1], const [
        'investments',
        'results',
        'data',
      ])) {
        final login = _pickString(row, const [
          'account_id',
          'login',
          'mt5_account_id',
          'mam_account_id',
        ]);
        final label = _pickString(row, const [
          'mam_name',
          'account_name',
          'name',
        ]);
        final group = _pickString(row, const ['group_name', 'group']);
        addAccount(
          QuotesAccountSource(
            login: login,
            label: label.isEmpty ? 'MAM #$login' : label,
            category: 'MAM',
            groupName: group,
          ),
        );
      }
    } catch (_) {}

    if (!mounted) return;
    QuotesAccountSource? nextSelected = _selectedAccount;
    final requestedLogin = widget.initialSelectedLogin?.trim() ?? '';
    if (nextSelected != null) {
      final match = collected.where(
        (a) => a.login == nextSelected!.login && a.category == nextSelected.category,
      );
      if (match.isNotEmpty) {
        nextSelected = match.first;
      } else if (requestedLogin.isNotEmpty && nextSelected.login == requestedLogin) {
        final byLogin = collected.where((a) => a.login == requestedLogin);
        nextSelected = byLogin.isNotEmpty ? byLogin.first : nextSelected;
      } else {
        nextSelected = null;
      }
    }
    nextSelected ??= collected.isNotEmpty ? collected.first : null;

    final accountChanged =
        nextSelected?.login != _selectedAccount?.login ||
        nextSelected?.category != _selectedAccount?.category;

    setState(() {
      _accounts = collected;
      _selectedAccount = nextSelected;
      _accountsLoading = false;
    });

    if (accountChanged || _items.isEmpty) {
      await _loadSymbolsForSelectedAccount(force: true);
    }
  }

  List<QuotesAccountSource> get _visibleAccounts {
    if (_selectedSourceCategory == 'All') return _accounts;
    return _accounts
        .where((a) => a.category == _selectedSourceCategory)
        .toList(growable: false);
  }

  void _selectSourceCategory(String category) {
    setState(() => _selectedSourceCategory = category);
    final visible = _visibleAccounts;
    if (visible.isNotEmpty &&
        (_selectedAccount == null ||
            (category != 'All' && _selectedAccount!.category != category))) {
      _selectAccount(visible.first);
    }
  }

  void _selectAccount(QuotesAccountSource account) {
    if (_selectedAccount?.login == account.login &&
        _selectedAccount?.category == account.category) {
      return;
    }
    _flutterWs.sendJson(<String, dynamic>{'type': 'symbols_unsubscribe'});
    setState(() => _selectedAccount = account);
    unawaited(_loadSymbolsForSelectedAccount(force: true));
  }

  Future<void> _loadSymbolsForSelectedAccount({bool force = false}) async {
    final account = _selectedAccount;
    if (account == null) {
      _symbolsRequestId++;
      if (!mounted) return;
      setState(() {
        _items = const [];
        _activeGroupName = '';
        _symbolsLoading = false;
        _symbolsError =
            'No Trading, Demo, PAMM, or MAM account logins were found.';
      });
      return;
    }

    if (!force &&
        _items.isNotEmpty &&
        _items.first.accountLogin == account.login) {
      _sendSymbolSubscription();
      return;
    }

    _symbolsRequestId++;
    _symbolsRequestSent = false;
    if (mounted) {
      setState(() {
        _items = const [];
        _symbolsLoading = true;
        _symbolsError = null;
        _activeGroupName = account.groupName;
      });
    }
    _requestSymbols();
  }

  void _requestSymbols() {
    if (!_flutterWs.isConnected) {
      _symbolsRequestSent = false;
      return;
    }
    if (_symbolsRequestSent) return;
    final account = _selectedAccount;
    if (account == null) return;
    final requestId = _symbolsRequestId;
    final sent = _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_list_request',
      'account_id': account.login,
      'request_id': requestId,
    });
    if (sent) {
      _symbolsRequestSent = true;
    }
  }

  void _sendSymbolSubscription() {
    if (!_flutterWs.isConnected || _items.isEmpty) return;
    final account = _selectedAccount;
    if (account == null) return;
    _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_subscribe',
      'account_id': account.login,
      'symbols': _items.map((item) => item.symbol).toList(growable: false),
    });
  }

  void _handleWsMessage(Map<String, dynamic> message) {
    final type = (message['type'] ?? '').toString();
    if (type == 'symbols_list') {
      _applySymbolList(message);
      return;
    }
    if (type == 'symbols_list_error') {
      final responseId = (message['request_id'] as num?)?.toInt();
      if (responseId != null && responseId != _symbolsRequestId) return;
      if (!mounted) return;
      setState(() {
        _symbolsLoading = false;
        _items = const [];
        _symbolsError =
            (message['message'] ?? 'Unable to load MT5 symbols.').toString();
      });
      return;
    }
    if (type != 'symbol_quote') return;

    final symbol = (message['symbol'] ?? '').toString();
    final bid = (message['bid'] as num?)?.toDouble() ?? 0;
    final ask = (message['ask'] as num?)?.toDouble() ?? 0;
    if (symbol.isEmpty || bid <= 0 || ask <= 0 || !mounted) return;

    var changed = false;
    final updated = _items.map((item) {
      if (item.symbol != symbol) return item;
      changed = true;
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
      return item.copyWith(
        sell: bid.toStringAsFixed(digits),
        buy: ask.toStringAsFixed(digits),
        sellPrice: bid,
        buyPrice: ask,
        sellColor: sellColor,
        buyColor: buyColor,
        change: 'LIVE',
        time: 'LIVE',
      );
    }).toList(growable: false);

    if (changed) setState(() => _items = updated);
  }

  void _applySymbolList(Map<String, dynamic> message) {
    final responseId = (message['request_id'] as num?)?.toInt();
    if (responseId != null && responseId != _symbolsRequestId) return;
    final account = _selectedAccount;
    final responseAccount = (message['account_id'] ?? '').toString().trim();
    if (account == null ||
        (responseAccount.isNotEmpty && responseAccount != account.login)) {
      return;
    }

    final rawSymbols = message['symbols'];
    final items = <_QuoteItem>[];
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
          _ => 'Other',
        };
        items.add(
          _QuoteItem(
            symbol: symbol,
            category: category,
            tab: tab,
            digits: (row['digits'] as num?)?.toInt() ?? 5,
            accountLogin: account.login,
          ),
        );
      }
    }

    if (!mounted) return;
    final group = (message['group'] ?? account.groupName).toString().trim();
    setState(() {
      _activeGroupName = group;
      _items = items;
      _symbolsLoading = false;
      _symbolsError = items.isEmpty
          ? 'No tradable symbols were returned for login #${account.login}.'
          : null;
    });
    _sendSymbolSubscription();
  }

  List<_QuoteItem> get _filteredItems {
    final tabName = _marketTabs[_selectedMarketTabIndex];
    final query = _searchQuery.trim().toLowerCase();
    return _items.where((item) {
      if (tabName == 'Favorites') {
        if (!_favoriteSymbols.contains(item.symbol.toUpperCase())) return false;
      } else if (tabName != 'All' && item.tab != tabName) {
        return false;
      }
      if (query.isNotEmpty && !item.symbol.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList(growable: false);
  }

  Color _categoryAccent(String category) => switch (category) {
        'Trading' => const Color(0xFF1D5AFF),
        'Demo' => const Color(0xFF0EA5E9),
        'PAMM' => const Color(0xFFD8A82E),
        'MAM' => const Color(0xFF10B981),
        _ => const Color(0xFF64748B),
      };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final compact = MediaQuery.sizeOf(context).width < 380;
    final quoteColumnWidth = compact ? 64.0 : 72.0;
    final quoteColumnGap = compact ? 6.0 : 10.0;
    final visibleAccounts = _visibleAccounts;
    final filtered = _filteredItems;

    return RefreshIndicator(
      onRefresh: () async {
        if (widget.onRefreshAccounts != null) {
          await widget.onRefreshAccounts!();
        }
        await _loadAllAccounts(refresh: true);
      },
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Quotes',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.35,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        _selectedAccount == null
                            ? 'Select Trading, Demo, PAMM, or MAM login'
                            : '${_selectedAccount!.category} #${_selectedAccount!.login}'
                                '${_activeGroupName.isEmpty ? '' : ' · $_activeGroupName'}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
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
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.45,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _sourceCategories.map((cat) {
                  final active = _selectedSourceCategory == cat;
                  final count = cat == 'All'
                      ? _accounts.length
                      : _accounts.where((a) => a.category == cat).length;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text('$cat ($count)'),
                      selected: active,
                      onSelected: (_) => _selectSourceCategory(cat),
                    ),
                  );
                }).toList(growable: false),
              ),
            ),
            const SizedBox(height: 10),
            if (_accountsLoading && _accounts.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 10),
                child: LinearProgressIndicator(minHeight: 2),
              )
            else if (visibleAccounts.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF152238)
                      : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  'No $_selectedSourceCategory account logins available.',
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: visibleAccounts.map((account) {
                    final selected = _selectedAccount?.login == account.login &&
                        _selectedAccount?.category == account.category;
                    final accent = _categoryAccent(account.category);
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: InkWell(
                        onTap: () => _selectAccount(account),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? accent.withValues(alpha: isDark ? 0.22 : 0.12)
                                : (isDark
                                    ? const Color(0xFF132033)
                                    : const Color(0xFFF8FAFC)),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: selected
                                  ? accent
                                  : scheme.outlineVariant.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  account.category,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                '#${account.login}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(growable: false),
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _searchController,
              onChanged: (value) => setState(() => _searchQuery = value),
              decoration: InputDecoration(
                hintText: 'Search symbol (e.g. EURUSD, XAUUSD)...',
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(LucideIcons.x, size: 16),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      ),
                isDense: true,
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF132033)
                    : const Color(0xFFF4F7FB),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List.generate(_marketTabs.length, (index) {
                final active = _selectedMarketTabIndex == index;
                return InkWell(
                  onTap: () => setState(() => _selectedMarketTabIndex = index),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 38),
                    padding: EdgeInsets.symmetric(
                      horizontal: compact ? 11 : 14,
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
                            : scheme.outlineVariant.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      _marketTabs[index],
                      style: TextStyle(
                        fontSize: compact ? 12 : 13,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active
                            ? (isDark
                                ? const Color(0xFF60A5FA)
                                : const Color(0xFF1D5AFF))
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 16),
            if (filtered.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  children: [
                    Text(
                      'Product / Change',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: quoteColumnWidth,
                      child: Text(
                        'Sell',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurfaceVariant,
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
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Divider(
                height: 1,
                thickness: 0.8,
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ],
            if (_symbolsLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 28),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_symbolsError != null && filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Column(
                    children: [
                      Text(
                        _symbolsError!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _loadSymbolsForSelectedAccount(force: true),
                        icon: const Icon(LucideIcons.refreshCw, size: 15),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              )
            else if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 28),
                child: Center(
                  child: Text(
                    _marketTabs[_selectedMarketTabIndex] == 'Favorites'
                        ? 'No favorite symbols yet. Tap the star icon to pin symbols.'
                        : 'No symbols found in this category.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              ...filtered.map((item) {
                final isFav = _favoriteSymbols.contains(
                  item.symbol.toUpperCase(),
                );
                final canTrade = item.sellPrice > 0 &&
                    item.buyPrice > 0 &&
                    widget.onOpenTrade != null;
                return InkWell(
                  onTap: canTrade
                      ? () => widget.onOpenTrade!(
                            symbol: item.symbol,
                            sellPrice: item.sellPrice,
                            buyPrice: item.buyPrice,
                            sellDisplay: item.sell,
                            buyDisplay: item.buy,
                            digits: item.digits,
                            accountLogin: item.accountLogin,
                          )
                      : null,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 11,
                      horizontal: 4,
                    ),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: scheme.outlineVariant.withValues(alpha: 0.28),
                          width: 0.7,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: () => _toggleFavorite(item.symbol),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              isFav
                                  ? Icons.star_rounded
                                  : Icons.star_border_rounded,
                              size: 18,
                              color: isFav
                                  ? const Color(0xFFD8A82E)
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.symbol,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${item.tab} · ${item.time}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                  color: item.time == 'LIVE'
                                      ? const Color(0xFF10B981)
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: quoteColumnWidth,
                          child: Text(
                            item.sell,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: item.sellColor ?? scheme.onSurface,
                            ),
                          ),
                        ),
                        SizedBox(width: quoteColumnGap),
                        SizedBox(
                          width: quoteColumnWidth,
                          child: Text(
                            item.buy,
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [FontFeature.tabularFigures()],
                              color: item.buyColor ?? scheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
