part of '../main.dart';

class _AppHeader extends StatelessWidget implements PreferredSizeWidget {
  const _AppHeader({
    required this.title,
    this.onBack,
    this.onSelectPage,
    this.accounts = const <BrokerAccount>[],
    this.selectedAccountLogin,
    this.onRefreshAccounts,
  });

  final String title;
  final VoidCallback? onBack;
  final ValueChanged<String>? onSelectPage;
  final List<BrokerAccount> accounts;
  final String? selectedAccountLogin;
  final VoidCallback? onRefreshAccounts;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  bool get _isPrimaryTab => onBack == null;
  bool get _usesBrandHeader => _isPrimaryTab;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppBar(
      toolbarHeight: 64,
      backgroundColor: Theme.of(context).appBarTheme.backgroundColor ??
          (isDark ? const Color(0xFF101D31) : Colors.white),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      systemOverlayStyle: isDark
          ? SystemUiOverlayStyle.light.copyWith(
              statusBarColor: const Color(0xFF101D31),
              statusBarIconBrightness: Brightness.light,
              statusBarBrightness: Brightness.dark,
            )
          : SystemUiOverlayStyle.dark.copyWith(
              statusBarColor: Colors.white,
              statusBarIconBrightness: Brightness.dark,
              statusBarBrightness: Brightness.light,
            ),
      automaticallyImplyLeading: false,
      leading: onBack != null && !_usesBrandHeader
          ? IconButton(
              onPressed: onBack,
              tooltip: 'Back',
              icon: Icon(
                LucideIcons.arrowLeft,
                color: Theme.of(context).colorScheme.onSurface,
                size: 20,
              ),
            )
          : null,
      titleSpacing: _usesBrandHeader ? 16 : 0,
      title: _usesBrandHeader
          ? _buildPrimaryBrandTitle(context)
          : _buildDetailTitle(context),
      actions: _buildPrimaryBrandActions(context),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, thickness: 0.7, color: _border),
      ),
    );
  }

  Widget _buildPrimaryBrandTitle(BuildContext context) {
    return Stack(
      alignment: Alignment.centerLeft,
      children: [
        // Keep the active tab title available to accessibility and UI tests.
        SizedBox(
          width: 0,
          height: 0,
          child: Text(
            title,
            style: const TextStyle(fontSize: 0, color: Colors.transparent),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Image.asset(
            'assets/images/vtindex_logo.png',
            height: 36,
            cacheHeight: 108,
            fit: BoxFit.contain,
            alignment: Alignment.centerLeft,
            semanticLabel: 'VTIndex',
          ),
        ),
      ],
    );
  }

  Widget _buildDetailTitle(BuildContext context) {
    return Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _headerAction({
    required BuildContext context,
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
    Color? iconColor,
    Widget? overlay,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Tooltip(
        message: tooltip,
        child: IconButton(
          onPressed: onPressed,
          visualDensity: VisualDensity.compact,
          padding: const EdgeInsets.all(8),
          constraints: const BoxConstraints.tightFor(width: 38, height: 42),
          splashRadius: 20,
          color: iconColor ?? theme.colorScheme.onSurface,
          icon: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 20),
              ?overlay,
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _buildPrimaryBrandActions(BuildContext context) {
    return [
      _headerAction(
        context: context,
        tooltip: 'Search',
        icon: LucideIcons.search,
        onPressed: () => _showSearchSheet(context),
      ),
      _headerAction(
        context: context,
        tooltip: 'Notifications',
        icon: Icons.notifications_outlined,
        onPressed: () => _showNotificationsSheet(context),
        overlay: ValueListenableBuilder<int>(
          valueListenable: AppNotificationCenter.instance.unreadCountNotifier,
          builder: (context, unread, _) {
            if (unread <= 0) return const SizedBox.shrink();
            return Positioned(
              right: -9,
              top: -9,
              child: Container(
                constraints: const BoxConstraints(minWidth: 15, minHeight: 15),
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: Theme.of(context).appBarTheme.backgroundColor ??
                        Theme.of(context).scaffoldBackgroundColor,
                    width: 1.4,
                  ),
                ),
                child: Center(
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                      height: 1,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      _headerAction(
        context: context,
        tooltip: 'Customer Support',
        icon: Icons.support_agent,
        onPressed: () => _showSupportDialog(context),
      ),
      _headerAction(
        context: context,
        tooltip: 'Log out',
        icon: LucideIcons.logOut,
        iconColor: const Color(0xFFDC5555),
        onPressed: () => _showLogoutSheet(context),
      ),
      const SizedBox(width: 7),
    ];
  }

  void _showLogoutSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      isDismissible: true,
      isScrollControlled: true,
      builder: (sheetContext) => LogoutBottomSheet(
        onConfirm: () {
          Navigator.of(sheetContext).pop();
          onSelectPage?.call('Logout');
        },
      ),
    );
  }

  void _showSearchSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isDismissible: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.54),
      builder: (_) => MarketSearchBottomSheet(
        onSelectPage: onSelectPage,
        accounts: accounts,
        selectedAccountLogin: selectedAccountLogin,
        onRefreshAccounts: onRefreshAccounts,
      ),
    );
  }

  void _showNotificationsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isDismissible: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.54),
      builder: (_) => NotificationCenterBottomSheet(onSelectPage: onSelectPage),
    );
  }

  void _showSupportDialog(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isDismissible: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.54),
      builder: (_) => CustomerSupportBottomSheet(onSelectPage: onSelectPage),
    );
  }
}

class CustomerSupportBottomSheet extends StatelessWidget {
  const CustomerSupportBottomSheet({super.key, this.onSelectPage});

  final ValueChanged<String>? onSelectPage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final border = theme.dividerColor;
    final muted = cs.onSurfaceVariant;
    const blue = Color(0xFF1658C9);
    const gold = Color(0xFFD8A82E);

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF101D31) : Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                border: Border.all(color: border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
                    blurRadius: 32,
                    offset: const Offset(0, -8),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 2),
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: muted.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 12, 14),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: blue.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(LucideIcons.headset, color: blue, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Customer Support',
                                style: TextStyle(
                                  color: cs.onSurface,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'Support tickets, desk & account assistance',
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: Icon(LucideIcons.x, color: muted, size: 19),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: border.withValues(alpha: 0.6)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                          decoration: BoxDecoration(
                            color: blue.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: blue.withValues(alpha: 0.2)),
                          ),
                          child: Row(
                            children: [
                              const Icon(LucideIcons.clock, color: blue, size: 17),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Tickets are typically answered within 2–4 hours by our specialized desk during trading hours.',
                                  style: TextStyle(
                                    color: cs.onSurface,
                                    fontSize: 11,
                                    height: 1.4,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        _SupportActionCard(
                          icon: Icons.confirmation_number_outlined,
                          iconColor: gold,
                          iconBg: gold.withValues(alpha: 0.12),
                          title: 'Submit a Ticket',
                          subtitle: 'Open a new inquiry for trading, deposit, or account issue',
                          badge: 'NEW',
                          badgeColor: gold,
                          onTap: () async {
                            Navigator.of(context).pop();
                            await showModalBottomSheet<bool>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => const _LiveTicketRequestSheet(),
                            );
                          },
                        ),
                        const SizedBox(height: 10),
                        _SupportActionCard(
                          icon: Icons.confirmation_number_outlined,
                          iconColor: blue,
                          iconBg: blue.withValues(alpha: 0.12),
                          title: 'Support Tickets',
                          subtitle: 'View, track, and manage all your existing tickets',
                          onTap: () {
                            Navigator.of(context).pop();
                            onSelectPage?.call('Tickets');
                          },
                        ),
                        const SizedBox(height: 10),
                        _SupportActionCard(
                          icon: LucideIcons.mail,
                          iconColor: isDark ? const Color(0xFF8CCBFF) : const Color(0xFF1658C9),
                          iconBg: (isDark ? const Color(0xFF8CCBFF) : const Color(0xFF1658C9)).withValues(alpha: 0.10),
                          title: 'Email Support',
                          subtitle: 'support@vtindex.com • Open in mail app',
                          trailingWidget: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Copy email address',
                                visualDensity: VisualDensity.compact,
                                constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                                padding: EdgeInsets.zero,
                                icon: Icon(LucideIcons.copy, size: 15, color: muted.withValues(alpha: 0.8)),
                                onPressed: () {
                                  Clipboard.setData(const ClipboardData(text: 'support@vtindex.com'));
                                  showAppMessage('Support email copied: support@vtindex.com');
                                },
                              ),
                              const SizedBox(width: 2),
                              Icon(
                                LucideIcons.arrowUpRight,
                                size: 16,
                                color: (isDark ? const Color(0xFF8CCBFF) : const Color(0xFF1658C9)),
                              ),
                            ],
                          ),
                          onTap: () async {
                            final uri = Uri(
                              scheme: 'mailto',
                              path: 'support@vtindex.com',
                              queryParameters: {
                                'subject': 'VT Index Support Request',
                              },
                            );
                            try {
                              final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
                              if (!launched) {
                                await Clipboard.setData(const ClipboardData(text: 'support@vtindex.com'));
                                showAppMessage('Support email copied: support@vtindex.com');
                              }
                            } catch (_) {
                              await Clipboard.setData(const ClipboardData(text: 'support@vtindex.com'));
                              showAppMessage('Support email copied: support@vtindex.com');
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Color(0xFF10B981),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Desk Active: Mon – Fri 24/5 Trading Hours',
                              style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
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

class _SupportActionCard extends StatelessWidget {
  const _SupportActionCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    this.badge,
    this.badgeColor,
    this.trailingWidget,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final String? badge;
  final Color? badgeColor;
  final Widget? trailingWidget;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final border = theme.dividerColor;
    final muted = cs.onSurfaceVariant;

    return Material(
      color: isDark ? const Color(0xFF142238) : const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border.withValues(alpha: 0.65)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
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
                            color: cs.onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (badge != null) ...[
                          const SizedBox(width: 7),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: (badgeColor ?? iconColor).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              badge!,
                              style: TextStyle(
                                color: badgeColor ?? iconColor,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(color: muted, fontSize: 10.5, height: 1.3),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (trailingWidget != null)
                trailingWidget!
              else
                Icon(LucideIcons.chevronRight, size: 16, color: muted.withValues(alpha: 0.7)),
            ],
          ),
        ),
      ),
    );
  }
}

class MarketSearchBottomSheet extends StatefulWidget {
  const MarketSearchBottomSheet({
    super.key,
    this.onSelectPage,
    this.accounts = const <BrokerAccount>[],
    this.selectedAccountLogin,
    this.onRefreshAccounts,
  });

  final ValueChanged<String>? onSelectPage;
  final List<BrokerAccount> accounts;
  final String? selectedAccountLogin;
  final VoidCallback? onRefreshAccounts;

  @override
  State<MarketSearchBottomSheet> createState() => _MarketSearchBottomSheetState();
}

class AppSearchAction {
  const AppSearchAction({required this.title, required this.subtitle, required this.keywords, required this.icon, this.page, this.action});
  final String title;
  final String subtitle;
  final String keywords;
  final IconData icon;
  final String? page;
  final String? action;
}

class _MarketSearchItem {
  const _MarketSearchItem({
    required this.symbol,
    required this.name,
    required this.category,
    this.digits = 5,
    this.sellPrice = 0,
    this.buyPrice = 0,
    this.sellDisplay = '—',
    this.buyDisplay = '—',
    this.marketClosed = false,
    this.hasLiveQuote = false,
    this.accountLogin = '',
  });

  final String symbol;
  final String name;
  final String category;
  final int digits;
  final double sellPrice;
  final double buyPrice;
  final String sellDisplay;
  final String buyDisplay;
  final bool marketClosed;
  final bool hasLiveQuote;
  final String accountLogin;

  _MarketSearchItem copyWith({
    String? symbol,
    String? name,
    String? category,
    int? digits,
    double? sellPrice,
    double? buyPrice,
    String? sellDisplay,
    String? buyDisplay,
    bool? marketClosed,
    bool? hasLiveQuote,
    String? accountLogin,
  }) {
    return _MarketSearchItem(
      symbol: symbol ?? this.symbol,
      name: name ?? this.name,
      category: category ?? this.category,
      digits: digits ?? this.digits,
      sellPrice: sellPrice ?? this.sellPrice,
      buyPrice: buyPrice ?? this.buyPrice,
      sellDisplay: sellDisplay ?? this.sellDisplay,
      buyDisplay: buyDisplay ?? this.buyDisplay,
      marketClosed: marketClosed ?? this.marketClosed,
      hasLiveQuote: hasLiveQuote ?? this.hasLiveQuote,
      accountLogin: accountLogin ?? this.accountLogin,
    );
  }
}

int _defaultDigitsForSymbol(String symbol) {
  final upper = symbol.toUpperCase();
  if (upper.contains('JPY')) return 3;
  if (upper.startsWith('XAU') ||
      upper.startsWith('XAG') ||
      upper.startsWith('BTC') ||
      upper.startsWith('ETH') ||
      upper.contains('OIL') ||
      upper.contains('NAS') ||
      upper.contains('US30')) {
    return 2;
  }
  return 5;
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

String _formatSearchQuotePrice(double price, int digits) {
  final clampedDigits = digits.clamp(0, 10).toInt();
  return price.toStringAsFixed(clampedDigits);
}

int _searchWsRequestCounter = 900000;

int _nextSearchWsRequestId() => ++_searchWsRequestCounter;

String _mapQuotesTabToSearchCategory(String tab) => switch (tab) {
  'Energy' => 'Commodities',
  'Index' => 'Indices',
  'Cryptos' => 'Crypto',
  _ => tab,
};

double _parseQuoteDouble(dynamic raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim()) ?? 0;
  return 0;
}

List<BrokerAccount> _filterLiveTradingAccounts(List<BrokerAccount> accounts) {
  return accounts
      .where(
        (account) =>
            account.login.trim().isNotEmpty &&
            !account.type.toLowerCase().contains('demo') &&
            account.accountType.toLowerCase() != 'demo' &&
            !account.groupName.toLowerCase().contains('demo'),
      )
      .toList(growable: false);
}

BrokerAccount? _pickInitialLiveAccount(
  List<BrokerAccount> accounts,
  String? preferredLogin,
) {
  if (accounts.isEmpty) return null;
  final trimmed = preferredLogin?.trim() ?? '';
  if (trimmed.isNotEmpty) {
    for (final account in accounts) {
      if (account.login == trimmed) return account;
    }
  }
  for (final account in accounts) {
    if (account.isPrimary) return account;
  }
  return accounts.first;
}

Future<List<BrokerAccount>> _fetchLiveTradingAccountsFromApi() async {
  if (!AuthApi.instance.hasToken) {
    await AuthApi.instance.restoreSession();
  }
  final response = await AuthApi.instance.getUserTradingAccounts();
  final rawAccounts = response['accounts'];
  final records = rawAccounts is List
      ? rawAccounts
            .whereType<Map>()
            .map((row) => row.cast<String, dynamic>())
            .toList(growable: false)
      : const <Map<String, dynamic>>[];
  final mapped = records
      .map(_mapBrokerAccountFromApi)
      .where((account) => account.login.isNotEmpty)
      .toList(growable: false);
  final live = _filterLiveTradingAccounts(mapped);
  if (live.isNotEmpty) return live;

  // Fallback: include PAMM / MAM accounts (matching QuotesPage sources) when
  // no standalone Live MT5 trading accounts are present.
  final fallback = <BrokerAccount>[];
  final seen = <String>{};
  void addFromRow(Map<String, dynamic> row, String labelPrefix, String type) {
    final login = (row['account_id'] ??
            row['mt5_account_id'] ??
            row['pamm_mt5_account_id'] ??
            row['investor_mt5_account_id'] ??
            row['login'] ??
            '')
        .toString()
        .trim();
    if (login.isEmpty || int.tryParse(login) == null || !seen.add(login)) {
      return;
    }
    final name =
        (row['name'] ?? row['pool_name'] ?? row['account_name'] ?? '$labelPrefix #$login')
            .toString()
            .trim();
    final groupAlias =
        (row['group_alias'] ?? row['trading_group_alias'] ?? '').toString().trim();
    final groupName = (row['group_name'] ?? '').toString().trim();
    fallback.add(
      BrokerAccount(
        name.isEmpty ? '$labelPrefix #$login' : name,
        login,
        '1:100',
        r'$0.00',
        r'$0.00',
        'Live MT5',
        groupName: groupName,
        groupAlias: groupAlias,
        accountType: type,
      ),
    );
  }

  try {
    final pammManaged = await AuthApi.instance.getPammManaged();
    final raw = pammManaged['pools'] ?? pammManaged['managed'] ?? pammManaged['data'];
    if (raw is List) {
      for (final row in raw.whereType<Map>()) {
        addFromRow(row.cast<String, dynamic>(), 'PAMM', 'PAMM');
      }
    }
  } catch (_) {}
  try {
    final mamAccounts = await AuthApi.instance.getUserMamAccounts();
    for (final row in mamAccounts) {
      addFromRow(row, 'MAM', 'MAM');
    }
  } catch (_) {}
  return fallback;
}

const Map<String, String> _knownSymbolDescriptions = <String, String>{
  'XAUUSD': 'Gold vs US Dollar',
  'XAGUSD': 'Silver vs US Dollar',
  'EURUSD': 'Euro vs US Dollar',
  'GBPUSD': 'British Pound vs USD',
  'USDJPY': 'US Dollar vs Japanese Yen',
  'EURGBP': 'Euro vs British Pound',
  'EURJPY': 'Euro vs Japanese Yen',
  'BTCUSD': 'Bitcoin vs US Dollar',
  'ETHUSD': 'Ethereum vs US Dollar',
  'NAS100': 'US Tech 100 Index',
  'USTECH': 'US Tech 100 Index',
  'US30': 'Wall Street 30 Index',
  'HK50': 'Hong Kong 50 Index',
  'USOIL': 'Crude Oil Cash (WTI)',
  'UKOIL': 'Brent Crude Oil Cash',
};

String _resolveSymbolDescription(String symbol, String rawName, String category) {
  if (rawName.isNotEmpty) return rawName;
  final upper = symbol.toUpperCase();
  final exact = _knownSymbolDescriptions[upper];
  if (exact != null) return exact;
  for (final entry in _knownSymbolDescriptions.entries) {
    if (upper.startsWith(entry.key)) return entry.value;
  }
  return category;
}

_MarketSearchItem? _mapWsSymbolRowToSearchItem(
  Map<String, dynamic> row, {
  required String accountLogin,
}) {
  final symbol = (row['symbol'] ?? '').toString().trim();
  if (symbol.isEmpty) return null;
  final rawCategory = (row['category'] ?? 'other').toString().toLowerCase();
  final symbolPath = (row['path'] ?? '').toString().toLowerCase();
  final category = switch (rawCategory) {
    'forex' => 'Forex',
    'indices' => 'Indices',
    'crypto' => 'Crypto',
    'commodities'
        when symbolPath.contains('oil') || symbolPath.contains('energy') =>
      'Commodities',
    'commodities' => 'Metals',
    _ => 'Other',
  };
  final rawName =
      (row['description'] ?? row['desc'] ?? row['name'] ?? '').toString().trim();
  final digits =
      (row['digits'] as num?)?.toInt() ?? _defaultDigitsForSymbol(symbol);
  final marketClosed = _isMarketOfflinePayload(row);
  return _MarketSearchItem(
    symbol: symbol,
    name: _resolveSymbolDescription(symbol, rawName, category),
    category: category,
    digits: digits,
    marketClosed: marketClosed,
    accountLogin: accountLogin,
  );
}

class _MarketSearchBottomSheetState extends State<MarketSearchBottomSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  final _searchController = TextEditingController();
  final FlutterAppWebSocketService _flutterWs =
      FlutterAppWebSocketService.instance;
  String _selectedCategory = 'All';
  String _query = '';

  List<BrokerAccount> _accounts = const <BrokerAccount>[];
  BrokerAccount? _selectedAccount;
  List<_MarketSearchItem> _groupMarkets = const <_MarketSearchItem>[];
  List<_MarketSearchItem> _liveFallbackMarkets = _fallbackMarkets;
  final Set<String> _attemptedFallbackLogins = <String>{};
  String _activeGroupAlias = '';
  bool _groupSymbolsLoading = false;
  int _symbolsRequestId = 0;
  bool _symbolsRequestSent = false;
  StreamSubscription<Map<String, dynamic>>? _wsMessagesSub;

  static const List<_MarketSearchItem> _fallbackMarkets = [
    _MarketSearchItem(
      symbol: 'XAUUSD',
      name: 'Gold vs US Dollar',
      category: 'Metals',
      digits: 2,
    ),
    _MarketSearchItem(
      symbol: 'EURUSD',
      name: 'Euro vs US Dollar',
      category: 'Forex',
      digits: 5,
    ),
    _MarketSearchItem(
      symbol: 'BTCUSD',
      name: 'Bitcoin vs US Dollar',
      category: 'Crypto',
      digits: 2,
    ),
    _MarketSearchItem(
      symbol: 'NAS100',
      name: 'US Tech 100 Index',
      category: 'Indices',
      digits: 2,
    ),
    _MarketSearchItem(
      symbol: 'GBPUSD',
      name: 'British Pound vs USD',
      category: 'Forex',
      digits: 5,
    ),
    _MarketSearchItem(
      symbol: 'USOIL',
      name: 'Crude Oil Cash (WTI)',
      category: 'Commodities',
      digits: 2,
    ),
    _MarketSearchItem(
      symbol: 'ETHUSD',
      name: 'Ethereum vs US Dollar',
      category: 'Crypto',
      digits: 2,
    ),
    _MarketSearchItem(
      symbol: 'USDJPY',
      name: 'US Dollar vs Japanese Yen',
      category: 'Forex',
      digits: 3,
    ),
    _MarketSearchItem(
      symbol: 'US30',
      name: 'Wall Street 30 Index',
      category: 'Indices',
      digits: 2,
    ),
    _MarketSearchItem(
      symbol: 'XAGUSD',
      name: 'Silver vs US Dollar',
      category: 'Metals',
      digits: 2,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..forward();
    final preferredLogin =
        (widget.selectedAccountLogin != null &&
            widget.selectedAccountLogin!.trim().isNotEmpty)
        ? widget.selectedAccountLogin
        : (_flutterWs.latestQuotesAccountLogin.isNotEmpty
              ? _flutterWs.latestQuotesAccountLogin
              : null);
    _accounts = _filterLiveTradingAccounts(widget.accounts);
    _selectedAccount = _pickInitialLiveAccount(_accounts, preferredLogin);
    _wsMessagesSub = _flutterWs.messages.listen(_handleWsMessage);
    _flutterWs.connectionState.addListener(_handleWsConnectionChanged);
    if (_selectedAccount != null) {
      _loadGroupSymbolsForSelectedAccount();
    } else {
      final snapshotEntries = _flutterWs.latestQuoteEntries;
      if (snapshotEntries.isNotEmpty) {
        _hydrateFromSnapshotEntries(
          snapshotEntries,
          accountLogin: _flutterWs.latestQuotesAccountLogin,
        );
      }
      unawaited(_restoreAndLoadAccounts());
    }
  }

  Future<void> _restoreAndLoadAccounts() async {
    if (!AuthApi.instance.hasToken) {
      try {
        await AuthApi.instance.restoreSession();
      } catch (_) {}
    }
    if (!mounted || !AuthApi.instance.hasToken) return;
    await _loadAccountsFromApi();
  }

  void _hydrateFromSnapshotEntries(
    List<CachedQuoteEntry> snapshotEntries, {
    required String accountLogin,
  }) {
    final snapshotItems = snapshotEntries
        .map(
          (entry) => _MarketSearchItem(
            symbol: entry.symbol,
            name: _resolveSymbolDescription(
              entry.symbol,
              '',
              _mapQuotesTabToSearchCategory(entry.category),
            ),
            category: _mapQuotesTabToSearchCategory(entry.category),
            digits: entry.digits,
            sellPrice: entry.sellPrice,
            buyPrice: entry.buyPrice,
            sellDisplay: entry.sellDisplay,
            buyDisplay: entry.buyDisplay,
            marketClosed: entry.marketClosed,
            hasLiveQuote: entry.hasLiveQuote,
            accountLogin: accountLogin,
          ),
        )
        .toList(growable: false);
    final snapshotAlias = snapshotEntries.first.groupAlias;
    setState(() {
      _groupMarkets = snapshotItems;
      if (snapshotAlias.isNotEmpty) _activeGroupAlias = snapshotAlias;
      _groupSymbolsLoading = false;
    });
  }

  @override
  void dispose() {
    _wsMessagesSub?.cancel();
    _flutterWs.connectionState.removeListener(_handleWsConnectionChanged);
    _animCtrl.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _handleWsConnectionChanged() {
    if (!mounted) return;
    if (_flutterWs.connectionState.value &&
        _selectedAccount != null &&
        !_symbolsRequestSent) {
      _requestGroupSymbols();
    }
  }

  Future<void> _loadAccountsFromApi() async {
    try {
      final live = await _fetchLiveTradingAccountsFromApi();
      if (!mounted || live.isEmpty) return;
      final preferredLogin =
          (widget.selectedAccountLogin != null &&
              widget.selectedAccountLogin!.trim().isNotEmpty)
          ? widget.selectedAccountLogin
          : (_flutterWs.latestQuotesAccountLogin.isNotEmpty
                ? _flutterWs.latestQuotesAccountLogin
                : null);
      setState(() {
        _accounts = live;
        _selectedAccount = _pickInitialLiveAccount(live, preferredLogin);
      });
      if (_selectedAccount != null) {
        _loadGroupSymbolsForSelectedAccount();
      }
    } catch (_) {}
  }

  void _selectAccount(BrokerAccount account) {
    if (_selectedAccount?.login == account.login) return;
    AppHaptics.selectionClick();
    if (_flutterWs.isConnected) {
      _flutterWs.sendJson(<String, dynamic>{'type': 'symbols_unsubscribe'});
    }
    setState(() {
      _selectedAccount = account;
    });
    _loadGroupSymbolsForSelectedAccount();
  }

  String _accountGroupLabel(BrokerAccount account) {
    if (account.groupAlias.trim().isNotEmpty) return account.groupAlias.trim();
    if (account.groupName.trim().isNotEmpty) return account.groupName.trim();
    return account.accountType;
  }

  List<_MarketSearchItem> _buildItemsFromSymbolsPayload(
    Map<String, dynamic> message,
    BrokerAccount account,
  ) {
    final existingBySymbol = <String, _MarketSearchItem>{
      for (final item in _groupMarkets)
        if (item.accountLogin == account.login)
          item.symbol.toUpperCase(): item,
    };
    final rawSymbols = message['symbols'];
    final items = <_MarketSearchItem>[];
    if (rawSymbols is List) {
      for (final raw in rawSymbols.whereType<Map>()) {
        final mapped = _mapWsSymbolRowToSearchItem(
          raw.cast<String, dynamic>(),
          accountLogin: account.login,
        );
        if (mapped == null) continue;
        final cachedQuote = _flutterWs.cachedSymbolQuote(
          mapped.symbol,
          accountId: account.login,
        );
        if (cachedQuote != null) {
          final bid = _parseQuoteDouble(cachedQuote['bid']);
          final ask = _parseQuoteDouble(cachedQuote['ask']);
          final marketClosed = _isMarketOfflinePayload(cachedQuote);
          if (bid > 0 && ask > 0) {
            items.add(
              mapped.copyWith(
                sellPrice: bid,
                buyPrice: ask,
                sellDisplay: _formatSearchQuotePrice(bid, mapped.digits),
                buyDisplay: _formatSearchQuotePrice(ask, mapped.digits),
                marketClosed: marketClosed,
                hasLiveQuote: !marketClosed,
              ),
            );
            continue;
          }
          if (marketClosed) {
            items.add(mapped.copyWith(marketClosed: true, hasLiveQuote: false));
            continue;
          }
        }
        final snapshotEntry = _flutterWs.cachedQuoteEntry(
          mapped.symbol,
          accountLogin: account.login,
        );
        if (snapshotEntry != null &&
            snapshotEntry.symbol.toUpperCase() == mapped.symbol.toUpperCase() &&
            snapshotEntry.sellPrice > 0 &&
            snapshotEntry.buyPrice > 0) {
          items.add(
            mapped.copyWith(
              sellPrice: snapshotEntry.sellPrice,
              buyPrice: snapshotEntry.buyPrice,
              sellDisplay: snapshotEntry.sellDisplay,
              buyDisplay: snapshotEntry.buyDisplay,
              marketClosed: snapshotEntry.marketClosed,
              hasLiveQuote: snapshotEntry.hasLiveQuote,
            ),
          );
          continue;
        }
        final existing = existingBySymbol[mapped.symbol.toUpperCase()];
        if (existing != null &&
            existing.sellPrice > 0 &&
            existing.buyPrice > 0) {
          items.add(
            mapped.copyWith(
              sellPrice: existing.sellPrice,
              buyPrice: existing.buyPrice,
              sellDisplay: existing.sellDisplay,
              buyDisplay: existing.buyDisplay,
              marketClosed: existing.marketClosed,
              hasLiveQuote: existing.hasLiveQuote,
            ),
          );
          continue;
        }
        items.add(mapped);
      }
    }
    return items;
  }

  void _loadGroupSymbolsForSelectedAccount() {
    final account = _selectedAccount;
    if (account == null) return;
    _symbolsRequestId = _nextSearchWsRequestId();
    _symbolsRequestSent = false;

    final cachedList =
        _flutterWs.cachedSymbolsList(accountId: account.login) ??
        (_accounts.length == 1 ? _flutterWs.cachedSymbolsList() : null);
    if (cachedList != null) {
      final cachedItems = _buildItemsFromSymbolsPayload(cachedList, account);
      final rawAlias =
          (cachedList['group_alias'] ??
                  cachedList['trading_group_alias'] ??
                  cachedList['group_display_name'] ??
                  cachedList['group'] ??
                  '')
              .toString()
              .trim();
      setState(() {
        _groupMarkets = cachedItems;
        _activeGroupAlias = rawAlias.isNotEmpty
            ? rawAlias
            : _accountGroupLabel(account);
        _groupSymbolsLoading = cachedItems.isEmpty;
      });
      if (cachedItems.isNotEmpty && _flutterWs.isConnected) {
        _sendGroupSymbolSubscription();
      }
    } else {
      final snapshotEntries = _flutterWs.cachedQuoteEntriesForAccount(
        account.login,
      );
      if (snapshotEntries.isNotEmpty) {
        final snapshotItems = snapshotEntries
            .map(
              (entry) => _MarketSearchItem(
                symbol: entry.symbol,
                name: _resolveSymbolDescription(
                  entry.symbol,
                  '',
                  _mapQuotesTabToSearchCategory(entry.category),
                ),
                category: _mapQuotesTabToSearchCategory(entry.category),
                digits: entry.digits,
                sellPrice: entry.sellPrice,
                buyPrice: entry.buyPrice,
                sellDisplay: entry.sellDisplay,
                buyDisplay: entry.buyDisplay,
                marketClosed: entry.marketClosed,
                hasLiveQuote: entry.hasLiveQuote,
                accountLogin: account.login,
              ),
            )
            .toList(growable: false);
        final snapshotAlias = snapshotEntries.first.groupAlias;
        setState(() {
          _groupMarkets = snapshotItems;
          _activeGroupAlias = snapshotAlias.isNotEmpty
              ? snapshotAlias
              : _accountGroupLabel(account);
          _groupSymbolsLoading = false;
        });
        if (_flutterWs.isConnected) {
          _sendGroupSymbolSubscription();
        }
      } else {
        setState(() {
          _groupMarkets = const <_MarketSearchItem>[];
          _activeGroupAlias = _accountGroupLabel(account);
          _groupSymbolsLoading = true;
        });
      }
    }

    if (!_flutterWs.isConnected) {
      unawaited(
        _flutterWs.connect().then((connected) {
          if (!connected && mounted) {
            setState(() => _groupSymbolsLoading = false);
          }
        }),
      );
      return;
    }
    _requestGroupSymbols();
  }

  void _requestGroupSymbols() {
    final account = _selectedAccount;
    if (account == null || !_flutterWs.isConnected) return;
    _symbolsRequestSent = true;
    _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_list_request',
      'account_id': account.login,
      'request_id': _symbolsRequestId,
    });
  }

  void _sendGroupSymbolSubscription() {
    final account = _selectedAccount;
    if (account == null || !_flutterWs.isConnected || _groupMarkets.isEmpty) {
      return;
    }
    _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_subscribe',
      'account_id': account.login,
      'symbols': _groupMarkets.map((item) => item.symbol).toList(growable: false),
    });
  }

  void _handleWsMessage(Map<String, dynamic> message) {
    if (!mounted) return;
    final account = _selectedAccount;
    if (account == null) return;
    final type = (message['type'] ?? '').toString();

    if (type == 'symbols_list') {
      final responseAccount = (message['account_id'] ?? '').toString().trim();
      if (responseAccount.isNotEmpty && responseAccount != account.login) {
        return;
      }
      final responseId = int.tryParse('${message['request_id'] ?? ''}');
      if (responseAccount.isEmpty &&
          responseId != null &&
          responseId != _symbolsRequestId) {
        return;
      }

      final items = _buildItemsFromSymbolsPayload(message, account);

      final rawWsAlias =
          (message['group_alias'] ??
                  message['trading_group_alias'] ??
                  message['group_display_name'] ??
                  message['group'] ??
                  '')
              .toString()
              .trim();
      setState(() {
        _groupMarkets = items;
        _groupSymbolsLoading = false;
        _activeGroupAlias = rawWsAlias.isNotEmpty
            ? rawWsAlias
            : _accountGroupLabel(account);
        if (_selectedCategory == 'Other' &&
            !items.any((item) => item.category == 'Other')) {
          _selectedCategory = 'All';
        }
      });
      _sendGroupSymbolSubscription();
      return;
    }

    if (type == 'symbols_list_error') {
      final responseId = int.tryParse('${message['request_id'] ?? ''}');
      if (responseId != null && responseId != _symbolsRequestId) return;
      _attemptedFallbackLogins.add(account.login);
      for (final candidate in _accounts) {
        if (!_attemptedFallbackLogins.contains(candidate.login)) {
          setState(() => _selectedAccount = candidate);
          _loadGroupSymbolsForSelectedAccount();
          return;
        }
      }
      setState(() => _groupSymbolsLoading = false);
      return;
    }

    if (type != 'symbol_quote') return;
    final symbol = (message['symbol'] ?? '').toString().trim();
    if (symbol.isEmpty) return;

    final marketClosed = _isMarketOfflinePayload(message);
    final bid = _parseQuoteDouble(message['bid']);
    final ask = _parseQuoteDouble(message['ask']);
    if (!marketClosed && (bid <= 0 || ask <= 0)) return;

    List<_MarketSearchItem> applyQuote(List<_MarketSearchItem> source) {
      return source
          .map((item) {
            if (item.symbol.toUpperCase() != symbol.toUpperCase()) return item;
            if (marketClosed && (bid <= 0 || ask <= 0)) {
              return item.copyWith(marketClosed: true, hasLiveQuote: false);
            }
            return item.copyWith(
              sellPrice: bid,
              buyPrice: ask,
              sellDisplay: _formatSearchQuotePrice(bid, item.digits),
              buyDisplay: _formatSearchQuotePrice(ask, item.digits),
              marketClosed: marketClosed,
              hasLiveQuote: !marketClosed,
            );
          })
          .toList(growable: false);
    }

    if (_groupMarkets.isNotEmpty) {
      final hasMatch = _groupMarkets.any(
        (item) => item.symbol.toUpperCase() == symbol.toUpperCase(),
      );
      if (hasMatch) {
        setState(() => _groupMarkets = applyQuote(_groupMarkets));
      }
    } else if (_liveFallbackMarkets.any(
      (item) => item.symbol.toUpperCase() == symbol.toUpperCase(),
    )) {
      setState(() => _liveFallbackMarkets = applyQuote(_liveFallbackMarkets));
    }
  }

  void _openAppAction(AppSearchAction item) {
    AppHaptics.selectionClick();
    final hostContext = Navigator.of(context, rootNavigator: true).context;
    Navigator.of(context).pop();
    if (item.page != null) {
      final page = item.page!;
      if (!AppNavigationRegistry.containsPage(page)) {
        showAppMessage('This application destination is not registered yet.');
        return;
      }
      widget.onSelectPage?.call(page);
      return;
    }
    switch (item.action) {
      case 'create_ticket':
        showModalBottomSheet<void>(context: hostContext, isScrollControlled: true, useSafeArea: true, backgroundColor: Colors.transparent, builder: (_) => const _LiveTicketRequestSheet());
        break;
      case 'support':
        showModalBottomSheet<void>(context: hostContext, isScrollControlled: true, useSafeArea: true, backgroundColor: Colors.transparent, builder: (_) => CustomerSupportBottomSheet(onSelectPage: widget.onSelectPage));
        break;
      case 'notifications':
        showModalBottomSheet<void>(context: hostContext, isScrollControlled: true, useSafeArea: true, backgroundColor: Colors.transparent, builder: (_) => NotificationCenterBottomSheet(onSelectPage: widget.onSelectPage));
        break;
    }
  }


  void _openMarketItem(_MarketSearchItem item) {
    AppHaptics.selectionClick();
    final hostContext = Navigator.of(context, rootNavigator: true).context;
    Navigator.of(context).pop();
    showModalBottomSheet<void>(
      context: hostContext,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) => _MarketSearchTradeSheet(
        item: item,
        initialAccounts: _accounts.isNotEmpty ? _accounts : widget.accounts,
        initialSelectedLogin:
            _selectedAccount?.login ?? widget.selectedAccountLogin,
        onSelectPage: widget.onSelectPage,
        onOrderPlaced: widget.onRefreshAccounts,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final border = theme.dividerColor;
    final muted = cs.onSurfaceVariant;
    final screen = MediaQuery.sizeOf(context);

    final q = _query.trim();
    final filteredActions = AppNavigationRegistry.searchActions(q);
    // Keep the initial sheet compact; when live group quotes are loaded, show
    // fewer app destinations up top so Quotes symbols are visible immediately.
    final visibleActions = q.isEmpty
        ? filteredActions.take(_groupMarkets.isNotEmpty ? 4 : 8).toList()
        : filteredActions;
    final activeMarkets =
        _groupMarkets.isNotEmpty ? _groupMarkets : _liveFallbackMarkets;
    final hasOtherCategory = _groupMarkets.any(
      (item) => item.category == 'Other',
    );
    final categoryChips = <String>[
      'All',
      'Forex',
      'Metals',
      'Commodities',
      'Crypto',
      'Indices',
      if (hasOtherCategory) 'Other',
    ];
    final filtered =
        (q.isEmpty && _selectedCategory == 'All' && _groupMarkets.isEmpty)
        ? <_MarketSearchItem>[]
        : activeMarkets.where((item) {
            final matchesCategory =
                _selectedCategory == 'All' ||
                item.category == _selectedCategory;
            final searchable = '${item.symbol} ${item.name} ${item.category}'
                .toLowerCase();
            final marketWords = AppNavigationRegistry._normalizeSearchText(
              searchable,
            ).split(' ').where((word) => word.isNotEmpty).toSet();
            final marketTerms = AppNavigationRegistry._normalizeSearchText(
              q,
            ).split(' ').where((word) => word.isNotEmpty);
            final matchesQuery =
                q.isEmpty ||
                marketTerms.every(
                  (term) => marketWords.any(
                    (word) =>
                        word == term ||
                        (term.length >= 2 && word.startsWith(term)) ||
                        (term.length >= 3 && word.contains(term)),
                  ),
                );
            return matchesCategory && matchesQuery;
          }).toList();

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: screen.height * 0.88,
            ),
            child: FadeTransition(
              opacity: _animCtrl,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.16),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic),
                ),
                child: Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                    border: Border.all(color: border, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: dark ? 0.35 : 0.12),
                        blurRadius: 30,
                        offset: const Offset(0, -8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 2),
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: muted.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 14, 12),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: const Color(0xFF1658C9).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(
                                  color: _brokerGold.withValues(alpha: 0.35),
                                  width: 1.2,
                                ),
                              ),
                              child: Icon(
                                LucideIcons.search,
                                color: dark ? const Color(0xFF8CCBFF) : const Color(0xFF1658C9),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Search App & Markets',
                                        style: TextStyle(
                                          color: cs.onSurface,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Find application pages, actions and market symbols',
                                    style: TextStyle(color: muted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close',
                              onPressed: () => Navigator.pop(context),
                              icon: Icon(LucideIcons.x, color: muted, size: 19),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: border),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        child: TextField(
                          controller: _searchController,
                          onChanged: (v) => setState(() => _query = v),
                          style: TextStyle(
                            color: cs.onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          decoration: InputDecoration(
                            prefixIcon: Icon(
                              LucideIcons.search,
                              size: 18,
                              color: dark ? const Color(0xFF8CCBFF) : const Color(0xFF1658C9),
                            ),
                            suffixIcon: _query.isNotEmpty
                                ? IconButton(
                                    icon: Icon(LucideIcons.x, size: 16, color: muted),
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _query = '');
                                    },
                                  )
                                : null,
                            hintText: 'Search features, pages, actions or symbols…',
                            hintStyle: TextStyle(color: muted, fontSize: 11.5),
                            filled: true,
                            fillColor: cs.surfaceContainerHighest.withValues(alpha: dark ? 0.35 : 0.45),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: BorderSide(color: border),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(14),
                              borderSide: const BorderSide(color: Color(0xFF1658C9), width: 1.4),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 2, 16, 0),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'MARKET FILTERS · APPLICATION RESULTS STAY INCLUDED',
                            style: TextStyle(color: muted, fontSize: 8.5, fontWeight: FontWeight.w800, letterSpacing: .55),
                          ),
                        ),
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                        child: Row(
                          children: [
                            for (final cat in categoryChips)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: InkWell(
                                  onTap: () => setState(() => _selectedCategory = cat),
                                  borderRadius: BorderRadius.circular(10),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 140),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: _selectedCategory == cat
                                          ? const Color(0xFF1658C9)
                                          : cs.surfaceContainerHighest.withValues(alpha: dark ? 0.35 : 0.45),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: _selectedCategory == cat
                                            ? _brokerGold
                                            : border,
                                        width: _selectedCategory == cat ? 1.2 : 1,
                                      ),
                                    ),
                                    child: Text(
                                      cat,
                                      style: TextStyle(
                                        color: _selectedCategory == cat
                                            ? Colors.white
                                            : cs.onSurface,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (_selectedAccount != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: cs.surfaceContainerHighest.withValues(
                                alpha: dark ? 0.32 : 0.45,
                              ),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: border.withValues(alpha: 0.75),
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  LucideIcons.layers,
                                  size: 14,
                                  color: cs.primary,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    'Group: ${_activeGroupAlias.isNotEmpty ? _activeGroupAlias : _accountGroupLabel(_selectedAccount!)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: cs.onSurface,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (_groupSymbolsLoading) ...[
                                  const SizedBox(
                                    width: 11,
                                    height: 11,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.8,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                ],
                                if (_accounts.length > 1)
                                  DropdownButtonHideUnderline(
                                    child: DropdownButton<String>(
                                      value: _selectedAccount!.login,
                                      isDense: true,
                                      dropdownColor: dark
                                          ? const Color(0xFF17263D)
                                          : Colors.white,
                                      style: TextStyle(
                                        color: cs.primary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                      icon: Icon(
                                        LucideIcons.chevronsUpDown,
                                        size: 13,
                                        color: cs.primary,
                                      ),
                                      items: _accounts
                                          .map(
                                            (acc) => DropdownMenuItem<String>(
                                              value: acc.login,
                                              child: Text(
                                                '#${acc.login} · ${_accountGroupLabel(acc)}',
                                              ),
                                            ),
                                          )
                                          .toList(growable: false),
                                      onChanged: (login) {
                                        if (login == null) return;
                                        final selected = _accounts.firstWhere(
                                          (acc) => acc.login == login,
                                          orElse: () => _selectedAccount!,
                                        );
                                        _selectAccount(selected);
                                      },
                                    ),
                                  )
                                else
                                  Text(
                                    '#${_selectedAccount!.login}',
                                    style: TextStyle(
                                      color: muted,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                if (widget.onSelectPage != null) ...[
                                  const SizedBox(width: 8),
                                  InkWell(
                                    onTap: () {
                                      AppHaptics.selectionClick();
                                      Navigator.pop(context);
                                      widget.onSelectPage!.call('Quotes');
                                    },
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: cs.primary.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Quotes',
                                            style: TextStyle(
                                              color: cs.primary,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          Icon(
                                            LucideIcons.arrowUpRight,
                                            size: 11,
                                            color: cs.primary,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      Divider(height: 1, color: border.withValues(alpha: 0.6)),
                      Flexible(
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(16, 10, 16, 16 + MediaQuery.viewPaddingOf(context).bottom),
                          children: [
                            if (visibleActions.isNotEmpty) ...[
                              Row(children: [
                                Expanded(child: Text(q.isEmpty ? 'SUGGESTED DESTINATIONS' : 'APPLICATION', style: TextStyle(color: cs.onSurface, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .7))),
                                Text(q.isEmpty ? 'Top ${visibleActions.length}' : '${filteredActions.length} results', style: TextStyle(color: muted, fontSize: 10)),
                              ]),
                              const SizedBox(height: 8),
                              for (final action in visibleActions)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 7),
                                  child: Material(
                                    color: dark ? const Color(0xFF17263D) : const Color(0xFFF7F9FC),
                                    borderRadius: BorderRadius.circular(13),
                                    child: InkWell(
                                      onTap: () => _openAppAction(action),
                                      borderRadius: BorderRadius.circular(13),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), border: Border.all(color: border.withValues(alpha: .65))),
                                        child: Row(children: [
                                          Container(width: 36, height: 36, decoration: BoxDecoration(color: const Color(0xFF1658C9).withValues(alpha: .11), borderRadius: BorderRadius.circular(11)),
                                            child: Icon(action.icon, size: 18, color: dark ? const Color(0xFF8CCBFF) : const Color(0xFF1658C9))),
                                          const SizedBox(width: 11),
                                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                            Text(action.title, style: TextStyle(color: cs.onSurface, fontSize: 12.5, fontWeight: FontWeight.w800)),
                                            const SizedBox(height: 3),
                                            Text(action.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 10.5)),
                                          ])),
                                          const SizedBox(width: 6),
                                          Icon(LucideIcons.chevronRight, size: 16, color: muted),
                                        ]),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                            if (filtered.isNotEmpty) ...[
                              Padding(padding: const EdgeInsets.only(top: 9, bottom: 8), child: Row(children: [
                                Expanded(child: Text(
                                  _groupMarkets.isNotEmpty
                                      ? 'MARKETS · ${_activeGroupAlias.toUpperCase()}'
                                      : 'MARKETS',
                                  style: TextStyle(color: cs.onSurface, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .7),
                                )),
                                Text('${filtered.length} symbols', style: TextStyle(color: muted, fontSize: 10)),
                              ])),
                              for (final item in filtered)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 7),
                                  child: Material(
                                    color: dark ? const Color(0xFF17263D) : const Color(0xFFF7F9FC),
                                    borderRadius: BorderRadius.circular(13),
                                    child: InkWell(
                                      onTap: () => _openMarketItem(item),
                                      borderRadius: BorderRadius.circular(13),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(13), border: Border.all(color: border.withValues(alpha: .65))),
                                        child: Row(children: [
                                          Container(width: 36, height: 36, decoration: BoxDecoration(color: _brokerGold.withValues(alpha: .13), borderRadius: BorderRadius.circular(11)),
                                            child: Center(child: Text(item.symbol.substring(0, 1), style: TextStyle(color: dark ? const Color(0xFFFFD566) : const Color(0xFFB3861B), fontWeight: FontWeight.w900)))),
                                          const SizedBox(width: 11),
                                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    item.symbol,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(color: cs.onSurface, fontSize: 12.5, fontWeight: FontWeight.w800),
                                                  ),
                                                ),
                                                if (item.hasLiveQuote) ...[
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    width: 6,
                                                    height: 6,
                                                    decoration: const BoxDecoration(
                                                      color: Color(0xFF10B981),
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                            const SizedBox(height: 3),
                                            Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 10.5)),
                                          ])),
                                          if (item.sellPrice > 0 && item.buyPrice > 0) ...[
                                            const SizedBox(width: 8),
                                            Column(
                                              crossAxisAlignment: CrossAxisAlignment.end,
                                              children: [
                                                Text(
                                                  '${item.sellDisplay} / ${item.buyDisplay}',
                                                  style: TextStyle(
                                                    color: cs.onSurface,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w800,
                                                  ),
                                                ),
                                                const SizedBox(height: 3),
                                                Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    if (item.marketClosed) ...[
                                                      const Text(
                                                        'Closed',
                                                        style: TextStyle(
                                                          color: Color(0xFFE39A24),
                                                          fontSize: 9.5,
                                                          fontWeight: FontWeight.w700,
                                                        ),
                                                      ),
                                                      const SizedBox(width: 5),
                                                    ],
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                      decoration: BoxDecoration(
                                                        color: cs.surfaceContainerHighest.withValues(alpha: dark ? 0.45 : 0.7),
                                                        borderRadius: BorderRadius.circular(6),
                                                      ),
                                                      child: Text(
                                                        item.category,
                                                        style: TextStyle(color: muted, fontSize: 9.5, fontWeight: FontWeight.w700),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ] else
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                              decoration: BoxDecoration(
                                                color: cs.surfaceContainerHighest.withValues(alpha: dark ? 0.45 : 0.7),
                                                borderRadius: BorderRadius.circular(8),
                                              ),
                                              child: Text(item.category, style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
                                            ),
                                        ]),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                            if (visibleActions.isEmpty && filtered.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 35, horizontal: 10),
                                child: Column(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(LucideIcons.searchX, size: 38, color: muted),
                                  const SizedBox(height: 10),
                                  Text('No matching results', style: TextStyle(color: cs.onSurface, fontSize: 15, fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 5),
                                  Text('Try a feature name, synonym, page, action, or market symbol.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11)),
                                ]),
                              ),
                          ],
                        ),
                      )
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
}

class NotificationCenterBottomSheet extends StatefulWidget {
  const NotificationCenterBottomSheet({super.key, this.onSelectPage});

  final ValueChanged<String>? onSelectPage;

  @override
  State<NotificationCenterBottomSheet> createState() => _NotificationCenterBottomSheetState();
}

class _NotificationCenterBottomSheetState extends State<NotificationCenterBottomSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..forward();
    AppNotificationCenter.instance.notificationsNotifier.addListener(_onNotificationsChanged);
    unawaited(AppNotificationCenter.instance.refreshFromBackend());
  }

  void _onNotificationsChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    AppNotificationCenter.instance.notificationsNotifier.removeListener(_onNotificationsChanged);
    _animCtrl.dispose();
    super.dispose();
  }

  List<AppNotificationItem> get _notifications => AppNotificationCenter.instance.notifications;
  int get _unreadCount => AppNotificationCenter.instance.unreadCount;

  Future<void> _markAllAsRead() async {
    try {
      await AppNotificationCenter.instance.markAllAsRead();
      if (mounted) showAppMessage('All notifications marked as read.');
    } catch (error) {
      if (mounted) showAppMessage('Could not update notifications. Please retry.');
    }
  }

  Future<void> _clearAll() async {
    try {
      await AppNotificationCenter.instance.clearAll();
      if (mounted) showAppMessage('Notifications cleared.');
    } catch (error) {
      if (mounted) showAppMessage('Could not clear all notifications. Please retry.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final border = theme.dividerColor;
    final muted = cs.onSurfaceVariant;
    final screen = MediaQuery.sizeOf(context);

    final filtered = _notifications.where((item) {
      return _selectedCategory == 'All' || item.category == _selectedCategory;
    }).toList();

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: screen.height * 0.88,
            ),
            child: FadeTransition(
              opacity: _animCtrl,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.16),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic),
                ),
                child: Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: cs.surface,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                    border: Border.all(color: border, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: dark ? 0.35 : 0.12),
                        blurRadius: 30,
                        offset: const Offset(0, -8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 10, bottom: 2),
                        child: Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: muted.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 14, 12),
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: _brokerGold.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(15),
                                border: Border.all(
                                  color: _brokerGold.withValues(alpha: 0.35),
                                  width: 1.2,
                                ),
                              ),
                              child: Icon(
                                LucideIcons.bell,
                                color: dark ? const Color(0xFFFFD566) : const Color(0xFFB3861B),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Notifications',
                                        style: TextStyle(
                                          color: cs.onSurface,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      if (_unreadCount > 0) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF1658C9).withValues(alpha: 0.14),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: const Color(0xFF1658C9).withValues(alpha: 0.3),
                                              width: 1,
                                            ),
                                          ),
                                          child: Text(
                                            '$_unreadCount NEW',
                                            style: TextStyle(
                                              color: dark ? const Color(0xFF8CCBFF) : const Color(0xFF1658C9),
                                              fontSize: 9,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Account alerts, executions & updates',
                                    style: TextStyle(color: muted, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Refresh notifications',
                              onPressed: () => AppNotificationCenter.instance.refreshFromBackend(),
                              icon: Icon(
                                LucideIcons.refreshCw,
                                color: dark ? const Color(0xFFFFD566) : const Color(0xFFB3861B),
                                size: 18,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Close',
                              onPressed: () => Navigator.pop(context),
                              icon: Icon(LucideIcons.x, color: muted, size: 19),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, color: border),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                        child: Row(
                          children: [
                            Icon(LucideIcons.radio, size: 15, color: const Color(0xFF0B9E68)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Use Track on an open position to start a native trade update.',
                                style: TextStyle(color: muted, fontSize: 10, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (final cat in const ['All', 'Trading', 'Funds', 'Security'])
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: InkWell(
                                        onTap: () => setState(() => _selectedCategory = cat),
                                        borderRadius: BorderRadius.circular(10),
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 140),
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: _selectedCategory == cat
                                                ? const Color(0xFF1658C9)
                                                : cs.surfaceContainerHighest.withValues(alpha: dark ? 0.35 : 0.45),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(
                                              color: _selectedCategory == cat ? _brokerGold : border,
                                              width: _selectedCategory == cat ? 1.2 : 1,
                                            ),
                                          ),
                                          child: Text(
                                            cat,
                                            style: TextStyle(
                                              color: _selectedCategory == cat ? Colors.white : cs.onSurface,
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (_unreadCount > 0)
                              InkWell(
                                onTap: _markAllAsRead,
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                  child: Row(
                                    children: [
                                      Icon(
                                        LucideIcons.checkCheck,
                                        size: 13,
                                        color: dark ? const Color(0xFFFFD566) : const Color(0xFFB3861B),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Mark read',
                                        style: TextStyle(
                                          color: dark ? const Color(0xFFFFD566) : const Color(0xFFB3861B),
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      Divider(height: 1, color: border.withValues(alpha: 0.6)),
                      Flexible(
                        child: filtered.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (AppNotificationCenter.instance.isLoading)
                                      const CircularProgressIndicator()
                                    else
                                      Icon(
                                        AppNotificationCenter.instance.lastLoadError == null
                                            ? LucideIcons.bellOff
                                            : LucideIcons.circleAlert,
                                        size: 42,
                                        color: muted,
                                      ),
                                    const SizedBox(height: 12),
                                    Text(
                                      AppNotificationCenter.instance.isLoading
                                          ? 'Loading notifications'
                                          : AppNotificationCenter.instance.lastLoadError == null
                                              ? "You're all caught up!"
                                              : 'Could not load notifications',
                                      style: TextStyle(
                                        color: cs.onSurface,
                                        fontSize: 15,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      AppNotificationCenter.instance.lastLoadError == null
                                          ? 'Your account updates will appear here.'
                                          : 'Check your connection and refresh to try again.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: muted, fontSize: 11),
                                    ),
                                    if (AppNotificationCenter.instance.lastLoadError != null) ...[
                                      const SizedBox(height: 10),
                                      TextButton.icon(
                                        onPressed: () => AppNotificationCenter.instance.refreshFromBackend(),
                                        icon: const Icon(LucideIcons.refreshCw, size: 14),
                                        label: const Text('Try again'),
                                      ),
                                    ],
                                  ],
                                ),
                              )
                            : ListView.separated(
                                padding: EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  8,
                                ),
                                itemCount: filtered.length,
                                separatorBuilder: (context, index) => const SizedBox(height: 8),
                                itemBuilder: (ctx, idx) {
                                  final item = filtered[idx];
                                  final badgeColor = item.isGold
                                      ? (dark ? const Color(0xFFFFD566) : const Color(0xFFB3861B))
                                      : (dark ? const Color(0xFF8CCBFF) : const Color(0xFF1658C9));
                                  final badgeBg = item.isGold
                                      ? _brokerGold.withValues(alpha: 0.14)
                                      : const Color(0xFF1658C9).withValues(alpha: 0.12);

                                  return InkWell(
                                    onTap: () async {
                                      try {
                                        await AppNotificationCenter.instance.markAsRead(item.id);
                                        final action = item.actionUrl?.toLowerCase() ?? '';
                                        String? destination;
                                        if (action.contains('transaction')) {
                                          destination = 'Transactions';
                                        } else if (action.contains('profile')) {
                                          destination = 'Profile';
                                        } else if (action.contains('partnership')) {
                                          destination = 'Partnership';
                                        } else if (action.contains('trading')) {
                                          destination = 'Trading Accounts';
                                        }
                                        if (destination != null && context.mounted) {
                                          Navigator.of(context).pop();
                                          widget.onSelectPage?.call(destination);
                                        }
                                      } catch (_) {
                                        if (mounted) {
                                          showAppMessage('Could not update this notification. Please retry.');
                                        }
                                      }
                                    },
                                    borderRadius: BorderRadius.circular(14),
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: item.isUnread
                                            ? (dark ? const Color(0xFF1C2C47) : const Color(0xFFF3F7FD))
                                            : (dark ? const Color(0xFF142136) : const Color(0xFFFAFBFC)),
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: item.isUnread
                                              ? (item.isGold
                                                  ? _brokerGold.withValues(alpha: 0.4)
                                                  : const Color(0xFF1658C9).withValues(alpha: 0.4))
                                              : (dark ? const Color(0xFF263A58) : const Color(0xFFE5ECF6)),
                                          width: item.isUnread ? 1.2 : 1,
                                        ),
                                      ),
                                      child: Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Container(
                                            width: 38,
                                            height: 38,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              color: badgeBg,
                                              border: Border.all(
                                                color: badgeColor.withValues(alpha: 0.35),
                                              ),
                                            ),
                                            child: Icon(item.icon, color: badgeColor, size: 18),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        item.title,
                                                        style: TextStyle(
                                                          color: cs.onSurface,
                                                          fontSize: 12.5,
                                                          fontWeight: item.isUnread
                                                              ? FontWeight.w800
                                                              : FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                                    if (item.isUnread) ...[
                                                      const SizedBox(width: 6),
                                                      Container(
                                                        width: 7,
                                                        height: 7,
                                                        decoration: BoxDecoration(
                                                          shape: BoxShape.circle,
                                                          color: item.isGold
                                                              ? _brokerGold
                                                              : const Color(0xFF1658C9),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  item.body,
                                                  style: TextStyle(
                                                    color: muted,
                                                    fontSize: 11,
                                                    height: 1.35,
                                                  ),
                                                ),
                                                const SizedBox(height: 6),
                                                Row(
                                                  children: [
                                                    Container(
                                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                      decoration: BoxDecoration(
                                                        color: badgeBg,
                                                        borderRadius: BorderRadius.circular(4),
                                                      ),
                                                      child: Text(
                                                        item.category,
                                                        style: TextStyle(
                                                          color: badgeColor,
                                                          fontSize: 8.5,
                                                          fontWeight: FontWeight.w800,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 8),
                                                    Text(
                                                      item.timestamp,
                                                      style: TextStyle(
                                                        color: muted.withValues(alpha: 0.8),
                                                        fontSize: 9.5,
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
                                },
                              ),
                      ),
                      if (_notifications.isNotEmpty)
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            4,
                            16,
                            10 + MediaQuery.viewPaddingOf(context).bottom,
                          ),
                          child: SizedBox(
                            width: double.infinity,
                            child: TextButton.icon(
                              onPressed: _clearAll,
                              style: TextButton.styleFrom(
                                foregroundColor: muted,
                              ),
                              icon: const Icon(LucideIcons.trash2, size: 14),
                              label: const Text(
                                'Clear all notifications',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                              ),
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
      ),
    );
  }
}

/// Account-linked trade placement sheet opened from market search results.
class _MarketSearchTradeSheet extends StatefulWidget {
  const _MarketSearchTradeSheet({
    required this.item,
    required this.initialAccounts,
    this.initialSelectedLogin,
    this.onSelectPage,
    this.onOrderPlaced,
  });

  final _MarketSearchItem item;
  final List<BrokerAccount> initialAccounts;
  final String? initialSelectedLogin;
  final ValueChanged<String>? onSelectPage;
  final VoidCallback? onOrderPlaced;

  @override
  State<_MarketSearchTradeSheet> createState() => _MarketSearchTradeSheetState();
}

class _MarketSearchTradeSheetState extends State<_MarketSearchTradeSheet> {
  final FlutterAppWebSocketService _flutterWs =
      FlutterAppWebSocketService.instance;
  final TextEditingController _volumeController = TextEditingController(
    text: '0.10',
  );

  List<BrokerAccount> _accounts = const <BrokerAccount>[];
  BrokerAccount? _selectedAccount;
  bool _loadingAccounts = false;

  late String _resolvedSymbol;
  late int _digits;
  double _sellPrice = 0;
  double _buyPrice = 0;
  String _sellDisplay = '—';
  String _buyDisplay = '—';
  bool _marketClosed = false;
  bool _hasLiveQuote = false;
  bool _quoteLoading = false;

  double _lotSize = 0.10;
  bool _submitting = false;
  String? _orderStatusMessage;
  bool? _orderStatusSuccess;

  StreamSubscription<Map<String, dynamic>>? _wsMessagesSub;
  int _symbolsRequestId = 0;
  bool _symbolsRequestSent = false;
  final Set<String> _attemptedFallbackLogins = <String>{};

  @override
  void initState() {
    super.initState();
    _resolvedSymbol = widget.item.symbol;
    _digits = widget.item.digits;
    final preferredLogin =
        (widget.initialSelectedLogin != null &&
            widget.initialSelectedLogin!.trim().isNotEmpty)
        ? widget.initialSelectedLogin
        : (_flutterWs.latestQuotesAccountLogin.isNotEmpty
              ? _flutterWs.latestQuotesAccountLogin
              : null);
    _accounts = _filterLiveTradingAccounts(widget.initialAccounts);
    _selectedAccount = _pickInitialLiveAccount(_accounts, preferredLogin);

    _wsMessagesSub = _flutterWs.messages.listen(_handleWsMessage);
    _flutterWs.connectionState.addListener(_handleWsConnectionChanged);

    if (_selectedAccount != null) {
      _startQuoteSubscription(preserveInitialItemQuote: true);
    } else {
      unawaited(_restoreAndLoadAccounts());
    }
  }

  Future<void> _restoreAndLoadAccounts() async {
    if (!AuthApi.instance.hasToken) {
      try {
        await AuthApi.instance.restoreSession();
      } catch (_) {}
    }
    if (!mounted || !AuthApi.instance.hasToken) return;
    await _loadAccountsFromApi();
  }

  void _handleWsConnectionChanged() {
    if (!mounted) return;
    if (_flutterWs.connectionState.value &&
        _selectedAccount != null &&
        !_symbolsRequestSent) {
      _requestAccountSymbolAndQuotes();
    }
  }

  @override
  void dispose() {
    _wsMessagesSub?.cancel();
    _flutterWs.connectionState.removeListener(_handleWsConnectionChanged);
    _volumeController.dispose();
    super.dispose();
  }

  Future<void> _loadAccountsFromApi() async {
    if (mounted) {
      setState(() => _loadingAccounts = true);
    }
    try {
      final live = await _fetchLiveTradingAccountsFromApi();
      if (!mounted) return;
      setState(() {
        _accounts = live;
        _selectedAccount = _pickInitialLiveAccount(
          live,
          widget.initialSelectedLogin,
        );
        _loadingAccounts = false;
      });
      if (_selectedAccount != null) {
        _startQuoteSubscription(preserveInitialItemQuote: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingAccounts = false);
    }
  }

  void _selectAccount(BrokerAccount account) {
    if (_selectedAccount?.login == account.login) return;
    AppHaptics.selectionClick();
    if (_flutterWs.isConnected) {
      _flutterWs.sendJson(<String, dynamic>{'type': 'symbols_unsubscribe'});
    }
    setState(() {
      _selectedAccount = account;
      _orderStatusMessage = null;
      _orderStatusSuccess = null;
    });
    _startQuoteSubscription();
  }

  void _startQuoteSubscription({bool preserveInitialItemQuote = false}) {
    final account = _selectedAccount;
    if (account == null) return;
    _symbolsRequestId = _nextSearchWsRequestId();
    _symbolsRequestSent = false;

    var resolvedSymbol = widget.item.symbol;
    var digits = widget.item.digits;
    var sellPrice = 0.0;
    var buyPrice = 0.0;
    var sellDisplay = '—';
    var buyDisplay = '—';
    var marketClosed = false;
    var hasLiveQuote = false;

    if (preserveInitialItemQuote &&
        widget.item.accountLogin == account.login &&
        widget.item.sellPrice > 0 &&
        widget.item.buyPrice > 0) {
      sellPrice = widget.item.sellPrice;
      buyPrice = widget.item.buyPrice;
      sellDisplay = widget.item.sellDisplay;
      buyDisplay = widget.item.buyDisplay;
      marketClosed = widget.item.marketClosed;
      hasLiveQuote = widget.item.hasLiveQuote;
    } else {
      final cachedList =
          _flutterWs.cachedSymbolsList(accountId: account.login) ??
          (_accounts.length == 1 ? _flutterWs.cachedSymbolsList() : null);
      final rawSymbols = cachedList?['symbols'];
      if (rawSymbols is List) {
        final baseUpper = widget.item.symbol.toUpperCase();
        Map<String, dynamic>? exact;
        Map<String, dynamic>? related;
        for (final raw in rawSymbols.whereType<Map>()) {
          final row = raw.cast<String, dynamic>();
          final candidate = (row['symbol'] ?? '').toString().trim();
          if (candidate.isEmpty) continue;
          final upper = candidate.toUpperCase();
          if (upper == baseUpper) {
            exact = row;
            break;
          }
          if (related == null &&
              ((baseUpper.length >= 4 && upper.startsWith(baseUpper)) ||
                  (upper.length >= 4 && baseUpper.startsWith(upper)))) {
            related = row;
          }
        }
        final matched = exact ?? related;
        if (matched != null) {
          final matchedSymbol = (matched['symbol'] ?? '').toString().trim();
          final matchedDigits = (matched['digits'] as num?)?.toInt();
          if (matchedSymbol.isNotEmpty) resolvedSymbol = matchedSymbol;
          if (matchedDigits != null) digits = matchedDigits;
          if (_isMarketOfflinePayload(matched)) marketClosed = true;
        }
      }

      final cachedQuote =
          _flutterWs.cachedSymbolQuote(
            resolvedSymbol,
            accountId: account.login,
          ) ??
          _flutterWs.cachedSymbolQuote(
            widget.item.symbol,
            accountId: account.login,
          );
      if (cachedQuote != null) {
        final bid = _parseQuoteDouble(cachedQuote['bid']);
        final ask = _parseQuoteDouble(cachedQuote['ask']);
        final closed = _isMarketOfflinePayload(cachedQuote);
        if (bid > 0 && ask > 0) {
          sellPrice = bid;
          buyPrice = ask;
          sellDisplay = _formatSearchQuotePrice(bid, digits);
          buyDisplay = _formatSearchQuotePrice(ask, digits);
          marketClosed = closed;
          hasLiveQuote = !closed;
        } else if (closed) {
          marketClosed = true;
        }
      }

      if (sellPrice <= 0 || buyPrice <= 0) {
        final quotesEntry =
            _flutterWs.cachedQuoteEntry(
              resolvedSymbol,
              accountLogin: account.login,
            ) ??
            _flutterWs.cachedQuoteEntry(
              widget.item.symbol,
              accountLogin: account.login,
            );
        if (quotesEntry != null) {
          if (quotesEntry.symbol.isNotEmpty) {
            resolvedSymbol = quotesEntry.symbol;
          }
          digits = quotesEntry.digits;
          if (quotesEntry.sellPrice > 0 && quotesEntry.buyPrice > 0) {
            sellPrice = quotesEntry.sellPrice;
            buyPrice = quotesEntry.buyPrice;
            sellDisplay = _formatSearchQuotePrice(sellPrice, digits);
            buyDisplay = _formatSearchQuotePrice(buyPrice, digits);
            marketClosed = quotesEntry.marketClosed;
            hasLiveQuote = !quotesEntry.marketClosed;
          } else if (quotesEntry.marketClosed) {
            marketClosed = true;
          }
        }
      }
    }

    setState(() {
      _resolvedSymbol = resolvedSymbol;
      _digits = digits;
      _sellPrice = sellPrice;
      _buyPrice = buyPrice;
      _sellDisplay = sellDisplay;
      _buyDisplay = buyDisplay;
      _marketClosed = marketClosed;
      _hasLiveQuote = hasLiveQuote;
      _quoteLoading = sellPrice <= 0 || buyPrice <= 0;
    });
    if (!_flutterWs.isConnected) {
      unawaited(
        _flutterWs.connect().then((connected) {
          if (!connected && mounted) {
            setState(() => _quoteLoading = false);
          }
        }),
      );
      return;
    }
    _requestAccountSymbolAndQuotes();
  }

  List<String> _buildSubscribeSymbols(String accountLogin) {
    final symbols = <String>{_resolvedSymbol};
    final cachedList =
        _flutterWs.cachedSymbolsList(accountId: accountLogin) ??
        (_accounts.length == 1 ? _flutterWs.cachedSymbolsList() : null);
    final rawSymbols = cachedList?['symbols'];
    if (rawSymbols is List) {
      for (final raw in rawSymbols.whereType<Map>()) {
        final s = (raw['symbol'] ?? '').toString().trim();
        if (s.isNotEmpty) symbols.add(s);
      }
    }
    return symbols.toList(growable: false);
  }

  void _requestAccountSymbolAndQuotes() {
    final account = _selectedAccount;
    if (account == null || !_flutterWs.isConnected) return;
    _symbolsRequestSent = true;
    _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_list_request',
      'account_id': account.login,
      'request_id': _symbolsRequestId,
    });
    _flutterWs.sendJson(<String, dynamic>{
      'type': 'symbols_subscribe',
      'account_id': account.login,
      'symbols': _buildSubscribeSymbols(account.login),
    });
  }

  String _formatPrice(double price) => _formatSearchQuotePrice(price, _digits);

  void _handleWsMessage(Map<String, dynamic> message) {
    if (!mounted) return;
    final account = _selectedAccount;
    if (account == null) return;

    final type = (message['type'] ?? '').toString();
    if (type == 'symbols_list') {
      final responseAccount = (message['account_id'] ?? '').toString().trim();
      if (responseAccount.isNotEmpty && responseAccount != account.login) {
        return;
      }
      final responseId = int.tryParse('${message['request_id'] ?? ''}');
      if (responseAccount.isEmpty &&
          responseId != null &&
          responseId != _symbolsRequestId) {
        return;
      }

      final rawSymbols = message['symbols'];
      if (rawSymbols is List) {
        final baseUpper = widget.item.symbol.toUpperCase();
        Map<String, dynamic>? exact;
        Map<String, dynamic>? related;
        for (final raw in rawSymbols.whereType<Map>()) {
          final row = raw.cast<String, dynamic>();
          final candidate = (row['symbol'] ?? '').toString().trim();
          if (candidate.isEmpty) continue;
          final upper = candidate.toUpperCase();
          if (upper == baseUpper) {
            exact = row;
            break;
          }
          if (related == null &&
              ((baseUpper.length >= 4 && upper.startsWith(baseUpper)) ||
                  (upper.length >= 4 && baseUpper.startsWith(upper)))) {
            related = row;
          }
        }
        final matched = exact ?? related;
        if (matched != null) {
          final matchedSymbol = (matched['symbol'] ?? '').toString().trim();
          final matchedDigits = (matched['digits'] as num?)?.toInt();
          final nextSymbol = matchedSymbol.isNotEmpty
              ? matchedSymbol
              : _resolvedSymbol;
          final nextDigits = matchedDigits ?? _digits;
          final cachedQuote =
              _flutterWs.cachedSymbolQuote(
                nextSymbol,
                accountId: account.login,
              ) ??
              _flutterWs.cachedSymbolQuote(
                widget.item.symbol,
                accountId: account.login,
              );
          final cachedBid = cachedQuote != null
              ? _parseQuoteDouble(cachedQuote['bid'])
              : 0.0;
          final cachedAsk = cachedQuote != null
              ? _parseQuoteDouble(cachedQuote['ask'])
              : 0.0;
          final cachedClosed = cachedQuote != null
              ? _isMarketOfflinePayload(cachedQuote)
              : false;
          setState(() {
            _resolvedSymbol = nextSymbol;
            _digits = nextDigits;
            if (_isMarketOfflinePayload(matched) || cachedClosed) {
              _marketClosed = true;
            }
            if (cachedBid > 0 && cachedAsk > 0) {
              _sellPrice = cachedBid;
              _buyPrice = cachedAsk;
              _sellDisplay = _formatSearchQuotePrice(cachedBid, nextDigits);
              _buyDisplay = _formatSearchQuotePrice(cachedAsk, nextDigits);
              _hasLiveQuote = !_marketClosed;
            }
            _quoteLoading = false;
          });
          if (_flutterWs.isConnected) {
            _flutterWs.sendJson(<String, dynamic>{
              'type': 'symbols_subscribe',
              'account_id': account.login,
              'symbols': _buildSubscribeSymbols(account.login),
            });
          }
          return;
        }
      }
      setState(() => _quoteLoading = false);
      return;
    }

    if (type == 'symbols_list_error') {
      final responseId = int.tryParse('${message['request_id'] ?? ''}');
      if (responseId != null && responseId != _symbolsRequestId) return;
      _attemptedFallbackLogins.add(account.login);
      for (final candidate in _accounts) {
        if (!_attemptedFallbackLogins.contains(candidate.login)) {
          setState(() => _selectedAccount = candidate);
          _startQuoteSubscription();
          return;
        }
      }
      setState(() => _quoteLoading = false);
      return;
    }

    if (type != 'symbol_quote') return;
    final quoteSymbol = (message['symbol'] ?? '').toString().trim().toUpperCase();
    final resolvedUpper = _resolvedSymbol.toUpperCase();
    final baseUpper = widget.item.symbol.toUpperCase();
    final matchesExact =
        quoteSymbol == resolvedUpper || quoteSymbol == baseUpper;
    final matchesStem =
        _sellPrice <= 0 &&
        _buyPrice <= 0 &&
        baseUpper.length >= 4 &&
        quoteSymbol.startsWith(baseUpper);
    if (!matchesExact && !matchesStem) {
      return;
    }

    final marketClosed = _isMarketOfflinePayload(message);
    final bid = _parseQuoteDouble(message['bid']);
    final ask = _parseQuoteDouble(message['ask']);
    if (!marketClosed && (bid <= 0 || ask <= 0)) return;

    setState(() {
      _quoteLoading = false;
      _marketClosed = marketClosed;
      if (bid > 0 && ask > 0) {
        _sellPrice = bid;
        _buyPrice = ask;
        _sellDisplay = _formatPrice(bid);
        _buyDisplay = _formatPrice(ask);
        _hasLiveQuote = !marketClosed;
      }
    });
  }

  Future<void> _submitMarketOrder(String side) async {
    final account = _selectedAccount;
    if (account == null) {
      showAppMessage('Select a live trading account first.');
      return;
    }
    final parsedVolume = double.tryParse(_volumeController.text.trim());
    if (parsedVolume == null || !parsedVolume.isFinite || parsedVolume <= 0) {
      showAppMessage('Enter a valid volume greater than 0.');
      return;
    }
    _lotSize = parsedVolume;
    setState(() {
      _submitting = true;
      _orderStatusMessage = null;
      _orderStatusSuccess = null;
    });
    final isDark = Theme.of(context).brightness == Brightness.dark;
    try {
      final response = await AuthApi.instance.placeMarketOrder(
        accountId: account.login,
        symbol: _resolvedSymbol,
        side: side,
        volume: _lotSize,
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
        widget.onOrderPlaced?.call();
        try {
          await AppNotificationCenter.instance.refreshFromBackend();
        } catch (_) {}
      } else {
        await AppHaptics.lightImpact();
      }
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _orderStatusSuccess = accepted;
        _orderStatusMessage =
            '${side.toUpperCase()} ${_lotSize.toStringAsFixed(2)} lots · $resultMessage';
      });
      _showOrderResultBottomSheet(
        context: context,
        isDark: isDark,
        symbol: _resolvedSymbol,
        side: side,
        lotSize: _lotSize,
        success: accepted,
        message: resultMessage,
      );
    } catch (error) {
      await AppHaptics.lightImpact();
      final errorText = error
          .toString()
          .replaceFirst('Exception: ', '')
          .replaceFirst('Bad state: ', '');
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _orderStatusSuccess = false;
        _orderStatusMessage = '${side.toUpperCase()} rejected · $errorText';
      });
      _showOrderResultBottomSheet(
        context: context,
        isDark: isDark,
        symbol: _resolvedSymbol,
        side: side,
        lotSize: _lotSize,
        success: false,
        message: errorText,
      );
    }
  }

  void _openPendingOrder() {
    final account = _selectedAccount;
    if (account == null) return;
    AppHaptics.mediumImpact();
    final hostContext = Navigator.of(context, rootNavigator: true).context;
    Navigator.of(context).pop();
    _showPendingTradeDialog(
      hostContext,
      symbol: _resolvedSymbol,
      accountLogin: account.login,
      sellPrice: _sellPrice,
      buyPrice: _buyPrice,
      digits: _digits,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final border = theme.dividerColor;
    final account = _selectedAccount;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF101D31) : Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                border: Border.all(color: cs.outlineVariant),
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
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: _brokerGold.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: Text(
                              widget.item.symbol.substring(0, 1),
                              style: TextStyle(
                                color: isDark
                                    ? const Color(0xFFFFD566)
                                    : const Color(0xFFB3861B),
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _resolvedSymbol,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: cs.onSurface,
                                        fontSize: 19,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  _QuoteStatusBadge(
                                    isLive: _hasLiveQuote,
                                    isClosed: _marketClosed,
                                    isLoading: _quoteLoading,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${widget.item.name} · ${widget.item.category.toUpperCase()}',
                                style: TextStyle(color: muted, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(LucideIcons.x, color: muted, size: 20),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'TRADING ACCOUNT',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.85,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_loadingAccounts)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF17263D)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: border.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Loading your live trading accounts...',
                              style: TextStyle(color: muted, fontSize: 12),
                            ),
                          ],
                        ),
                      )
                    else if (account == null)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF17263D)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: border.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'No live trading account available. Open a live MT5 account to place trades on ${widget.item.symbol}.',
                              style: TextStyle(
                                color: muted,
                                fontSize: 12,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: () {
                                Navigator.of(context).pop();
                                widget.onSelectPage?.call('Trading Accounts');
                              },
                              icon: const Icon(LucideIcons.arrowRight, size: 16),
                              label: const Text('Open Trading Accounts'),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF17263D)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: border.withValues(alpha: 0.75),
                          ),
                        ),
                        child: _accounts.length > 1
                            ? DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  value: account.login,
                                  isExpanded: true,
                                  dropdownColor: isDark
                                      ? const Color(0xFF17263D)
                                      : Colors.white,
                                  icon: Icon(
                                    LucideIcons.chevronsUpDown,
                                    size: 16,
                                    color: muted,
                                  ),
                                  items: _accounts
                                      .map(
                                        (acc) => DropdownMenuItem<String>(
                                          value: acc.login,
                                          child: _AccountSelectorItemRow(
                                            account: acc,
                                          ),
                                        ),
                                      )
                                      .toList(growable: false),
                                  onChanged: _submitting
                                      ? null
                                      : (login) {
                                          if (login == null) return;
                                          final selected = _accounts.firstWhere(
                                            (acc) => acc.login == login,
                                            orElse: () => account,
                                          );
                                          _selectAccount(selected);
                                        },
                                ),
                              )
                            : _AccountSelectorItemRow(account: account),
                      ),
                      const SizedBox(height: 14),
                      _MarketQuotePriceCard(
                        sellDisplay: _sellDisplay,
                        buyDisplay: _buyDisplay,
                        spreadDisplay: _sellPrice > 0 && _buyPrice > 0
                            ? (_buyPrice - _sellPrice).abs().toStringAsFixed(
                                _digits.clamp(0, 10).toInt(),
                              )
                            : '—',
                        isLive: _hasLiveQuote,
                        isClosed: _marketClosed,
                        isLoading: _quoteLoading,
                        onOpenQuotes: widget.onSelectPage != null
                            ? () {
                                AppHaptics.selectionClick();
                                Navigator.of(context).pop();
                                widget.onSelectPage!.call('Quotes');
                              }
                            : null,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'VOLUME (LOTS)',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.85,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [0.01, 0.05, 0.10, 0.50, 1.00].map((val) {
                          final active = (_lotSize - val).abs() < 0.000001;
                          return Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 8,
                                  ),
                                  backgroundColor: active
                                      ? _brokerBlue
                                      : Colors.transparent,
                                  foregroundColor: active
                                      ? Colors.white
                                      : cs.onSurface,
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
                                onPressed: _submitting
                                    ? null
                                    : () => setState(() {
                                        _lotSize = val;
                                        _volumeController.text = val
                                            .toStringAsFixed(2);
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
                        controller: _volumeController,
                        enabled: !_submitting,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                        ],
                        onChanged: (value) {
                          final parsed = double.tryParse(value.trim());
                          setState(() {
                            _lotSize =
                                (parsed != null &&
                                    parsed.isFinite &&
                                    parsed > 0)
                                ? parsed
                                : 0;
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
                                'Account: ${account.login} · Order will be sent to MT5.',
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
                      if (_orderStatusMessage != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: _orderStatusSuccess == true
                                ? (isDark
                                      ? const Color(0xFF123B2B)
                                      : const Color(0xFFE8F7EF))
                                : (isDark
                                      ? const Color(0xFF431F25)
                                      : const Color(0xFFFFEEEE)),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _orderStatusSuccess == true
                                  ? const Color(0xFF22A06B)
                                  : const Color(0xFFDC2626),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _orderStatusSuccess == true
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
                                  _orderStatusMessage!,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.35,
                                    fontWeight: FontWeight.w600,
                                    color: _orderStatusSuccess == true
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
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: _submitting
                                  ? null
                                  : () => unawaited(_submitMarketOrder('sell')),
                              child: Column(
                                children: [
                                  const Text(
                                    'SELL',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _sellDisplay,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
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
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              onPressed: _submitting
                                  ? null
                                  : () => unawaited(_submitMarketOrder('buy')),
                              child: Column(
                                children: [
                                  const Text(
                                    'BUY',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _buyDisplay,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _submitting ? null : _openPendingOrder,
                        icon: const Icon(LucideIcons.clock, size: 15),
                        label: const Text(
                          'Pending Order (Limit / Stop)',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ],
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

class _AccountSelectorItemRow extends StatelessWidget {
  const _AccountSelectorItemRow({required this.account});

  final BrokerAccount account;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final muted = cs.onSurfaceVariant;
    final groupLabel = account.groupAlias.isNotEmpty
        ? account.groupAlias
        : account.accountType;
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(LucideIcons.wallet, size: 15, color: cs.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${account.name} · #${account.login}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: cs.onSurface,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$groupLabel · ${account.balance}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: muted, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QuoteStatusBadge extends StatelessWidget {
  const _QuoteStatusBadge({
    required this.isLive,
    required this.isClosed,
    required this.isLoading,
  });

  final bool isLive;
  final bool isClosed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final (label, color) = isClosed
        ? ('CLOSED', const Color(0xFFE39A24))
        : isLive
        ? ('LIVE', const Color(0xFF10B981))
        : isLoading
        ? ('SYNCING', const Color(0xFF3989D6))
        : ('MT5', Theme.of(context).colorScheme.primary);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 9,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

class _MarketQuotePriceCard extends StatelessWidget {
  const _MarketQuotePriceCard({
    required this.sellDisplay,
    required this.buyDisplay,
    required this.spreadDisplay,
    required this.isLive,
    required this.isClosed,
    required this.isLoading,
    this.onOpenQuotes,
  });

  final String sellDisplay;
  final String buyDisplay;
  final String spreadDisplay;
  final bool isLive;
  final bool isClosed;
  final bool isLoading;
  final VoidCallback? onOpenQuotes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final muted = cs.onSurfaceVariant;
    final border = theme.dividerColor;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF17263D) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: border.withValues(alpha: 0.75)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'MARKET PRICE · QUOTES',
                style: TextStyle(
                  color: muted,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.75,
                ),
              ),
              const Spacer(),
              if (isLoading && !isLive)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: SizedBox(
                    width: 10,
                    height: 10,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: cs.primary,
                    ),
                  ),
                ),
              if (onOpenQuotes != null)
                InkWell(
                  onTap: onOpenQuotes,
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Quotes Page',
                          style: TextStyle(
                            color: cs.primary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          LucideIcons.arrowUpRight,
                          size: 11,
                          color: cs.primary,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SELL (BID)',
                      style: TextStyle(
                        color: muted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      sellDisplay,
                      style: const TextStyle(
                        color: Color(0xFFEF4444),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      isClosed ? 'STATUS' : 'SPREAD',
                      style: TextStyle(
                        color: muted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isClosed ? 'Closed' : spreadDisplay,
                      style: TextStyle(
                        color: isClosed
                            ? const Color(0xFFE39A24)
                            : cs.onSurface,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      'BUY (ASK)',
                      style: TextStyle(
                        color: muted,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      buyDisplay,
                      style: const TextStyle(
                        color: Color(0xFF3B82F6),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
