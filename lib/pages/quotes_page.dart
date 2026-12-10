import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

import '../app_haptics.dart';
import '../services/auth_api.dart';
import '../services/flutter_app_websocket_service.dart';
import '../services/market_favorites.dart';
import '../widgets/app_error_state.dart';
import '../widgets/app_skeletonizer.dart';

/// Account entry from Trading, Demo, PAMM, or MAM used to load group quotes.
class QuotesAccountSource {
  const QuotesAccountSource({
    required this.login,
    required this.label,
    required this.category,
    this.groupName = '',
    this.groupAlias = '',
  });

  final String login;
  final String label;
  final String category; // 'Trading' | 'Demo' | 'PAMM' | 'MAM'
  final String groupName;
  final String groupAlias;
}

String _quotesGroupLabel(QuotesAccountSource account) {
  if (account.groupAlias.trim().isNotEmpty) return account.groupAlias.trim();
  if (account.groupName.trim().isNotEmpty) return account.groupName.trim();
  if (account.category == 'PAMM' || account.category == 'MAM') {
    return 'MT5 group unavailable';
  }
  return account.label;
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
    this.sellDirection = 0,
    this.buyDirection = 0,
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
  final int sellDirection; // -1 down, 0 neutral, 1 up
  final int buyDirection; // -1 down, 0 neutral, 1 up
  final String time;

  bool get hasLivePrices => sellPrice > 0 && buyPrice > 0;

  _QuoteItem copyWith({
    String? sell,
    String? buy,
    double? sellPrice,
    double? buyPrice,
    int? sellDirection,
    int? buyDirection,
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
      sellDirection: sellDirection ?? this.sellDirection,
      buyDirection: buyDirection ?? this.buyDirection,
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
    this.onOpenPendingTrade,
  });

  final List<QuotesAccountSource> initialAccounts;
  final String? initialSelectedLogin;
  final String? initialSelectedCategory;
  final Future<void> Function()? onRefreshAccounts;
  final QuotesTradeCallback? onOpenTrade;
  final QuotesTradeCallback? onOpenPendingTrade;

  @override
  State<QuotesPage> createState() => _QuotesPageState();
}

class _QuotesPageState extends State<QuotesPage> {
  static const List<String> _sourceCategories = <String>[
    'All',
    'Trading',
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
  String _activeGroupAlias = '';
  Map<String, String> _groupAliasesByName = const {};
  int _selectedMarketTabIndex = 0; // Default to Favorites
  String _searchQuery = '';
  final Set<String> _favoriteSymbols = <String>{};

  int _symbolsRequestId = 0;
  bool _symbolsRequestSent = false;
  bool _usedTradingFallbackForSymbols = false;
  String _symbolsRequestAccountLogin = '';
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
              label:
                  '${requestedCategory.isEmpty ? 'Trading' : requestedCategory} #$requestedLogin',
              category: requestedCategory.isEmpty
                  ? 'Trading'
                  : requestedCategory,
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
      final loaded = await loadMarketFavorites();
      if (!mounted) return;
      setState(() {
        _favoriteSymbols
          ..clear()
          ..addAll(loaded);
      });
      if (_items.isNotEmpty) {
        await _seedDefaultFavoritesIfNeeded(_items);
      }
    } catch (_) {}
  }

  Future<void> _seedDefaultFavoritesIfNeeded(List<_QuoteItem> items) async {
    try {
      final seeded = await seedDefaultMarketFavoritesIfNeeded(
        items.map((item) => item.symbol),
      );
      if (!mounted || seeded == null) return;
      setState(() {
        _favoriteSymbols
          ..clear()
          ..addAll(seeded);
      });
    } catch (_) {}
  }

  Future<void> _toggleFavorite(String symbol) async {
    final normalized = symbol.trim().toUpperCase();
    if (normalized.isEmpty) return;
    AppHaptics.selectionClick();
    setState(() {
      if (!_favoriteSymbols.add(normalized)) {
        _favoriteSymbols.remove(normalized);
      }
    });
    try {
      await saveMarketFavorites(_favoriteSymbols);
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
      return raw
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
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

  String _normalizeGroupKey(String raw) =>
      raw.trim().replaceAll(r'\', '/').toLowerCase();

  String _pickScalarString(Map<String, dynamic> map, List<String> keys) {
    for (final key in keys) {
      final raw = map[key];
      if (raw is Map || raw is List) continue;
      final value = (raw ?? '').toString().trim();
      if (value.isNotEmpty && value.toLowerCase() != 'null') return value;
    }
    return '';
  }

  ({String groupName, String groupAlias}) _extractGroupInfo(
    Map<String, dynamic> row, {
    Map<String, String> aliasById = const {},
  }) {
    var groupName = _pickScalarString(row, const [
      'group_name',
      'groupName',
      'trading_group_name',
      'tradingGroupName',
      'mt5_group_name',
      'mt5_group',
      'group',
      'trading_group',
    ]);
    var groupAlias = _pickScalarString(row, const [
      'group_alias',
      'groupAlias',
      'group_alias_name',
      'groupAliasName',
      'trading_group_alias',
      'tradingGroupAlias',
      'group_display_name',
      'alias_name',
      'alias',
    ]);

    for (final nestedKey in const [
      'group',
      'trading_group',
      'mt5_account',
      'account',
    ]) {
      final nestedRaw = row[nestedKey];
      if (nestedRaw is Map) {
        final nested = nestedRaw.cast<String, dynamic>();
        if (groupName.isEmpty) {
          groupName = _pickScalarString(nested, const [
            'name',
            'group_name',
            'groupName',
            'trading_group_name',
            'mt5_group_name',
            'group',
          ]);
        }
        if (groupAlias.isEmpty) {
          groupAlias = _pickScalarString(nested, const [
            'alias',
            'group_alias',
            'groupAlias',
            'alias_name',
            'display_name',
            'label',
          ]);
        }
        if (groupAlias.isEmpty) {
          final nestedId = _pickScalarString(nested, const ['id', 'group_id']);
          if (nestedId.isNotEmpty && aliasById.containsKey(nestedId)) {
            groupAlias = aliasById[nestedId]!;
          }
        }
      }
    }

    if (groupAlias.isEmpty) {
      final groupId = _pickScalarString(row, const [
        'group_id',
        'trading_group_id',
      ]);
      if (groupId.isNotEmpty && aliasById.containsKey(groupId)) {
        groupAlias = aliasById[groupId]!;
      }
    }

    return (groupName: groupName, groupAlias: groupAlias);
  }

  String _resolveGroupAlias({
    String explicitAlias = '',
    String groupName = '',
    Map<String, String>? aliasMap,
  }) {
    final trimmedAlias = explicitAlias.trim();
    if (trimmedAlias.isNotEmpty) return trimmedAlias;
    final map = aliasMap ?? _groupAliasesByName;
    final key = _normalizeGroupKey(groupName);
    if (key.isEmpty) return '';
    return map[key] ?? '';
  }

  Future<void> _loadAllAccounts({bool refresh = false}) async {
    if (mounted) setState(() => _accountsLoading = true);

    final collected = <QuotesAccountSource>[];
    final seen = <String>{};
    final mamLogins = <String>{};
    final mamInvestorLogins = <String>{};
    final aliasByName = <String, String>{};
    final aliasById = <String, String>{};

    // Fetch configured trading group aliases for real & demo groups.
    try {
      final groupResponses = await Future.wait([
        AuthApi.instance
            .getTradingGroups(type: 'real')
            .catchError((_) => <String, dynamic>{}),
        AuthApi.instance
            .getTradingGroups(type: 'demo')
            .catchError((_) => <String, dynamic>{}),
      ]);
      for (final res in groupResponses) {
        for (final g in _extractList(res, const [
          'groups',
          'trading_groups',
          'results',
          'data',
          'items',
        ])) {
          final id = _pickScalarString(g, const ['id', 'group_id']);
          final name = _pickScalarString(g, const [
            'name',
            'group_name',
            'group',
          ]);
          final alias = _pickScalarString(g, const [
            'alias',
            'group_alias',
            'alias_name',
            'group_alias_name',
            'display_name',
            'label',
          ]);
          if (alias.isNotEmpty) {
            if (id.isNotEmpty) {
              aliasById[id] = alias;
            }
            if (name.isNotEmpty) {
              aliasByName[_normalizeGroupKey(name)] = alias;
            }
            aliasByName[_normalizeGroupKey(alias)] = alias;
          }
        }
      }
    } catch (_) {}

    void addAccount(QuotesAccountSource account) {
      final login = account.login.trim();
      if (mamInvestorLogins.contains(login) ||
          (account.category == 'Trading' && mamLogins.contains(login))) {
        return;
      }
      if (login.isEmpty ||
          login.toLowerCase() == 'pending' ||
          int.tryParse(login) == null ||
          account.category.toLowerCase() == 'demo' ||
          account.groupName.toLowerCase().contains('demo') ||
          account.groupAlias.toLowerCase().contains('demo')) {
        return;
      }
      var groupName = account.groupName;
      var groupAlias = account.groupAlias;
      if ((account.category == 'PAMM' || account.category == 'MAM') &&
          groupName.isEmpty &&
          groupAlias.isEmpty) {
        QuotesAccountSource? tradingGroup;
        for (final candidate in collected) {
          if (candidate.category == 'Trading' &&
              (candidate.groupAlias.isNotEmpty ||
                  candidate.groupName.isNotEmpty)) {
            tradingGroup = candidate;
            break;
          }
        }
        if (tradingGroup != null) {
          groupName = tradingGroup.groupName;
          groupAlias = tradingGroup.groupAlias;
        }
      }
      final resolvedAlias = _resolveGroupAlias(
        explicitAlias: groupAlias,
        groupName: groupName,
        aliasMap: aliasByName,
      );
      final normalized =
          resolvedAlias == account.groupAlias && groupName == account.groupName
          ? account
          : QuotesAccountSource(
              login: account.login,
              label: account.label,
              category: account.category,
              groupName: groupName,
              groupAlias: resolvedAlias,
            );
      final key = '${normalized.category}:$login';
      if (seen.add(key)) collected.add(normalized);
    }

    // 1. Trading & Demo accounts from API (fallback to initialAccounts)
    try {
      final response = await AuthApi.instance.getUserTradingAccounts(
        fresh: refresh,
      );
      final rows =
          List<Map<String, dynamic>>.of(
            _extractList(response, const ['accounts', 'results', 'data']),
          )..sort((a, b) {
            final aCreated = DateTime.tryParse(
              (a['created_at'] ?? '').toString(),
            );
            final bCreated = DateTime.tryParse(
              (b['created_at'] ?? '').toString(),
            );
            if (aCreated != null && bCreated != null) {
              return aCreated.compareTo(bCreated);
            }
            if (aCreated != null) return -1;
            if (bCreated != null) return 1;
            return 0;
          });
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
          'accountType',
          'account_category',
          'role',
          'type',
          'mode',
        ]).toLowerCase();
        final isInvestorAccount =
            accountType.contains('investor') || accountType == 'mam_investment';
        final isMamAccount = accountType.contains('mam');
        final isPammAccount = accountType.contains('pamm');
        if (isMamAccount) mamLogins.add(login);
        if (isInvestorAccount && !isPammAccount) {
          mamInvestorLogins.add(login);
          continue;
        }
        final groupInfo = _extractGroupInfo(row, aliasById: aliasById);
        final server = _pickString(row, const ['server', 'mt5_server']);
        final isDemo =
            row['is_demo'] == true ||
            accountType.contains('demo') ||
            groupInfo.groupName.toLowerCase().contains('demo') ||
            groupInfo.groupAlias.toLowerCase().contains('demo') ||
            server.toLowerCase().contains('demo');
        if (isDemo) continue;
        final category = isMamAccount
            ? 'MAM'
            : isPammAccount
            ? 'PAMM'
            : 'Trading';
        final label = _pickString(row, const [
          'account_name',
          'name',
          'alias',
          'account_type',
        ]);
        addAccount(
          QuotesAccountSource(
            login: login,
            label: label.isEmpty ? '$category #$login' : label,
            category: category,
            groupName: groupInfo.groupName,
            groupAlias: groupInfo.groupAlias,
          ),
        );
      }
    } catch (_) {
      for (final acc in widget.initialAccounts) {
        addAccount(acc);
      }
    }

    // Exclude MAM investor logins that may also arrive through the generic
    // trading-account list or the preloaded account list.
    try {
      final investmentsResponse = await AuthApi.instance
          .getUserMamInvestments()
          .catchError((_) => <String, dynamic>{});
      for (final row in _extractList(investmentsResponse, const [
        'investments',
        'results',
        'data',
      ])) {
        final investorLogin = _pickString(row, const [
          'investor_mt5_account_id',
          'investor_account_id',
          'trading_account_id',
          'account_id',
          'accountId',
          'mt5_account_id',
          'login',
        ]);
        if (investorLogin.isNotEmpty) {
          mamInvestorLogins.add(investorLogin);
          collected.removeWhere(
            (account) =>
                account.login == investorLogin && account.category == 'Trading',
          );
          seen.remove('Trading:$investorLogin');
        }
      }
    } catch (_) {}

    // Ensure initialAccounts are also present if API omitted any
    for (final acc in widget.initialAccounts) {
      addAccount(acc);
    }

    // 2. PAMM Manager (managed pools only)
    try {
      final managedResponse = await AuthApi.instance
          .getPammManaged()
          .catchError((_) => <String, dynamic>{});
      for (final row in _extractList(managedResponse, const [
        'pools',
        'managed',
        'accounts',
        'pamm',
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
        final groupInfo = _extractGroupInfo(row, aliasById: aliasById);
        addAccount(
          QuotesAccountSource(
            login: login,
            label: label.isEmpty ? 'PAMM #$login' : label,
            category: 'PAMM',
            groupName: groupInfo.groupName,
            groupAlias: groupInfo.groupAlias,
          ),
        );
      }
    } catch (_) {}

    // 3. PAMM investor accounts. Use the investor's own MT5 login when the
    // API provides one; the pool's pamm_mt5_account_id is the manager login
    // and must not be submitted as the client's trading account.
    try {
      final investmentsResponse = await AuthApi.instance
          .getPammInvestments()
          .catchError((_) => <String, dynamic>{});
      for (final row in _extractList(investmentsResponse, const [
        'investments',
        'results',
        'data',
      ])) {
        final login = _pickString(row, const [
          'investor_mt5_account_id',
          'investor_account_id',
          'trading_account_id',
          'investor_login',
        ]);
        if (login.isEmpty) continue;
        final label = _pickString(row, const [
          'pamm_name',
          'pool_name',
          'investor_name',
          'name',
        ]);
        final groupInfo = _extractGroupInfo(row, aliasById: aliasById);
        addAccount(
          QuotesAccountSource(
            login: login,
            label: label.isEmpty ? 'PAMM Investment #$login' : label,
            category: 'PAMM',
            groupName: groupInfo.groupName,
            groupAlias: groupInfo.groupAlias,
          ),
        );
      }
    } catch (_) {}

    // 4. MAM accounts. Investor logins are client-owned; master logins are
    // manager accounts and may not be accepted by client trading endpoints.
    try {
      final masterAccounts = await AuthApi.instance
          .getUserMamAccounts()
          .catchError((_) => <Map<String, dynamic>>[]);
      for (final row in masterAccounts) {
        final login = _pickString(row, const [
          'account_id',
          'login',
          'mt5_account_id',
          'id',
        ]);
        if (login.isNotEmpty) mamLogins.add(login);
        collected.removeWhere(
          (account) => account.login == login && account.category == 'Trading',
        );
        seen.remove('Trading:$login');
        final label = _pickString(row, const [
          'account_name',
          'name',
          'mam_name',
        ]);
        final groupInfo = _extractGroupInfo(row, aliasById: aliasById);
        addAccount(
          QuotesAccountSource(
            login: login,
            label: label.isEmpty ? 'MAM #$login' : label,
            category: 'MAM',
            groupName: groupInfo.groupName,
            groupAlias: groupInfo.groupAlias,
          ),
        );
      }
    } catch (_) {}

    if (!mounted) return;
    QuotesAccountSource? nextSelected = _selectedAccount;
    final requestedLogin = widget.initialSelectedLogin?.trim() ?? '';
    if (nextSelected != null) {
      final match = collected.where(
        (a) =>
            a.login == nextSelected!.login &&
            a.category == nextSelected.category,
      );
      if (match.isNotEmpty) {
        nextSelected = match.first;
      } else if (requestedLogin.isNotEmpty &&
          nextSelected.login == requestedLogin) {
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
      _groupAliasesByName = aliasByName;
      _accounts = collected;
      if (_selectedSourceCategory != 'All' &&
          !collected.any((a) => a.category == _selectedSourceCategory)) {
        _selectedSourceCategory = 'All';
      }
      _selectedAccount = nextSelected;
      _activeGroupAlias = nextSelected == null
          ? ''
          : _quotesGroupLabel(nextSelected);
      _accountsLoading = false;
    });

    if (accountChanged || _items.isEmpty) {
      await _loadSymbolsForSelectedAccount(force: true);
    }
  }

  List<String> get _visibleSourceCategories {
    final present = _accounts.map((a) => a.category).toSet();
    return <String>[
      'All',
      for (final category in _sourceCategories)
        if (category != 'All' && present.contains(category)) category,
    ];
  }

  List<QuotesAccountSource> get _visibleAccounts {
    if (_selectedSourceCategory == 'All') return _accounts;
    return _accounts
        .where((a) => a.category == _selectedSourceCategory)
        .toList(growable: false);
  }

  void _selectSourceCategory(String category) {
    AppHaptics.selectionClick();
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
    AppHaptics.selectionClick();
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
        _activeGroupAlias = '';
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
    _usedTradingFallbackForSymbols = false;
    _symbolsRequestAccountLogin = account.login;
    if (mounted) {
      setState(() {
        _items = const [];
        _symbolsLoading = true;
        _symbolsError = null;
        _activeGroupAlias = _quotesGroupLabel(account);
      });
    }
    _requestSymbols();
  }

  void _requestSymbols({String? overrideAccountId}) {
    if (!_flutterWs.isConnected) {
      _symbolsRequestSent = false;
      unawaited(_flutterWs.connect());
      return;
    }
    if (_symbolsRequestSent && overrideAccountId == null) return;
    final account = _selectedAccount;
    if (account == null) return;
    final targetAccountId = overrideAccountId ?? account.login;
    final requestId = _symbolsRequestId;
    final sent = _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_list_request',
      'account_id': targetAccountId,
      'request_id': requestId,
    });
    if (sent) {
      _symbolsRequestSent = true;
      _symbolsRequestAccountLogin = targetAccountId;
    }
  }

  QuotesAccountSource? _findTradingAccountForGroup(
    QuotesAccountSource managedAccount,
  ) {
    final tradingAccounts = _accounts
        .where((account) => account.category == 'Trading')
        .toList(growable: false);
    if (tradingAccounts.isEmpty) return null;

    String normalize(String value) => _normalizeGroupKey(value);
    final managedGroups = <String>{
      normalize(managedAccount.groupAlias),
      normalize(managedAccount.groupName),
    }..removeWhere((group) => group.isEmpty);
    if (managedGroups.isNotEmpty) {
      for (final account in tradingAccounts) {
        final accountGroups = <String>{
          normalize(account.groupAlias),
          normalize(account.groupName),
        }..removeWhere((group) => group.isEmpty);
        if (managedGroups.intersection(accountGroups).isNotEmpty) {
          return account;
        }
      }
      return null;
    }

    return tradingAccounts.first;
  }

  void _sendSymbolSubscription() {
    if (!_flutterWs.isConnected || _items.isEmpty) return;
    final account = _selectedAccount;
    if (account == null) return;
    final subscriptionAccountId = _usedTradingFallbackForSymbols
        ? _symbolsRequestAccountLogin
        : account.login;
    _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_subscribe',
      'account_id': subscriptionAccountId,
      'symbols': _items.map((item) => item.symbol).toList(growable: false),
    });
  }

  bool _isMarketOfflinePayload(Map<String, dynamic> payload) {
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

  void _handleWsMessage(Map<String, dynamic> message) {
    final type = (message['type'] ?? '').toString();
    if (type == 'symbols_list') {
      _applySymbolList(message);
      return;
    }
    if (type == 'symbols_list_error') {
      final responseId = (message['request_id'] as num?)?.toInt();
      if (responseId != null && responseId != _symbolsRequestId) return;
      final account = _selectedAccount;
      if (!_usedTradingFallbackForSymbols &&
          account != null &&
          (account.category == 'PAMM' || account.category == 'MAM')) {
        final tradingAccount = _findTradingAccountForGroup(account);
        if (tradingAccount != null && tradingAccount.login != account.login) {
          _usedTradingFallbackForSymbols = true;
          _symbolsRequestId++;
          _symbolsRequestSent = false;
          _requestSymbols(overrideAccountId: tradingAccount.login);
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        _symbolsLoading = false;
        _items = const [];
        _symbolsError = (message['message'] ?? 'Unable to load MT5 symbols.')
            .toString();
      });
      return;
    }
    if (type != 'symbol_quote') return;

    final symbol = (message['symbol'] ?? '').toString();
    final bid = (message['bid'] as num?)?.toDouble() ?? 0;
    final ask = (message['ask'] as num?)?.toDouble() ?? 0;
    final marketClosed = _isMarketOfflinePayload(message);
    if (symbol.isEmpty ||
        (!marketClosed && (bid <= 0 || ask <= 0)) ||
        !mounted) {
      return;
    }

    var changed = false;
    final updated = _items
        .map((item) {
          if (item.symbol != symbol) return item;
          changed = true;
          final digits = item.digits.clamp(0, 10).toInt();
          if (marketClosed) {
            return item.copyWith(time: 'OFFLINE');
          }
          final sellDirection = item.sellPrice <= 0
              ? 0
              : bid > item.sellPrice
              ? 1
              : bid < item.sellPrice
              ? -1
              : item.sellDirection;
          final buyDirection = item.buyPrice <= 0
              ? 0
              : ask > item.buyPrice
              ? 1
              : ask < item.buyPrice
              ? -1
              : item.buyDirection;
          return item.copyWith(
            sell: bid.toStringAsFixed(digits),
            buy: ask.toStringAsFixed(digits),
            sellPrice: bid,
            buyPrice: ask,
            sellDirection: sellDirection,
            buyDirection: buyDirection,
            time: 'LIVE',
          );
        })
        .toList(growable: false);

    if (changed) {
      setState(() => _items = updated);
      _syncQuotesSnapshot();
    }
  }

  void _syncQuotesSnapshot() {
    final account = _selectedAccount;
    if (account == null || _items.isEmpty) return;
    _flutterWs.recordQuotesPageSnapshot(
      accountLogin: account.login,
      entries: _items
          .map(
            (item) => CachedQuoteEntry(
              symbol: item.symbol,
              category: item.tab,
              digits: item.digits,
              accountLogin: account.login,
              groupAlias: _activeGroupAlias,
              sellPrice: item.sellPrice,
              buyPrice: item.buyPrice,
              sellDisplay: item.sell,
              buyDisplay: item.buy,
              marketClosed: item.time == 'OFFLINE',
              hasLiveQuote: item.hasLivePrices && item.time == 'LIVE',
            ),
          )
          .toList(growable: false),
    );
  }

  void _applySymbolList(Map<String, dynamic> message) {
    final responseId = (message['request_id'] as num?)?.toInt();
    if (responseId != null && responseId != _symbolsRequestId) return;
    final account = _selectedAccount;
    final responseAccount = (message['account_id'] ?? '').toString().trim();
    if (account == null ||
        (!_usedTradingFallbackForSymbols &&
            responseAccount.isNotEmpty &&
            responseAccount != account.login)) {
      return;
    }

    final rawSymbols = message['symbols'];
    final items = <_QuoteItem>[];
    final orderAccountLogin = account.login.trim().isNotEmpty
        ? account.login.trim()
        : _symbolsRequestAccountLogin;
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
        final marketClosed = _isMarketOfflinePayload(row);
        items.add(
          _QuoteItem(
            symbol: symbol,
            category: category,
            tab: tab,
            digits: (row['digits'] as num?)?.toInt() ?? 5,
            accountLogin: orderAccountLogin,
            time: marketClosed ? 'OFFLINE' : 'MT5',
          ),
        );
      }
    }

    if (!mounted) return;
    final explicitWsAlias = _pickScalarString(message, const [
      'group_alias',
      'group_alias_name',
      'trading_group_alias',
      'group_display_name',
      'alias_name',
      'alias',
    ]);
    final rawWsGroup = (message['group'] ?? '').toString().trim();
    final resolvedAlias = _resolveGroupAlias(
      explicitAlias: explicitWsAlias.isNotEmpty
          ? explicitWsAlias
          : account.groupAlias,
      groupName: rawWsGroup.isNotEmpty ? rawWsGroup : account.groupName,
    );
    var nextTabIndex = _selectedMarketTabIndex;
    if (_marketTabs[nextTabIndex] == 'Forex' &&
        items.isNotEmpty &&
        items.every((item) => item.tab != 'Forex')) {
      nextTabIndex = _marketTabs.indexOf('All');
    }
    setState(() {
      _activeGroupAlias = resolvedAlias.isNotEmpty
          ? resolvedAlias
          : rawWsGroup.isNotEmpty
          ? rawWsGroup
          : _quotesGroupLabel(account);
      _items = items;
      _selectedMarketTabIndex = nextTabIndex;
      _symbolsLoading = false;
      _symbolsError = items.isEmpty
          ? 'No tradable symbols were returned for login #${account.login}.'
          : null;
    });
    _syncQuotesSnapshot();
    if (items.isNotEmpty) {
      unawaited(_seedDefaultFavoritesIfNeeded(items));
    }
    _sendSymbolSubscription();
  }

  List<_QuoteItem> get _filteredItems {
    final tabName = _marketTabs[_selectedMarketTabIndex];
    final query = _searchQuery.trim().toLowerCase();
    return _items
        .where((item) {
          if (tabName == 'Favorites') {
            if (!_favoriteSymbols.contains(item.symbol.toUpperCase())) {
              return false;
            }
          } else if (tabName != 'All' && item.tab != tabName) {
            return false;
          }
          if (query.isNotEmpty && !item.symbol.toLowerCase().contains(query)) {
            return false;
          }
          return true;
        })
        .toList(growable: false);
  }

  int _favoriteCountInLoadedItems() {
    if (_items.isEmpty || _favoriteSymbols.isEmpty) return 0;
    return _items
        .where((item) => _favoriteSymbols.contains(item.symbol.toUpperCase()))
        .length;
  }

  @override
  Widget build(BuildContext context) {
    final metrics = _QuotesLayoutMetrics.of(context);
    final compact = metrics.compact;
    final visibleAccounts = _visibleAccounts;
    final filtered = _filteredItems;
    final bottomPadding = 120.0 + MediaQuery.paddingOf(context).bottom;
    final horizontalPad = metrics.pageHorizontalPad;

    return RefreshIndicator(
      onRefresh: () async {
        if (widget.onRefreshAccounts != null) {
          await widget.onRefreshAccounts!();
        }
        await _loadAllAccounts(refresh: true);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(horizontalPad, 12, horizontalPad, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: _flutterWs.connectionState,
                    builder: (context, connected, _) => _QuotesHeaderCard(
                      selectedAccount: _selectedAccount,
                      activeGroupAlias: _activeGroupAlias,
                      isConnected: connected,
                      symbolCount: _items.length,
                      compact: compact,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _SourceCategoryStrip(
                    categories: _visibleSourceCategories,
                    accounts: _accounts,
                    selectedCategory: _selectedSourceCategory,
                    onSelect: _selectSourceCategory,
                  ),
                  const SizedBox(height: 10),
                  _AccountSelectorStrip(
                    accounts: visibleAccounts,
                    selectedAccount: _selectedAccount,
                    selectedGroupLabel: _activeGroupAlias,
                    selectedCategory: _selectedSourceCategory,
                    loading: _accountsLoading && _accounts.isEmpty,
                    onSelect: _selectAccount,
                  ),
                  const SizedBox(height: 12),
                  _QuotesSearchBar(
                    controller: _searchController,
                    query: _searchQuery,
                    resultCount: _symbolsLoading ? null : filtered.length,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    onClear: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
                  const SizedBox(height: 12),
                  _MarketCategoryStrip(
                    tabs: _marketTabs,
                    selectedIndex: _selectedMarketTabIndex,
                    favoritesCount: _favoriteCountInLoadedItems(),
                    compact: compact,
                    onSelect: (index) {
                      AppHaptics.selectionClick();
                      setState(() => _selectedMarketTabIndex = index);
                    },
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
          if (_symbolsLoading)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                0,
                horizontalPad,
                bottomPadding,
              ),
              sliver: SliverToBoxAdapter(
                child: _QuotesSkeletonList(compact: compact),
              ),
            )
          else if (_selectedAccount == null && !_accountsLoading)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                4,
                horizontalPad,
                bottomPadding,
              ),
              sliver: SliverToBoxAdapter(
                child: _QuotesNoAccountState(
                  message: _symbolsError ?? 'No Trading, Demo, PAMM, or MAM account logins were found.',
                  onRetry: () => _loadAllAccounts(refresh: true),
                ),
              ),
            )
          else if (_symbolsError != null && filtered.isEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                4,
                horizontalPad,
                bottomPadding,
              ),
              sliver: SliverToBoxAdapter(
                child: AppErrorState(
                  message: _symbolsError,
                  onRetry: () => _loadSymbolsForSelectedAccount(force: true),
                ),
              ),
            )
          else if (filtered.isEmpty)
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                4,
                horizontalPad,
                bottomPadding,
              ),
              sliver: SliverToBoxAdapter(
                child: _QuotesEmptyState(
                  isFavoritesTab:
                      _marketTabs[_selectedMarketTabIndex] == 'Favorites',
                  hasSearchQuery: _searchQuery.trim().isNotEmpty,
                  searchQuery: _searchQuery.trim(),
                  categoryName: _marketTabs[_selectedMarketTabIndex],
                  onClearSearch: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                  onShowAllSymbols: () {
                    AppHaptics.selectionClick();
                    setState(() {
                      _selectedMarketTabIndex = _marketTabs.indexOf('All');
                    });
                  },
                ),
              ),
            )
          else ...[
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPad),
              sliver: SliverToBoxAdapter(
                child: _QuotesTableHeader(compact: compact),
              ),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(
                horizontalPad,
                0,
                horizontalPad,
                bottomPadding,
              ),
              sliver: ValueListenableBuilder<bool>(
                valueListenable: _flutterWs.connectionState,
                builder: (context, isFeedConnected, _) => SliverList.builder(
                  itemCount: filtered.length,
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final isFav = _favoriteSymbols.contains(
                      item.symbol.toUpperCase(),
                    );
                    final canTrade =
                        item.hasLivePrices &&
                        item.accountLogin.isNotEmpty &&
                        widget.onOpenTrade != null;
                    final isLast = index == filtered.length - 1;
                    return _QuoteRow(
                      item: item,
                      isFavorite: isFav,
                      isFeedConnected: isFeedConnected,
                      isLast: isLast,
                      compact: compact,
                      canTrade: canTrade,
                      onLongPress: () => _showQuoteActionsSheet(
                        context,
                        item: item,
                        isFavorite: isFav,
                        canTrade: canTrade,
                        onToggleFavorite: () => _toggleFavorite(item.symbol),
                        onTrade: canTrade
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
                        onPendingTrade:
                            item.hasLivePrices &&
                                item.accountLogin.isNotEmpty &&
                                widget.onOpenPendingTrade != null
                            ? () => widget.onOpenPendingTrade!(
                                symbol: item.symbol,
                                sellPrice: item.sellPrice,
                                buyPrice: item.buyPrice,
                                sellDisplay: item.sell,
                                buyDisplay: item.buy,
                                digits: item.digits,
                                accountLogin: item.accountLogin,
                              )
                            : null,
                      ),
                      onTap: canTrade
                          ? () {
                              AppHaptics.selectionClick();
                              widget.onOpenTrade!(
                                symbol: item.symbol,
                                sellPrice: item.sellPrice,
                                buyPrice: item.buyPrice,
                                sellDisplay: item.sell,
                                buyDisplay: item.buy,
                                digits: item.digits,
                                accountLogin: item.accountLogin,
                              );
                            }
                          : () => _toggleFavorite(item.symbol),
                    );
                  },
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

Color _accountCategoryAccent(String category) => switch (category) {
  'Trading' => const Color(0xFF1D5AFF),
  'Demo' => const Color(0xFF0EA5E9),
  'PAMM' => const Color(0xFFD8A82E),
  'MAM' => const Color(0xFF10B981),
  _ => const Color(0xFF64748B),
};

IconData _accountCategoryIcon(String category) => switch (category) {
  'Trading' => LucideIcons.briefcaseBusiness,
  'Demo' => LucideIcons.flaskConical,
  'PAMM' => LucideIcons.users,
  'MAM' => LucideIcons.layers,
  _ => LucideIcons.layoutGrid,
};

({IconData icon, Color color}) _marketTabVisual(String tab) => switch (tab) {
  'Favorites' => (icon: Icons.star_rounded, color: const Color(0xFFFBBF24)),
  'Metals' => (icon: LucideIcons.coins, color: const Color(0xFFFBBF24)),
  'Energy' => (icon: Icons.water_drop_rounded, color: const Color(0xFF38BDF8)),
  'Forex' => (icon: Icons.bar_chart_rounded, color: const Color(0xFF60A5FA)),
  'Index' => (icon: LucideIcons.trendingUp, color: const Color(0xFF38BDF8)),
  'Cryptos' => (
    icon: Icons.currency_bitcoin_rounded,
    color: const Color(0xFFFBBF24),
  ),
  'Other' => (icon: Icons.more_horiz_rounded, color: const Color(0xFF60A5FA)),
  _ => (icon: LucideIcons.layoutGrid, color: const Color(0xFFCBD5E1)),
};

class _QuotesHeaderCard extends StatelessWidget {
  const _QuotesHeaderCard({
    required this.selectedAccount,
    required this.activeGroupAlias,
    required this.isConnected,
    required this.symbolCount,
    required this.compact,
  });

  final QuotesAccountSource? selectedAccount;
  final String activeGroupAlias;
  final bool isConnected;
  final int symbolCount;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final statusColor = isConnected
        ? const Color(0xFF10B981)
        : const Color(0xFFD8A82E);
    final subtitle = selectedAccount == null
        ? 'Select Trading, Demo, PAMM, or MAM login'
        : '${selectedAccount!.category} #${selectedAccount!.login}'
              '${activeGroupAlias.isEmpty ? '' : ' · $activeGroupAlias'}';

    return Container(
      padding: EdgeInsets.all(compact ? 12 : 14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark
              ? const Color(0xFF263750)
              : scheme.outlineVariant.withValues(alpha: 0.75),
        ),
        boxShadow: [
          BoxShadow(
            color: (isDark ? Colors.black : const Color(0xFF10264B)).withValues(
              alpha: isDark ? 0.24 : 0.05,
            ),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: compact ? 40 : 44,
            height: compact ? 40 : 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF10264B), Color(0xFF174A8B)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(13),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF174A8B).withValues(alpha: 0.28),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Icon(
              LucideIcons.candlestickChart,
              color: Colors.white,
              size: compact ? 19 : 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Market Quotes',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: compact ? 17 : 19,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: isDark ? 0.18 : 0.11),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isConnected ? 'LIVE FEED' : 'SYNCING',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: isConnected
                            ? (isDark
                                  ? const Color(0xFF4ADE80)
                                  : const Color(0xFF15803D))
                            : (isDark
                                  ? const Color(0xFFFFD98A)
                                  : const Color(0xFF956300)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              Text(
                symbolCount > 0
                    ? '$symbolCount SYMBOLS'
                    : (activeGroupAlias.isNotEmpty
                          ? activeGroupAlias.toUpperCase()
                          : 'QUOTES'),
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SourceCategoryStrip extends StatelessWidget {
  const _SourceCategoryStrip({
    required this.categories,
    required this.accounts,
    required this.selectedCategory,
    required this.onSelect,
  });

  final List<String> categories;
  final List<QuotesAccountSource> accounts;
  final String selectedCategory;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: categories
            .map((cat) {
              final active = selectedCategory == cat;
              final count = cat == 'All'
                  ? accounts.length
                  : accounts.where((a) => a.category == cat).length;
              final activeBg = isDark
                  ? const Color(0xFF2563EB)
                  : const Color(0xFF174A8B);
              return Padding(
                padding: const EdgeInsets.only(right: 7),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onSelect(cat),
                    borderRadius: BorderRadius.circular(11),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? activeBg
                            : (isDark ? const Color(0xFF121E32) : Colors.white),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: active
                              ? activeBg
                              : scheme.outlineVariant.withValues(alpha: 0.65),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _accountCategoryIcon(cat),
                            size: 13,
                            color: active
                                ? Colors.white
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            cat,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: active ? Colors.white : scheme.onSurface,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5.5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: active
                                  ? Colors.white.withValues(alpha: 0.20)
                                  : scheme.surfaceContainerHighest.withValues(
                                      alpha: isDark ? 0.55 : 0.9,
                                    ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                                color: active
                                    ? Colors.white
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            })
            .toList(growable: false),
      ),
    );
  }
}

class _AccountSelectorStrip extends StatelessWidget {
  const _AccountSelectorStrip({
    required this.accounts,
    required this.selectedAccount,
    this.selectedGroupLabel = '',
    required this.selectedCategory,
    required this.loading,
    required this.onSelect,
  });

  final List<QuotesAccountSource> accounts;
  final QuotesAccountSource? selectedAccount;
  final String? selectedGroupLabel;
  final String selectedCategory;
  final bool loading;
  final ValueChanged<QuotesAccountSource> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;

    if (loading) {
      return AppSkeletonizer(
        enabled: true,
        child: SizedBox(
          height: 68,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: 3,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, _) => Container(
              width: 156,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(13),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'TRADING',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10),
                  ),
                  SizedBox(height: 4),
                  Text(
                    '#800012 · Std',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (accounts.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF121E32) : Colors.white,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Row(
          children: [
            Icon(LucideIcons.info, size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'No $selectedCategory account logins available.',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: 68,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: accounts.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final account = accounts[index];
          final selected =
              selectedAccount?.login == account.login &&
              selectedAccount?.category == account.category;
          final accent = _accountCategoryAccent(account.category);
          final groupLabel = selectedGroupLabel?.trim() ?? '';
          final subtitle = selected && groupLabel.isNotEmpty
              ? groupLabel
              : _quotesGroupLabel(account);

          return Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => onSelect(account),
              borderRadius: BorderRadius.circular(13),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                constraints: const BoxConstraints(minWidth: 148, maxWidth: 240),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? accent.withValues(alpha: isDark ? 0.18 : 0.09)
                      : scheme.surface,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: selected
                        ? accent
                        : scheme.outlineVariant.withValues(alpha: 0.65),
                    width: selected ? 1.4 : 1.0,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            account.category.toUpperCase(),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.35,
                              color: accent,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '#${account.login}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.inter(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (selected) ...[
                          const SizedBox(width: 5),
                          Icon(
                            LucideIcons.checkCircle2,
                            size: 13,
                            color: accent,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant,
                      ),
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
}

class _QuotesSearchBar extends StatelessWidget {
  const _QuotesSearchBar({
    required this.controller,
    required this.query,
    required this.resultCount,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final String query;
  final int? resultCount;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;

    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      style: TextStyle(
        fontSize: 13.5,
        fontWeight: FontWeight.w500,
        color: scheme.onSurface,
      ),
      decoration: InputDecoration(
        hintText: 'Search symbol (e.g. EURUSD, XAUUSD)...',
        hintStyle: TextStyle(
          fontSize: 13,
          color: scheme.onSurfaceVariant.withValues(alpha: 0.78),
        ),
        prefixIcon: Icon(
          LucideIcons.search,
          size: 17,
          color: scheme.onSurfaceVariant,
        ),
        suffixIcon: query.isNotEmpty
            ? IconButton(
                tooltip: 'Clear search',
                icon: const Icon(LucideIcons.x, size: 16),
                onPressed: onClear,
              )
            : (resultCount != null
                  ? Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: UnconstrainedBox(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1F304D)
                                : const Color(0xFFEEF3FA),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '$resultCount',
                            style: GoogleFonts.inter(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    )
                  : null),
        isDense: true,
        filled: true,
        fillColor: scheme.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.75),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF174A8B),
            width: 1.5,
          ),
        ),
      ),
    );
  }
}

class _QuotesLayoutMetrics {
  const _QuotesLayoutMetrics({
    required this.compact,
    required this.pageHorizontalPad,
    required this.rowHorizontalPad,
    required this.priceWidth,
    required this.priceGap,
    required this.chevronGap,
    required this.chevronWidth,
  });

  factory _QuotesLayoutMetrics.of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 380;
    return _QuotesLayoutMetrics(
      compact: compact,
      pageHorizontalPad: compact ? 10.0 : 12.0,
      rowHorizontalPad: 6.0,
      priceWidth: compact ? 62.0 : 68.0,
      priceGap: 6.0,
      chevronGap: 4.0,
      chevronWidth: 16.0,
    );
  }

  final bool compact;
  final double pageHorizontalPad;
  final double rowHorizontalPad;
  final double priceWidth;
  final double priceGap;
  final double chevronGap;
  final double chevronWidth;
}

class _MarketCategoryStrip extends StatelessWidget {
  const _MarketCategoryStrip({
    required this.tabs,
    required this.selectedIndex,
    required this.favoritesCount,
    required this.compact,
    required this.onSelect,
  });

  final List<String> tabs;
  final int selectedIndex;
  final int favoritesCount;
  final bool compact;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final pillHeight = compact ? 34.0 : 36.0;
    final gap = compact ? 6.0 : 8.0;

    Widget buildPill(int index, {bool expand = false}) {
      final label = tabs[index];
      final active = selectedIndex == index;
      final visual = _marketTabVisual(label);
      final inactiveBg = isDark ? const Color(0xFF101B30) : Colors.white;
      final inactiveBorder = isDark
          ? const Color(0xFF233452)
          : scheme.outlineVariant.withValues(alpha: 0.8);
      const activeTextColor = Color(0xFF0F172A);

      final pill = Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => onSelect(index),
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: pillHeight,
            padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 11),
            decoration: BoxDecoration(
              gradient: active
                  ? const LinearGradient(
                      colors: [Color(0xFFFFD43B), Color(0xFFF59E0B)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: active ? null : inactiveBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? const Color(0xFFF59E0B) : inactiveBorder,
                width: 1.0,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: const Color(0xFFF59E0B)
                            .withValues(alpha: isDark ? 0.36 : 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (label == 'Metals')
                    _GoldBarsGlyph(
                      color: active ? activeTextColor : visual.color,
                      size: compact ? 13 : 14,
                    )
                  else
                    Icon(
                      visual.icon,
                      size: compact ? 13 : 14,
                      color: active ? activeTextColor : visual.color,
                    ),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    maxLines: 1,
                    softWrap: false,
                    style: GoogleFonts.inter(
                      fontSize: compact ? 11.5 : 12,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                      color: active ? activeTextColor : scheme.onSurface,
                    ),
                  ),
                  if (label == 'Favorites' && favoritesCount > 0) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4.5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: active
                            ? Colors.black.withValues(alpha: 0.14)
                            : const Color(0xFFFBBF24).withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Text(
                        '$favoritesCount',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: active
                              ? activeTextColor
                              : (isDark
                                    ? const Color(0xFFFDE68A)
                                    : const Color(0xFF956300)),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );

      if (!expand) return pill;
      final flex = switch (label) {
        'Favorites' => 29,
        'Metals' => 24,
        'Energy' => 24,
        'Forex' => 23,
        _ => 24,
      };
      return Expanded(flex: flex, child: pill);
    }

    if (tabs.length < 8) {
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: List.generate(tabs.length, (i) => buildPill(i)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            buildPill(0, expand: true),
            SizedBox(width: gap),
            buildPill(1, expand: true),
            SizedBox(width: gap),
            buildPill(2, expand: true),
            SizedBox(width: gap),
            buildPill(3, expand: true),
          ],
        ),
        SizedBox(height: gap),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              buildPill(4),
              SizedBox(width: gap),
              buildPill(5),
              SizedBox(width: gap),
              buildPill(6),
              SizedBox(width: gap),
              buildPill(7),
            ],
          ),
        ),
      ],
    );
  }
}

class _GoldBarsGlyph extends StatelessWidget {
  const _GoldBarsGlyph({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(size, size),
      painter: _GoldBarsPainter(color),
    );
  }
}

class _GoldBarsPainter extends CustomPainter {
  const _GoldBarsPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final w = size.width;
    final h = size.height;

    void drawIngot(double cx, double bottom, double bw, double bh) {
      final path = Path()
        ..moveTo(cx - bw * 0.38, bottom - bh)
        ..lineTo(cx + bw * 0.38, bottom - bh)
        ..lineTo(cx + bw * 0.50, bottom)
        ..lineTo(cx - bw * 0.50, bottom)
        ..close();
      canvas.drawPath(path, paint);
    }

    drawIngot(w * 0.50, h * 0.45, w * 0.46, h * 0.30);
    drawIngot(w * 0.27, h * 0.85, w * 0.46, h * 0.30);
    drawIngot(w * 0.73, h * 0.85, w * 0.46, h * 0.30);
  }

  @override
  bool shouldRepaint(covariant _GoldBarsPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _QuotesTableHeader extends StatelessWidget {
  const _QuotesTableHeader({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final metrics = _QuotesLayoutMetrics.of(context);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: metrics.rowHorizontalPad,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                colors: [Color(0xFF12213C), Color(0xFF0D182D)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              )
            : null,
        color: isDark ? null : const Color(0xFFEEF3FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? const Color(0xFF233554)
              : scheme.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Product / Change',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.inter(
                fontSize: compact ? 11.5 : 12.5,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? const Color(0xFFE2E8F0)
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: metrics.priceWidth,
            child: Text(
              'Sell',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: compact ? 11.5 : 12.5,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
          SizedBox(width: metrics.priceGap),
          SizedBox(
            width: metrics.priceWidth,
            child: Text(
              'Buy',
              textAlign: TextAlign.center,
              style: GoogleFonts.inter(
                fontSize: compact ? 11.5 : 12.5,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
          SizedBox(width: metrics.chevronGap + metrics.chevronWidth),
        ],
      ),
    );
  }
}

Future<void> _showQuoteActionsSheet(
  BuildContext context, {
  required _QuoteItem item,
  required bool isFavorite,
  required bool canTrade,
  required VoidCallback onToggleFavorite,
  VoidCallback? onTrade,
  VoidCallback? onPendingTrade,
}) async {
  AppHaptics.selectionClick();
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  _InstrumentFlagBadge(symbol: item.symbol, tab: item.tab),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.symbol,
                          style: GoogleFonts.inter(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                        Text(
                          '${item.tab} · Sell ${item.sell} / Buy ${item.buy}',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                leading: Icon(
                  isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: const Color(0xFFFBBF24),
                ),
                title: Text(
                  isFavorite ? 'Remove from Favorites' : 'Add to Favorites',
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  onToggleFavorite();
                },
              ),
              if (canTrade && onTrade != null)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: Icon(
                    LucideIcons.candlestickChart,
                    color: scheme.primary,
                  ),
                  title: Text('Quick Trade ${item.symbol}'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onTrade();
                  },
                ),
              if (item.hasLivePrices && onPendingTrade != null)
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  leading: Icon(LucideIcons.clock, color: scheme.primary),
                  title: Text('Place Pending Order (${item.symbol})'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    onPendingTrade();
                  },
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _QuoteRow extends StatelessWidget {
  const _QuoteRow({
    required this.item,
    required this.isFavorite,
    required this.isFeedConnected,
    required this.isLast,
    required this.compact,
    required this.canTrade,
    required this.onLongPress,
    this.onTap,
  });

  final _QuoteItem item;
  final bool isFavorite;
  final bool isFeedConnected;
  final bool isLast;
  final bool compact;
  final bool canTrade;
  final VoidCallback onLongPress;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final metrics = _QuotesLayoutMetrics.of(context);
    final isOnlineLive =
        isFeedConnected && item.time == 'LIVE' && item.hasLivePrices;
    final dividerColor = isDark
        ? const Color(0xFF1A2842)
        : scheme.outlineVariant.withValues(alpha: 0.45);

    return Semantics(
      button: canTrade,
      label: '${item.symbol}, sell ${item.sell}, buy ${item.buy}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: metrics.rowHorizontalPad,
              vertical: compact ? 11 : 13,
            ),
            decoration: BoxDecoration(
              border: isLast
                  ? null
                  : Border(
                      bottom: BorderSide(color: dividerColor, width: 0.75),
                    ),
            ),
            child: Row(
              children: [
                _InstrumentFlagBadge(
                  symbol: item.symbol,
                  tab: item.tab,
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
                            item.symbol,
                            maxLines: 1,
                            softWrap: false,
                            style: GoogleFonts.inter(
                              fontSize: compact ? 13 : 13.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: scheme.onSurface,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            width: 4.5,
                            height: 4.5,
                            decoration: BoxDecoration(
                              color: isOnlineLive
                                  ? const Color(0xFF22C55E)
                                  : (isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B)),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            isOnlineLive ? 'LIVE' : 'Offline',
                            style: GoogleFonts.inter(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: isOnlineLive
                                  ? const Color(0xFF22C55E)
                                  : (isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B)),
                            ),
                          ),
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
                const SizedBox(width: 6),
                _PriceTile(
                  price: item.sell,
                  direction: item.sellDirection,
                  width: metrics.priceWidth,
                  compact: compact,
                ),
                SizedBox(width: metrics.priceGap),
                _PriceTile(
                  price: item.buy,
                  direction: item.buyDirection,
                  width: metrics.priceWidth,
                  compact: compact,
                ),
                SizedBox(width: metrics.chevronGap),
                SizedBox(
                  width: metrics.chevronWidth,
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : scheme.onSurfaceVariant,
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

class _PriceTile extends StatelessWidget {
  const _PriceTile({
    required this.price,
    required this.direction,
    required this.width,
    required this.compact,
  });

  final String price;
  final int direction;
  final double width;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;

    final Color bgColor;
    final Color textColor;

    if (direction > 0) {
      bgColor = isDark ? const Color(0xFF0A2E2B) : const Color(0xFFDCFCE7);
      textColor = isDark ? const Color(0xFF10B981) : const Color(0xFF15803D);
    } else if (direction < 0) {
      bgColor = isDark ? const Color(0xFF2D1220) : const Color(0xFFFEE2E2);
      textColor = isDark ? const Color(0xFFF43F5E) : const Color(0xFFDC2626);
    } else {
      bgColor = isDark ? const Color(0xFF182238) : const Color(0xFFF1F5F9);
      textColor = isDark ? const Color(0xFFF1F5F9) : scheme.onSurface;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: width,
      height: compact ? 30 : 32,
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          price,
          maxLines: 1,
          textAlign: TextAlign.center,
          style: GoogleFonts.inter(
            fontSize: compact ? 11.5 : 12.5,
            fontWeight: FontWeight.w700,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: textColor,
          ),
        ),
      ),
    );
  }
}

class _InstrumentFlagBadge extends StatelessWidget {
  const _InstrumentFlagBadge({
    required this.symbol,
    required this.tab,
    this.compact = false,
  });

  final String symbol;
  final String tab;
  final bool compact;

  static const Set<String> _knownCurrencies = <String>{
    'USD',
    'EUR',
    'GBP',
    'JPY',
    'AUD',
    'NZD',
    'CAD',
    'CHF',
    'SGD',
    'HKD',
    'CNH',
    'CNY',
    'NOK',
    'SEK',
    'TRY',
    'ZAR',
    'MXN',
  };

  (String, String)? _extractPairCodes() {
    final cleaned = symbol
        .toUpperCase()
        .replaceAll(RegExp(r'\.[A-Z0-9]+$'), '')
        .replaceAll(RegExp(r'[^A-Z]'), '');
    if (cleaned.length >= 6) {
      final base = cleaned.substring(0, 3);
      final quote = cleaned.substring(3, 6);
      if (_knownCurrencies.contains(base) || _knownCurrencies.contains(quote)) {
        return (base, quote);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final totalWidth = compact ? 31.0 : 34.0;
    final totalHeight = compact ? 22.0 : 24.0;
    final flagW = compact ? 18.0 : 20.0;
    final flagH = compact ? 13.5 : 15.0;
    final pair = _extractPairCodes();

    if (pair != null) {
      final outline = isDark ? const Color(0xFF0B1424) : Colors.white;
      return SizedBox(
        width: totalWidth,
        height: totalHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: _CurrencyFlagTile(
                currency: pair.$1,
                width: flagW,
                height: flagH,
                outlineColor: outline,
              ),
            ),
            Positioned(
              left: compact ? 11.0 : 12.5,
              top: compact ? 6.5 : 7.0,
              child: _CurrencyFlagTile(
                currency: pair.$2,
                width: flagW,
                height: flagH,
                outlineColor: outline,
              ),
            ),
          ],
        ),
      );
    }

    final visual = _marketTabVisual(tab);
    return Container(
      width: totalWidth,
      height: totalHeight,
      decoration: BoxDecoration(
        color: visual.color.withValues(alpha: isDark ? 0.18 : 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: visual.color.withValues(alpha: 0.30)),
      ),
      child: Center(
        child: Icon(visual.icon, size: compact ? 15 : 17, color: visual.color),
      ),
    );
  }
}

class _CurrencyFlagTile extends StatelessWidget {
  const _CurrencyFlagTile({
    required this.currency,
    required this.width,
    required this.height,
    required this.outlineColor,
  });

  final String currency;
  final double width;
  final double height;
  final Color outlineColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4.5),
        border: Border.all(color: outlineColor, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3.5),
        child: CustomPaint(painter: _CurrencyFlagPainter(currency)),
      ),
    );
  }
}

class _CurrencyFlagPainter extends CustomPainter {
  const _CurrencyFlagPainter(this.currency);

  final String currency;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final p = Paint();

    switch (currency) {
      case 'USD':
        p.color = Colors.white;
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        p.color = const Color(0xFFB91C1C);
        for (var i = 0; i < 7; i += 2) {
          canvas.drawRect(Rect.fromLTWH(0, i * (h / 7), w, h / 7), p);
        }
        p.color = const Color(0xFF1E3A8A);
        canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.48, h * 0.54), p);
        break;
      case 'EUR':
        p.color = const Color(0xFF003399);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        p.color = const Color(0xFFFFCC00);
        final cx = w * 0.5;
        final cy = h * 0.5;
        final r = math.min(w, h) * 0.30;
        for (var i = 0; i < 8; i++) {
          final a = (i * math.pi * 2) / 8;
          canvas.drawCircle(
            Offset(cx + r * math.cos(a), cy + r * math.sin(a)),
            0.9,
            p,
          );
        }
        break;
      case 'GBP':
        p.color = const Color(0xFF012169);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        p
          ..color = Colors.white
          ..strokeWidth = 2.6;
        canvas.drawLine(Offset.zero, Offset(w, h), p);
        canvas.drawLine(Offset(0, h), Offset(w, 0), p);
        p
          ..color = const Color(0xFFC8102E)
          ..strokeWidth = 1.2;
        canvas.drawLine(Offset.zero, Offset(w, h), p);
        canvas.drawLine(Offset(0, h), Offset(w, 0), p);
        p
          ..color = Colors.white
          ..strokeWidth = 3.6;
        canvas.drawLine(Offset(w / 2, 0), Offset(w / 2, h), p);
        canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), p);
        p
          ..color = const Color(0xFFC8102E)
          ..strokeWidth = 2.0;
        canvas.drawLine(Offset(w / 2, 0), Offset(w / 2, h), p);
        canvas.drawLine(Offset(0, h / 2), Offset(w, h / 2), p);
        break;
      case 'JPY':
        p.color = Colors.white;
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        p.color = const Color(0xFFDC2626);
        canvas.drawCircle(Offset(w / 2, h / 2), h * 0.28, p);
        break;
      case 'CAD':
        p.color = Colors.white;
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        p.color = const Color(0xFFDC2626);
        canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.27, h), p);
        canvas.drawRect(Rect.fromLTWH(w * 0.73, 0, w * 0.27, h), p);
        canvas.drawCircle(Offset(w / 2, h / 2), h * 0.18, p);
        break;
      case 'CHF':
        p.color = const Color(0xFFDC2626);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        p.color = Colors.white;
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(w / 2, h / 2),
            width: w * 0.44,
            height: h * 0.20,
          ),
          p,
        );
        canvas.drawRect(
          Rect.fromCenter(
            center: Offset(w / 2, h / 2),
            width: w * 0.16,
            height: h * 0.56,
          ),
          p,
        );
        break;
      case 'AUD':
      case 'NZD':
        p.color = const Color(0xFF00247D);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        p.color = Colors.white;
        canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.46, h * 0.50), p);
        p.color = const Color(0xFFCF142B);
        canvas.drawRect(Rect.fromLTWH(w * 0.17, 0, w * 0.12, h * 0.50), p);
        canvas.drawRect(Rect.fromLTWH(0, h * 0.19, w * 0.46, h * 0.12), p);
        p.color = currency == 'NZD' ? const Color(0xFFEF4444) : Colors.white;
        canvas.drawCircle(Offset(w * 0.74, h * 0.34), 1.3, p);
        canvas.drawCircle(Offset(w * 0.68, h * 0.70), 1.3, p);
        canvas.drawCircle(Offset(w * 0.82, h * 0.60), 1.1, p);
        break;
      case 'SGD':
        p.color = const Color(0xFFEF3340);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h * 0.5), p);
        p.color = Colors.white;
        canvas.drawRect(Rect.fromLTWH(0, h * 0.5, w, h * 0.5), p);
        canvas.drawCircle(Offset(w * 0.25, h * 0.26), h * 0.15, p);
        break;
      case 'CNH':
      case 'CNY':
      case 'HKD':
        p.color = const Color(0xFFDE2910);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        p.color = currency == 'HKD' ? Colors.white : const Color(0xFFFFDE00);
        canvas.drawCircle(Offset(w * 0.28, h * 0.34), h * 0.16, p);
        break;
      default:
        p.color = const Color(0xFF1E3A8A);
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), p);
        final tp = TextPainter(
          text: TextSpan(
            text: currency.length >= 2 ? currency.substring(0, 2) : currency,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 7.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset((w - tp.width) / 2, (h - tp.height) / 2));
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _CurrencyFlagPainter oldDelegate) =>
      oldDelegate.currency != currency;
}

class _QuotesSkeletonList extends StatelessWidget {
  const _QuotesSkeletonList({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metrics = _QuotesLayoutMetrics.of(context);
    return AppSkeletonizer(
      enabled: true,
      child: Column(
        children: List.generate(6, (index) {
          return Container(
            padding: EdgeInsets.symmetric(
              horizontal: metrics.rowHorizontalPad,
              vertical: 11,
            ),
            decoration: BoxDecoration(
              border: index == 5
                  ? null
                  : Border(
                      bottom: BorderSide(
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
            ),
            child: Row(
              children: [
                Container(
                  width: compact ? 31 : 34,
                  height: compact ? 22 : 24,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                SizedBox(width: compact ? 7 : 9),
                const Expanded(
                  child: Text(
                    'EURUSD',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  width: metrics.priceWidth,
                  height: compact ? 30 : 32,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                SizedBox(width: metrics.priceGap),
                Container(
                  width: metrics.priceWidth,
                  height: compact ? 30 : 32,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                SizedBox(width: metrics.chevronGap),
                SizedBox(
                  width: metrics.chevronWidth,
                  child: const Icon(Icons.chevron_right_rounded, size: 16),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _QuotesNoAccountState extends StatelessWidget {
  const _QuotesNoAccountState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: isDark ? 0.18 : 0.10),
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.walletCards,
              size: 23,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'No Active Account Logins',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 290),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(LucideIcons.refreshCw, size: 15),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _QuotesEmptyState extends StatelessWidget {
  const _QuotesEmptyState({
    required this.isFavoritesTab,
    required this.hasSearchQuery,
    required this.searchQuery,
    required this.categoryName,
    required this.onClearSearch,
    required this.onShowAllSymbols,
  });

  final bool isFavoritesTab;
  final bool hasSearchQuery;
  final String searchQuery;
  final String categoryName;
  final VoidCallback onClearSearch;
  final VoidCallback onShowAllSymbols;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;

    final IconData icon;
    final String title;
    final String description;
    if (hasSearchQuery) {
      icon = LucideIcons.searchX;
      title = 'No symbols match "$searchQuery"';
      description =
          'Try another instrument ticker or clear your search filter.';
    } else if (isFavoritesTab) {
      icon = Icons.star_border_rounded;
      title = 'No favorite symbols yet';
      description = 'Tap the star icon next to any instrument to pin it to your watchlist.';
    } else {
      icon = LucideIcons.barChart2;
      title = 'No $categoryName symbols available';
      description =
          'This MT5 account group returned no instruments in $categoryName.';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: (isFavoritesTab ? const Color(0xFFD8A82E) : scheme.primary)
                  .withValues(alpha: isDark ? 0.18 : 0.11),
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: 23,
              color: isFavoritesTab ? const Color(0xFFD8A82E) : scheme.primary,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 290),
            child: Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (hasSearchQuery)
            OutlinedButton.icon(
              onPressed: onClearSearch,
              icon: const Icon(LucideIcons.x, size: 15),
              label: const Text('Clear search'),
            )
          else if (isFavoritesTab)
            OutlinedButton.icon(
              onPressed: onShowAllSymbols,
              icon: const Icon(LucideIcons.layoutGrid, size: 15),
              label: const Text('Browse All Symbols'),
            ),
        ],
      ),
    );
  }
}
