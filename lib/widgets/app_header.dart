part of '../main.dart';

class _AppHeader extends StatelessWidget implements PreferredSizeWidget {
  const _AppHeader({
    required this.title,
    this.onBack,
    this.onSelectPage,
  });

  final String title;
  final VoidCallback? onBack;
  final ValueChanged<String>? onSelectPage;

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
      builder: (_) => MarketSearchBottomSheet(onSelectPage: onSelectPage),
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
  const MarketSearchBottomSheet({super.key, this.onSelectPage});

  final ValueChanged<String>? onSelectPage;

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
  });

  final String symbol;
  final String name;
  final String category;
}

class _MarketSearchBottomSheetState extends State<MarketSearchBottomSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  final _searchController = TextEditingController();
  String _selectedCategory = 'All';
  String _query = '';

  static const List<_MarketSearchItem> _allMarkets = [
    _MarketSearchItem(
      symbol: 'XAUUSD',
      name: 'Gold vs US Dollar',
      category: 'Metals',
    ),
    _MarketSearchItem(
      symbol: 'EURUSD',
      name: 'Euro vs US Dollar',
      category: 'Forex',
    ),
    _MarketSearchItem(
      symbol: 'BTCUSD',
      name: 'Bitcoin vs US Dollar',
      category: 'Crypto',
    ),
    _MarketSearchItem(
      symbol: 'NAS100',
      name: 'US Tech 100 Index',
      category: 'Indices',
    ),
    _MarketSearchItem(
      symbol: 'GBPUSD',
      name: 'British Pound vs USD',
      category: 'Forex',
    ),
    _MarketSearchItem(
      symbol: 'USOIL',
      name: 'Crude Oil Cash (WTI)',
      category: 'Commodities',
    ),
    _MarketSearchItem(
      symbol: 'ETHUSD',
      name: 'Ethereum vs US Dollar',
      category: 'Crypto',
    ),
    _MarketSearchItem(
      symbol: 'USDJPY',
      name: 'US Dollar vs Japanese Yen',
      category: 'Forex',
    ),
    _MarketSearchItem(
      symbol: 'US30',
      name: 'Wall Street 30 Index',
      category: 'Indices',
    ),
    _MarketSearchItem(
      symbol: 'XAGUSD',
      name: 'Silver vs US Dollar',
      category: 'Metals',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..forward();
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _searchController.dispose();
    super.dispose();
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
      builder: (sheetContext) {
        final colors = Theme.of(sheetContext).colorScheme;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.symbol,
                          style: TextStyle(
                            color: colors.onSurface,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(LucideIcons.x, color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                  Text(item.name, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
                  const SizedBox(height: 8),
                  Text(
                    item.category.toUpperCase(),
                    style: TextStyle(color: colors.primary, fontSize: 10, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Live quotes and symbol-specific trade controls are not connected to this search yet.',
                    style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetContext);
                        widget.onSelectPage?.call('Trading Accounts');
                      },
                      icon: const Icon(LucideIcons.arrowRight, size: 17),
                      label: const Text('Open Trading Accounts'),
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
    // Keep the initial sheet compact; typing reveals the complete ranked set.
    final visibleActions = q.isEmpty
        ? filteredActions.take(8).toList()
        : filteredActions;
    final filtered = (q.isEmpty && _selectedCategory == 'All')
        ? <_MarketSearchItem>[]
        : _allMarkets.where((item) {
            final matchesCategory = _selectedCategory == 'All' || item.category == _selectedCategory;
            final searchable = '${item.symbol} ${item.name} ${item.category}'.toLowerCase();
            final marketWords = AppNavigationRegistry._normalizeSearchText(searchable)
                .split(' ')
                .where((word) => word.isNotEmpty)
                .toSet();
            final marketTerms = AppNavigationRegistry._normalizeSearchText(q)
                .split(' ')
                .where((word) => word.isNotEmpty);
            final matchesQuery = q.isEmpty || marketTerms.every((term) =>
                marketWords.any((word) => word == term || (term.length >= 2 && word.startsWith(term))));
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
                            for (final cat in const ['All', 'Forex', 'Metals', 'Commodities', 'Crypto', 'Indices'])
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
                                Expanded(child: Text('MARKETS', style: TextStyle(color: cs.onSurface, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .7))),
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
                                            Text(item.symbol, style: TextStyle(color: cs.onSurface, fontSize: 12.5, fontWeight: FontWeight.w800)),
                                            const SizedBox(height: 3),
                                            Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 10.5)),
                                          ])),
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
