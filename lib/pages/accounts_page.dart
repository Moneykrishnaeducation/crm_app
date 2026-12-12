part of '../main.dart';

class BrokerAccountsPage extends StatefulWidget {
  const BrokerAccountsPage({
    super.key,
    required this.onSelectPage,
    required this.accounts,
    required this.onAccountCreated,
    this.onDemoAccountCreated,
    required this.onAccountSelected,
    this.scrollController,
    this.isLoading = false,
    this.loadError,
    this.onRetry,
    this.onRefresh,
    this.onOpenQuotes,
    this.onSetPrimary,
    this.settingPrimaryLogin,
  });
  final ValueChanged<String> onSelectPage;
  final List<BrokerAccount> accounts;
  final ValueChanged<BrokerAccount> onAccountCreated;
  final ValueChanged<BrokerAccount>? onDemoAccountCreated;
  final ValueChanged<BrokerAccount> onAccountSelected;
  final ScrollController? scrollController;
  final bool isLoading;
  final String? loadError;
  final VoidCallback? onRetry;
  final Future<void> Function()? onRefresh;
  final ValueChanged<BrokerAccount>? onOpenQuotes;
  final ValueChanged<BrokerAccount>? onSetPrimary;
  final String? settingPrimaryLogin;
  @override
  State<BrokerAccountsPage> createState() => _BrokerAccountsPageState();
}

class _BrokerAccountsPageState extends State<BrokerAccountsPage> {
  static final List<BrokerAccount> _skeletonAccounts = List.generate(
    3,
    (i) => BrokerAccount(
      'Standard MT5',
      '8000${i + 1}2',
      '1:500',
      r'$15,250.00',
      r'$15,250.00',
      'Live MT5',
      groupName: 'Standard',
      accountType: 'Standard',
    ),
  );

  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _query = '';
  bool _showDemoAccounts = false;

  bool _isDemoAccount(BrokerAccount account) =>
      account.type.toLowerCase().contains('demo') ||
      account.accountType.toLowerCase() == 'demo';

  void _showDemoAccountCreateSheet() {
    final onCreated = widget.onDemoAccountCreated;
    if (onCreated == null) {
      showAppMessage('Demo account creation is unavailable.');
      return;
    }
    AppHaptics.selectionClick();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      isDismissible: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) => _CreateDemoAccountSheet(onCreated: onCreated),
    );
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final blue = dark ? const Color(0xFF60A5FA) : const Color(0xFF0C2B68);
    final surface = theme.colorScheme.surface;
    final fg = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final liveAccounts = widget.accounts.where(_isStandardLiveAccount).toList();
    final demoAccounts = widget.accounts.where(_isDemoAccount).toList();
    final isDemoSelected = _showDemoAccounts;
    final visibleColor = blue;
    final query = _query.trim().toLowerCase();
    final visibleAccounts = isDemoSelected ? demoAccounts : liveAccounts;
    final filtered = visibleAccounts.where((a) =>
      query.isEmpty || a.login.toLowerCase().contains(query) || a.name.toLowerCase().contains(query)
    ).toList();
    final totalEquity = liveAccounts.fold<double>(0, (sum, a) =>
      sum + (double.tryParse(a.equity.replaceAll(RegExp(r'[^0-9.-]'), '')) ?? 0));
    final totalDemoBalance = demoAccounts.fold<double>(
      0,
      (sum, account) =>
          sum +
          (double.tryParse(
                account.balance.replaceAll(RegExp(r'[^0-9.-]'), ''),
              ) ??
              0),
    );
    final bottomNavPadding = 116.0 + MediaQuery.paddingOf(context).bottom;

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: RefreshIndicator(
        onRefresh: widget.onRefresh ?? () async {},
        color: blue,
        backgroundColor: surface,
        child: CustomScrollView(
          controller: widget.scrollController,
          physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              sliver: SliverToBoxAdapter(
                child: Column(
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
                                isDemoSelected ? 'Demo Accounts' : 'Live Accounts',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: fg,
                                  fontSize: 19,
                                  height: 1.12,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.4,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                isDemoSelected
                                    ? 'Your simulated MT5 trading accounts'
                                    : 'Manage your live MT5 trading accounts',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: muted,
                                  fontSize: 9,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _AccountStatusBadge(
                          label: isDemoSelected ? 'DEMO' : 'LIVE',
                          color: isDemoSelected
                              ? blue
                              : const Color(0xFF16A34A),
                          icon: isDemoSelected
                              ? LucideIcons.flaskConical
                              : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _AccountSummaryPanel(
                      icon: isDemoSelected
                          ? LucideIcons.flaskConical
                          : LucideIcons.chartNoAxesColumnIncreasing,
                      title: isDemoSelected ? 'Demo Accounts' : 'Live Accounts',
                      count: (isDemoSelected
                              ? demoAccounts.length
                              : liveAccounts.length)
                          .toString(),
                      metricTitle: isDemoSelected
                          ? 'Virtual Balance'
                          : 'Total Equity',
                      metricValue: isDemoSelected
                          ? '\$${totalDemoBalance.toStringAsFixed(2)}'
                          : '\$${totalEquity.toStringAsFixed(2)}',
                      color: visibleColor,
                    ),
                    const SizedBox(height: 9),
                    _AccountSegmentControl(
                      child: Row(children: [
                        Expanded(flex: 6, child: _AccountSegmentButton(
                          label: isDemoSelected
                              ? 'Create Demo account'
                              : 'Create Live account',
                          selected: true,
                          selectedIcon: LucideIcons.plus,
                          onTap: isDemoSelected
                              ? _showDemoAccountCreateSheet
                              : () => _showOpenLiveAccountSheet(
                                  context,
                                  widget.onAccountCreated,
                                ),
                        )),
                        const SizedBox(width: 8),
                        Expanded(flex: 4, child: _AccountSegmentButton(
                          label: isDemoSelected ? 'Go Live' : 'Go Demo',
                          selected: false,
                          selectedIcon: isDemoSelected
                              ? Icons.circle
                              : LucideIcons.flaskConical,
                          onTap: () =>
                              setState(() => _showDemoAccounts = !isDemoSelected),
                        )),
                      ]),
                    ),
                    const SizedBox(height: 9),
                    _AccountSearchRow(
                      controller: _searchController,
                      query: _query,
                      onChanged: (value) {
                        _searchDebounce?.cancel();
                        _searchDebounce = Timer(const Duration(milliseconds: 200), () {
                          if (mounted) setState(() => _query = value);
                        });
                      },
                      onClear: () {
                        _searchDebounce?.cancel();
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      color: visibleColor,
                    ),
                    const SizedBox(height: 12),
                    if (widget.loadError != null && widget.accounts.isEmpty)
                      _AccountLoadError(message: widget.loadError!, onRetry: widget.onRetry)
                    else if (filtered.isEmpty &&
                        (!widget.isLoading || isDemoSelected))
                      isDemoSelected
                          ? _DemoEmptyState(
                              searching: _query.isNotEmpty,
                              onCreate: _showDemoAccountCreateSheet,
                              onClear: () {
                                _searchDebounce?.cancel();
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              color: visibleColor,
                            )
                          : _AccountEmptyState(
                              searching: _query.isNotEmpty,
                              onClear: () {
                                _searchDebounce?.cancel();
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            ),
                  ],
                ),
              ),
            ),
            if (widget.loadError == null &&
                (filtered.isNotEmpty ||
                    (!isDemoSelected &&
                        widget.isLoading &&
                        widget.accounts.isEmpty)))
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                sliver: SliverList.builder(
                  itemCount: !isDemoSelected &&
                          widget.isLoading &&
                          widget.accounts.isEmpty
                      ? _skeletonAccounts.length
                      : filtered.length,
                  itemBuilder: (context, index) {
                    final loadingSkeleton = !isDemoSelected &&
                        widget.isLoading &&
                        widget.accounts.isEmpty;
                    final account = loadingSkeleton ? _skeletonAccounts[index] : filtered[index];
                    return AppSkeletonizer(
                      enabled: loadingSkeleton,
                      child: _ReferenceAccountCard(
                        account: account,
                        onTap: () => widget.onAccountSelected(account),
                        onOpenQuotes: !loadingSkeleton &&
                                !_isDemoAccount(account) &&
                                widget.onOpenQuotes != null
                            ? () => widget.onOpenQuotes!(account)
                            : null,
                        onSetPrimary: !loadingSkeleton &&
                                !_isDemoAccount(account) &&
                                !account.isPrimary &&
                                widget.onSetPrimary != null
                            ? () => widget.onSetPrimary!(account)
                            : null,
                        isSettingPrimary:
                            widget.settingPrimaryLogin == account.login,
                        accentColor: blue,
                        statusLabel: _isDemoAccount(account) ? 'Demo' : 'Live',
                      ),
                    );
                  },
                ),
              ),
            SliverToBoxAdapter(child: SizedBox(height: bottomNavPadding)),
          ],
        ),
      ),
    );
  }
}

bool _isStandardLiveAccount(BrokerAccount account) {
  if (account.type != 'Live MT5') return false;
  final accountType = account.accountType.trim().toLowerCase();
  if (accountType.contains('standard')) return true;
  if (accountType.contains('vip') ||
      accountType.contains('ecn') ||
      accountType.contains('pro') ||
      accountType.contains('cent') ||
      accountType.contains('pamm') ||
      accountType.contains('mam')) {
    return false;
  }
  return accountType.isEmpty ||
      accountType == 'live' ||
      accountType == 'standard mt5';
}

void _showOpenLiveAccountSheet(
  BuildContext context,
  ValueChanged<BrokerAccount> onCreated,
) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    isDismissible: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black54,
    builder: (_) => _OpenLiveAccountSheet(onCreated: onCreated),
  );
}

class _AccountSummaryPanel extends StatelessWidget {
  const _AccountSummaryPanel({
    required this.icon,
    required this.title,
    required this.count,
    required this.metricTitle,
    required this.metricValue,
    required this.color,
  });

  final IconData icon;
  final String title;
  final String count;
  final String metricTitle;
  final String metricValue;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final radius = BorderRadius.circular(16);

    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: .12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      surface,
                      Color.alphaBlend(color.withValues(alpha: .075), surface),
                    ],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: CustomPaint(
                painter: _AccountSummaryWavePainter(color: color),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: color.withValues(alpha: .34), width: 1.15),
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, color: color, size: 19),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    flex: 5,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: muted,
                            fontSize: 8,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          count,
                          style: TextStyle(
                            color: foreground,
                            fontSize: 18,
                            height: 1,
                            fontWeight: FontWeight.w900,
                            letterSpacing: -.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    color: color.withValues(alpha: .28),
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    flex: 7,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          metricTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: muted,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            metricValue,
                            maxLines: 1,
                            style: TextStyle(
                              color: foreground,
                              fontSize: 16,
                              height: 1,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -.65,
                            ),
                          ),
                        ),
                      ],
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

class _AccountSummaryWavePainter extends CustomPainter {
  const _AccountSummaryWavePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final first = Path()
      ..moveTo(size.width * .62, size.height)
      ..cubicTo(
        size.width * .73, size.height * .78,
        size.width * .78, size.height * .95,
        size.width * .88, size.height * .62,
      )
      ..cubicTo(
        size.width * .94, size.height * .42,
        size.width * .97, size.height * .28,
        size.width, size.height * .31,
      )
      ..lineTo(size.width, size.height)
      ..close();

    final second = Path()
      ..moveTo(size.width * .72, size.height)
      ..cubicTo(
        size.width * .82, size.height * .83,
        size.width * .88, size.height * .91,
        size.width, size.height * .57,
      )
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(
      first,
      Paint()..color = color.withValues(alpha: .075),
    );
    canvas.drawPath(
      second,
      Paint()..color = color.withValues(alpha: .12),
    );
  }

  @override
  bool shouldRepaint(covariant _AccountSummaryWavePainter oldDelegate) =>
      oldDelegate.color != color;
}

class _AccountStatusBadge extends StatelessWidget {
  const _AccountStatusBadge({
    required this.label,
    required this.color,
    this.icon,
  });

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(color: color.withValues(alpha: .32)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon == null)
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          )
        else
          Icon(icon, color: color, size: 12),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 9,
            fontWeight: FontWeight.w800,
            letterSpacing: .3,
          ),
        ),
      ],
    ),
  );
}

class _AccountSegmentControl extends StatelessWidget {
  const _AccountSegmentControl({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = isDark
        ? const Color(0xFF60A5FA)
        : const Color(0xFF0C2B68);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF17243A) : const Color(0xFFF1F6FF),
        borderRadius: BorderRadius.circular(19),
        border: Border.all(
          color: isDark ? const Color(0xFF314766) : const Color(0xFFBFD7FA),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: isDark ? .08 : .10),
            blurRadius: 13,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _AccountSegmentButton extends StatelessWidget {
  const _AccountSegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedIcon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? selectedIcon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final blue = isDark
        ? const Color(0xFF60A5FA)
        : const Color(0xFF0C2B68);
    final textColor = isDark ? const Color(0xFFF8FAFC) : const Color(0xFF10213D);
    final inactiveSurface = isDark ? const Color(0xFF202F45) : Colors.white;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(15),
        splashColor: blue.withValues(alpha: .12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.symmetric(
            horizontal: selected ? 8 : 7,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(
                    colors: isDark
                        ? const [Color(0xFF3182F6), Color(0xFF0752D5)]
                        : const [Color(0xFF173A60), Color(0xFF0C2B68)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: selected ? null : inactiveSurface,
            borderRadius: BorderRadius.circular(14),
            border: selected
                ? Border.all(
                    color: (isDark
                            ? const Color(0xFF5B9BFF)
                            : const Color(0xFF0C2B68))
                        .withValues(alpha: .55),
                  )
                : Border.all(
                    color: isDark
                        ? const Color(0xFF344A67)
                        : const Color(0xFFE4ECF8),
                  ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: blue.withValues(alpha: .25),
                      blurRadius: 9,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: const Color(0xFF183B70).withValues(alpha: .06),
                      blurRadius: 7,
                      offset: const Offset(0, 2),
                    ),
                  ],
          ),
          child: Row(
            mainAxisAlignment: selected
                ? MainAxisAlignment.center
                : MainAxisAlignment.spaceEvenly,
            children: [
              if (selected) ...[
                Icon(
                  selectedIcon ?? LucideIcons.plus,
                  color: Colors.white,
                  size: 20,
                ),
                const SizedBox(width: 7),
              ] else ...[
                Icon(
                  selectedIcon ?? LucideIcons.arrowRight,
                  color: blue,
                  size: 19,
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: selected ? Colors.white : textColor,
                    fontSize: selected ? 10.5 : 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.15,
                  ),
                ),
              ),
              if (!selected) ...[
                const SizedBox(width: 3),
                Icon(
                  LucideIcons.arrowRight,
                  color: blue,
                  size: 17,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountSearchRow extends StatelessWidget {
  const _AccountSearchRow({required this.controller,required this.query,required this.onChanged,required this.onClear,required this.color});
  final TextEditingController controller;
  final String query;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final theme=Theme.of(context);
    final muted=theme.colorScheme.onSurfaceVariant;
    final surface=theme.colorScheme.surface;
    final border=theme.dividerColor.withValues(alpha:.8);
    return Row(children:[
      Expanded(child:TextField(
        controller:controller,onChanged:onChanged,style:TextStyle(color:theme.colorScheme.onSurface,fontSize:12),
        decoration:InputDecoration(
          hintText:'Search by name or account number',hintStyle:TextStyle(color:muted,fontSize:11),
          prefixIcon:Icon(LucideIcons.search,color:muted,size:18),
          suffixIcon:query.isEmpty?null:IconButton(onPressed:onClear,icon:Icon(LucideIcons.x,color:muted,size:16)),
          filled:true,fillColor:surface,isDense:true,contentPadding:const EdgeInsets.symmetric(vertical:11),
          enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(25),borderSide:BorderSide(color:border)),
          focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(25),borderSide:BorderSide(color:color,width:1.3)),
        ),
      )),
      const SizedBox(width:9),
      Container(width:42,height:40,decoration:BoxDecoration(color:surface,border:Border.all(color:border),borderRadius:BorderRadius.circular(20)),child:Icon(LucideIcons.slidersHorizontal,color:theme.colorScheme.onSurface,size:19)),
    ]);
  }
}

class _DemoEmptyState extends StatelessWidget {
  const _DemoEmptyState({required this.searching,required this.onCreate,required this.onClear,required this.color});
  final bool searching;
  final VoidCallback onCreate,onClear;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final theme=Theme.of(context);
    final muted=theme.colorScheme.onSurfaceVariant;
    return Container(
      padding:const EdgeInsets.fromLTRB(18,34,18,28),
      decoration:BoxDecoration(color:theme.colorScheme.surface,borderRadius:BorderRadius.circular(20),border:Border.all(color:theme.dividerColor.withValues(alpha:.8))),
      child:Column(children:[
        Container(width:66,height:66,decoration:BoxDecoration(color:color.withValues(alpha:.09),shape:BoxShape.circle),child:Icon(LucideIcons.flaskConical,color:color,size:29)),
        const SizedBox(height:14),
        Text(searching?'No matching demo accounts':'Demo Trading',style:TextStyle(color:theme.colorScheme.onSurface,fontSize:16,fontWeight:FontWeight.w800)),
        const SizedBox(height:6),
        Text(searching?'Try another account name or login ID.':'Practice and test your strategies with a demo account.',textAlign:TextAlign.center,style:TextStyle(color:muted,fontSize:11,height:1.5)),
        const SizedBox(height:17),
        SizedBox(width:double.infinity,height:47,child:FilledButton.icon(
          onPressed:searching?onClear:onCreate,
          style:FilledButton.styleFrom(backgroundColor:const Color(0xFF1D4ED8),foregroundColor:Colors.white,elevation:0,shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14))),
          icon:Icon(searching?LucideIcons.x:LucideIcons.plus,size:18),
          label:Text(searching?'Clear Search':'Create Demo Account',style:const TextStyle(fontSize:12,fontWeight:FontWeight.w800)),
        )),
        const SizedBox(height:8),
        Text('Demo trading only · No real-money transactions',style:TextStyle(color:muted,fontSize:9)),
      ]),
    );
  }
}

class _ReferenceAccountCard extends StatelessWidget {
  const _ReferenceAccountCard({
    required this.account,
    required this.onTap,
    this.accentColor = const Color(0xFF0875E8), this.statusLabel = 'Live',
    this.onOpenQuotes, this.onSetPrimary, this.isSettingPrimary = false,
  });

  final BrokerAccount account;
  final VoidCallback onTap;
  final Color accentColor;
  final String statusLabel;
  final VoidCallback? onOpenQuotes;
  final VoidCallback? onSetPrimary;
  final bool isSettingPrimary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    const gold = Color(0xFFFFC533);
    const green = Color(0xFF08B779);
    const red = Color(0xFFE45C68);
    final fg = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    final pnl = account.floatingPnl ?? 0;
    final pnlColor = pnl > 0 ? green : pnl < 0 ? red : fg;
    final border = theme.dividerColor.withValues(alpha: dark ? .72 : .85);

    Widget metric(String label, String value, Color valueColor) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: TextStyle(color: muted, fontSize: 9, fontWeight: FontWeight.w600)),
          const SizedBox(height: 5),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft,
            child: Text(value, style: TextStyle(color: valueColor, fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -.2))),
        ]),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Material(
        color: account.isPrimary ? Colors.white : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(19),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(19),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(19),
              border: Border.all(color: border, width: account.isPrimary ? 1.25 : 1),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: dark ? .13 : .035), blurRadius: 15, offset: const Offset(0, 5)),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(19),
              child: Stack(children: [
                Positioned(left: 0, top: 0, bottom: 0, width: 3,
                  child: ColoredBox(color: account.isPrimary ? gold : accentColor)),
                Positioned.fill(
                  child: CustomPaint(
                    painter: _AccountSummaryWavePainter(
                      color: account.isPrimary ? gold : accentColor,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(13, 12, 12, 11),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        width: 43, height: 43, padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: statusLabel == 'Demo'
                              ? const [Color(0xFF2563EB), Color(0xFF1E40AF)]
                              : const [Color(0xFF1B4E82), Color(0xFF102B4B)],
                            begin: Alignment.topLeft, end: Alignment.bottomRight),
                          borderRadius: BorderRadius.circular(13)),
                        child: Image.network('https://image.vtindex.com/Logo-img.png', fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => Image.asset('assets/images/vtindex_logo_img.png',
                            fit: BoxFit.contain, cacheWidth: 120, cacheHeight: 120,
                            errorBuilder: (context, error, stackTrace) => const Icon(LucideIcons.chartNoAxesColumnIncreasing, color: Color(0xFF39B5FF)))),
                      ),
                      const SizedBox(width: 11),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          if (account.isPrimary) const _AccountPill(label: 'PRIMARY', color: Color(0xFFFFF1C2), foreground: Color(0xFF916300)),
                        ]),
                        const SizedBox(height: 5),
                        Text(account.login, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: fg, fontSize: 15, height: 1, fontWeight: FontWeight.w900, letterSpacing: .1)),
                        const SizedBox(height: 4),
                        Text(account.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: muted, fontSize: 10.5, fontWeight: FontWeight.w600)),
                      ])),
                      const SizedBox(width: 4),
                      if (onSetPrimary != null || account.isPrimary)
                        IconButton(
                          tooltip: account.isPrimary ? 'Primary trading account' : 'Set as primary trading account',
                          onPressed: account.isPrimary || isSettingPrimary ? null : onSetPrimary,
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(width: 34, height: 38),
                          padding: EdgeInsets.zero,
                          icon: isSettingPrimary
                            ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 1.8))
                            : Icon(account.isPrimary ? Icons.star_rounded : Icons.star_outline_rounded,
                                color: account.isPrimary ? gold : muted, size: 21)),
                      Icon(LucideIcons.chevronRight, color: muted, size: 19),
                    ]),
                    const SizedBox(height: 12),
                    Container(height: 1, color: theme.dividerColor.withValues(alpha: .65)),
                    const SizedBox(height: 11),
                    Row(children: [
                      metric('Balance', account.balance, fg),
                      Container(width: 1, height: 34, color: theme.dividerColor),
                      metric('Equity', account.equity, fg),
                      Container(width: 1, height: 34, color: theme.dividerColor),
                      metric('Floating P/L', account.floatingPnl == null ? '—' :
                        '${pnl > 0 ? "+" : pnl < 0 ? "-" : ""}\$${pnl.abs().toStringAsFixed(2)}', pnlColor),
                    ]),
                    const SizedBox(height: 10),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: muted.withValues(alpha: .09), borderRadius: BorderRadius.circular(9)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(LucideIcons.gauge, color: muted, size: 11),
                          const SizedBox(width: 5),
                          Text(account.leverage, style: TextStyle(color: muted, fontSize: 9, fontWeight: FontWeight.w700)),
                        ])),
                      if (onOpenQuotes != null)
                        InkWell(
                          onTap: onOpenQuotes, borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: dark ? .20 : .09),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: accentColor.withValues(alpha: .30))),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(LucideIcons.candlestickChart, color: accentColor, size: 12),
                              const SizedBox(width: 5),
                              Text('Quotes', style: TextStyle(color: accentColor, fontSize: 10, fontWeight: FontWeight.w800)),
                            ]))),
                    ]),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Lightweight portfolio sparkline used by account cards and account details.
class _PortfolioLinePainter extends CustomPainter {
  const _PortfolioLinePainter({
    required this.values,
    required this.lineColor,
    required this.fillColor,
  });

  final List<double> values;
  final Color lineColor;
  final Color fillColor;

  static final Paint _fillPaint = Paint()..style = PaintingStyle.fill;
  static final Paint _linePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.8
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final Path _linePath = Path();
  static final Path _fillPath = Path();

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.width <= 0 || size.height <= 0) return;

    var minValue = values.first;
    var maxValue = values.first;
    for (final value in values) {
      if (value < minValue) minValue = value;
      if (value > maxValue) maxValue = value;
    }

    final range = maxValue - minValue;
    final safeRange = range == 0 ? 1.0 : range;
    _linePath.reset();
    _fillPath.reset();
    var lastX = 0.0;

    for (var index = 0; index < values.length; index++) {
      final x = size.width * index / (values.length - 1);
      final normalized = (values[index] - minValue) / safeRange;
      final y = size.height - (normalized * (size.height * 0.78)) -
          (size.height * 0.11);
      if (index == 0) {
        _linePath.moveTo(x, y);
      } else {
        _linePath.lineTo(x, y);
      }
      lastX = x;
    }

    _fillPath.addPath(_linePath, Offset.zero);
    _fillPath
      ..lineTo(lastX, size.height)
      ..lineTo(0, size.height)
      ..close();

    _fillPaint.color = fillColor;
    _linePaint.color = lineColor;

    canvas.drawPath(_fillPath, _fillPaint);
    canvas.drawPath(_linePath, _linePaint);
  }

  @override
  bool shouldRepaint(covariant _PortfolioLinePainter oldDelegate) {
    if (oldDelegate.lineColor != lineColor ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.values.length != values.length) {
      return true;
    }
    for (var index = 0; index < values.length; index++) {
      if (oldDelegate.values[index] != values[index]) return true;
    }
    return false;
  }
}

class _AccountLogoBadge extends StatelessWidget {
  const _AccountLogoBadge({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        color: const Color(0xFF163D70),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Image.network(
        'https://image.vtindex.com/Logo-img.png',
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => Image.asset(
          'assets/images/vtindex_logo_img.png',
          fit: BoxFit.contain,
          cacheWidth: 120,
          cacheHeight: 120,
          errorBuilder: (context, error, stackTrace) => const Icon(
            LucideIcons.chartNoAxesColumnIncreasing,
            color: Color(0xFF39B5FF),
          ),
        ),
      ),
    );
  }
}

class _AccountPill extends StatelessWidget {
  const _AccountPill({required this.label, required this.color, required this.foreground});
  final String label;
  final Color color;
  final Color foreground;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(18)),
    child: Text(label, style: TextStyle(color: foreground, fontSize: 10, fontWeight: FontWeight.w800)),
  );
}

class _AccountLoadError extends StatelessWidget {
  const _AccountLoadError({required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Column(
        children: [
          Icon(LucideIcons.wifiOff, color: theme.colorScheme.error, size: 28),
          const SizedBox(height: 12),
          Text(
            'Unable to load accounts',
            style: TextStyle(
              color: theme.colorScheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 11,
              height: 1.45,
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(LucideIcons.refreshCw, size: 15),
              label: const Text('Try again'),
            ),
          ],
        ],
      ),
    );
  }
}

class _AccountEmptyState extends StatelessWidget {
  const _AccountEmptyState({required this.searching, required this.onClear});
  final bool searching;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(18), border: Border.all(color: Theme.of(context).dividerColor)),
    child: Column(children: [
      Container(width: 52, height: 52, decoration: BoxDecoration(color: const Color(0xFFEFF5FC), borderRadius: BorderRadius.circular(16)), child: const Icon(LucideIcons.wallet, color: _brokerBlue, size: 23)),
      const SizedBox(height: 12),
      Text(searching ? 'No matching accounts' : 'No trading accounts yet', style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 14, fontWeight: FontWeight.w800)),
      const SizedBox(height: 5),
      Text(searching ? 'Try another account name or login ID.' : 'Open a live account to start managing your trading activity.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 10, height: 1.5)),
      const SizedBox(height: 14),
      if (searching) OutlinedButton(onPressed: onClear, child: const Text('Clear search')),
    ]),
  );
}

class BrokerAccount {
  const BrokerAccount(this.name, this.login, this.leverage, this.balance, this.equity, this.type, {
    this.server, this.currency = 'USD', this.floatingPnl,
    this.margin = 0, this.freeMargin = 0, this.marginLevel = 0, this.credit = 0,
    this.groupName = '', this.groupAlias = '', this.accountType = 'Standard', this.accountStatus = 'active', this.isMt5Connected = false, this.isPrimary = false,
    this.algoTradingEnabled = false, this.isCentAccount = false,
    this.equityHistory = const [], this.openPositions = const [], this.recentTrades = const [],
  });
  final String name, login, leverage, balance, equity, type;
  final String? server;
  final String currency, groupName, groupAlias, accountType, accountStatus;
  final double? floatingPnl;
  final bool isMt5Connected, isPrimary;
  final double margin, freeMargin, marginLevel, credit;
  final bool algoTradingEnabled, isCentAccount;
  final List<double> equityHistory;
  final List<BrokerOpenPosition> openPositions;
  final List<BrokerTradeRecord> recentTrades;

  BrokerAccount copyWith({
    String? name,
    String? login,
    String? leverage,
    String? balance,
    String? equity,
    String? type,
    String? server,
    String? currency,
    double? floatingPnl,
    double? margin,
    double? freeMargin,
    double? marginLevel,
    double? credit,
    String? groupName,
    String? groupAlias,
    String? accountType,
    String? accountStatus,
    bool? isMt5Connected,
    bool? isPrimary,
    bool? algoTradingEnabled,
    bool? isCentAccount,
    List<double>? equityHistory,
    List<BrokerOpenPosition>? openPositions,
    List<BrokerTradeRecord>? recentTrades,
  }) {
    return BrokerAccount(
      name ?? this.name,
      login ?? this.login,
      leverage ?? this.leverage,
      balance ?? this.balance,
      equity ?? this.equity,
      type ?? this.type,
      server: server ?? this.server,
      currency: currency ?? this.currency,
      floatingPnl: floatingPnl ?? this.floatingPnl,
      margin: margin ?? this.margin,
      freeMargin: freeMargin ?? this.freeMargin,
      marginLevel: marginLevel ?? this.marginLevel,
      credit: credit ?? this.credit,
      groupName: groupName ?? this.groupName,
      groupAlias: groupAlias ?? this.groupAlias,
      accountType: accountType ?? this.accountType,
      accountStatus: accountStatus ?? this.accountStatus,
      isMt5Connected: isMt5Connected ?? this.isMt5Connected,
      isPrimary: isPrimary ?? this.isPrimary,
      algoTradingEnabled: algoTradingEnabled ?? this.algoTradingEnabled,
      isCentAccount: isCentAccount ?? this.isCentAccount,
      equityHistory: equityHistory ?? this.equityHistory,
      openPositions: openPositions ?? this.openPositions,
      recentTrades: recentTrades ?? this.recentTrades,
    );
  }
}
class BrokerOpenPosition {
  const BrokerOpenPosition({required this.symbol, required this.side, required this.volume, required this.openPrice, required this.currentPrice, required this.profit});
  final String symbol, side, volume, openPrice, currentPrice;
  final double profit;
}
class BrokerTradeRecord {
  const BrokerTradeRecord({
    required this.symbol,
    required this.side,
    required this.volume,
    required this.closedAt,
    required this.profit,
    this.commission = 0,
    this.swap = 0,
  });
  final String symbol, side, volume, closedAt;
  final double profit, commission, swap;
}

class _AccountCredentialsPanel extends StatelessWidget {
  const _AccountCredentialsPanel({
    required this.accountNumber,
    required this.masterPassword,
    required this.investorPassword,
  });

  final String accountNumber;
  final String masterPassword;
  final String investorPassword;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final border = Theme.of(context).dividerColor;
    final muted = cs.onSurfaceVariant;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cs.primary.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: cs.primary.withValues(alpha: .25)),
        ),
        child: Row(children: [
          Icon(LucideIcons.sparkles, color: cs.primary, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(
            'Save these credentials now. The passwords will not be shown again after you close this sheet.',
            style: TextStyle(color: cs.onSurface, fontSize: 11, height: 1.45, fontWeight: FontWeight.w600),
          )),
        ]),
      ),
      const SizedBox(height: 18),
      _credentialSectionHeading('LOGIN CREDENTIALS', cs),
      const SizedBox(height: 10),
      _credentialRow('Account number', accountNumber, cs, border, muted),
      const SizedBox(height: 9),
      _credentialRow('Master password', masterPassword, cs, border, muted),
      const SizedBox(height: 9),
      _credentialRow('Investor password', investorPassword, cs, border, muted),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerRight,
        child: AppCopyButton(
          buttonLabel: 'Copy all credentials',
          label: 'Account credentials',
          value: 'Account number: $accountNumber\n'
              'Master password: $masterPassword\n'
              'Investor password: $investorPassword',
          size: 14,
        ),
      ),
    ]);
  }

  Widget _credentialRow(String label, String value, ColorScheme cs, Color border, Color muted) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 5, 11),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: border),
      ),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          SelectableText(value, style: TextStyle(color: cs.onSurface, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: .3)),
        ])),
        AppCopyButton(
          label: label,
          value: value,
          size: 16,
          color: cs.primary,
        ),
      ]),
    );
  }
}

Widget _credentialSectionHeading(String title, ColorScheme cs) => Row(children: [
  Text('03', style: TextStyle(color: cs.primary, fontSize: 10, fontWeight: FontWeight.w800)),
  const SizedBox(width: 8),
  Text(title, style: TextStyle(color: cs.onSurface, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
]);

String _generateAccountPassword() {
  const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  const lower = 'abcdefghijkmnopqrstuvwxyz';
  const digits = '23456789';
  const symbols = '!@#%';
  const characters = '$upper$lower$digits$symbols';
  final random = math.Random.secure();
  String pick(String from) => from[random.nextInt(from.length)];
  final password = <String>[
    pick(upper),
    pick(lower),
    pick(digits),
    pick(symbols),
    ...List.generate(12, (_) => pick(characters)),
  ]..shuffle(random);
  return password.join();
}

class _OpenLiveAccountSheet extends StatefulWidget {
  const _OpenLiveAccountSheet({required this.onCreated});
  final ValueChanged<BrokerAccount> onCreated;
  @override
  State<_OpenLiveAccountSheet> createState() => _OpenLiveAccountSheetState();
}

class _OpenLiveAccountSheetState extends State<_OpenLiveAccountSheet> {
  final _nameController = TextEditingController();
  String _group = 'Standard';
  String _leverage = '1:500';
  String? _accountNumber;
  String? _masterPassword;
  String? _investorPassword;
  bool _isCreating = false;
  List<Map<String, dynamic>> _tradeGroups = [];
  dynamic _selectedGroupId;

  bool get _accountCreated => _accountNumber != null;

  @override
  void initState() {
    super.initState();
    _fetchTradingGroups();
  }

  bool _groupsLoadFailed = false;

  Future<void> _fetchTradingGroups() async {
    if (mounted) setState(() => _groupsLoadFailed = false);
    try {
      final res = await AuthApi.instance.getTradingGroups(type: 'real');
      if (!mounted) return;
      final allGroups = (res['groups'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      // Trading account creation loads only standard type groups
      final standardGroups = allGroups.where((g) {
        final name = (g['name'] as String? ?? '').toLowerCase();
        final alias = (g['alias'] as String? ?? '').toLowerCase();
        return name.contains('standard') || alias.contains('standard');
      }).toList();
      final groups = standardGroups.isNotEmpty ? standardGroups : allGroups;
      if (groups.isNotEmpty) {
        setState(() {
          _tradeGroups = groups;
          _groupsLoadFailed = false;
          final standardGroup = groups.firstWhere(
            (g) {
              final alias = (g['alias'] as String? ?? '').toLowerCase();
              final name = (g['name'] as String? ?? '').toLowerCase();
              return alias.contains('standard') || name.contains('standard');
            },
            orElse: () => groups.firstWhere(
              (g) => g['is_default'] == true,
              orElse: () => groups.first,
            ),
          );
          _selectedGroupId = standardGroup['id'];
          final alias = standardGroup['alias'] as String?;
          final name = standardGroup['name'] as String?;
          _group = (alias != null && alias.isNotEmpty) ? alias : (name ?? 'Standard');
        });
      } else {
        setState(() {
          _group = 'Standard';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _groupsLoadFailed = true;
          _group = 'Standard';
        });
      }
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final cs = theme.colorScheme;
    final border = theme.dividerColor;
    final muted = cs.onSurfaceVariant;
    final screen = MediaQuery.sizeOf(context);
    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 560, maxHeight: screen.height * .92),
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                border: Border.all(color: border),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .34 : .12), blurRadius: 30, offset: const Offset(0, -8))],
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 2),
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(color: muted.withValues(alpha: .45), borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 12, 15),
              child: Row(children: [
                Container(width: 44, height: 44, decoration: BoxDecoration(color: cs.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(15)), child: Icon(_accountCreated ? LucideIcons.sparkles : LucideIcons.walletCards, color: cs.primary, size: 22)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_accountCreated ? 'Account Created' : 'Open Live Account', style: TextStyle(color: cs.onSurface, fontSize: 17, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                  Text(_accountCreated ? 'Your account credentials are ready' : 'Configure your new MT5 trading account', style: TextStyle(color: muted, fontSize: 11)),
                ])),
                IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: Icon(LucideIcons.x, color: muted, size: 19)),
              ]),
            ),
            Divider(height: 1, color: border),
            Flexible(child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: _accountCreated
                  ? _AccountCredentialsPanel(
                      accountNumber: _accountNumber!,
                      masterPassword: _masterPassword!,
                      investorPassword: _investorPassword!,
                    )
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _sectionHeading('ACCOUNT PROFILE', '01'),
                const SizedBox(height: 10),
                _fieldLabel('Account name'),
                const SizedBox(height: 6),
                TextField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  style: TextStyle(color: cs.onSurface, fontSize: 13, fontWeight: FontWeight.w600),
                  decoration: _inputDecoration('Enter account holder name', LucideIcons.userRound, cs, border, muted),
                ),
                const SizedBox(height: 18),
                _sectionHeading('TRADING CONFIGURATION', '02'),
                const SizedBox(height: 10),
                _fieldLabel('Trading group'),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: dark ? .45 : .55), borderRadius: BorderRadius.circular(13), border: Border.all(color: border)),
                  child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                    value: _group, isExpanded: true, dropdownColor: cs.surface,
                    icon: Icon(LucideIcons.chevronDown, color: muted, size: 18),
                    style: TextStyle(color: cs.onSurface, fontSize: 12, fontWeight: FontWeight.w600),
                    items: _tradeGroups.isNotEmpty
                        ? _tradeGroups.map((g) {
                            final label = (g['alias'] as String?)?.isNotEmpty == true
                                ? g['alias'] as String
                                : (g['name'] as String? ?? 'Standard');
                            return DropdownMenuItem<String>(value: label, child: Text(label));
                          }).toList()
                        : const [
                            DropdownMenuItem(value: 'Standard', child: Text('Standard')),
                          ],
                    onChanged: _tradeGroups.length > 1
                        ? (value) {
                            if (value != null) {
                              setState(() {
                                _group = value;
                                if (_tradeGroups.isNotEmpty) {
                                  final match = _tradeGroups.firstWhere(
                                    (g) => ((g['alias'] as String?)?.isNotEmpty == true ? g['alias'] : g['name']) == value,
                                    orElse: () => {},
                                  );
                                  _selectedGroupId = match['id'];
                                }
                              });
                            }
                          }
                        : null,
                  )),
                ),
                if (_groupsLoadFailed && _tradeGroups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Text(
                          'Unable to load live groups.',
                          style: TextStyle(color: cs.error, fontSize: 11),
                        ),
                        const SizedBox(width: 8),
                        InkWell(
                          onTap: _fetchTradingGroups,
                          child: Text(
                            'Retry',
                            style: TextStyle(
                              color: cs.primary,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                _fieldLabel('Leverage'),
                const SizedBox(height: 7),
                Row(children: [
                  for (final value in const ['1:100', '1:200', '1:500'])
                    Expanded(child: Padding(
                      padding: EdgeInsets.only(right: value == '1:500' ? 0 : 8),
                      child: InkWell(
                        onTap: () => setState(() => _leverage = value),
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: _leverage == value ? cs.primary.withValues(alpha: .10) : cs.surface,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: _leverage == value ? cs.primary : border, width: _leverage == value ? 1.5 : 1),
                          ),
                          alignment: Alignment.center,
                          child: Text(value, style: TextStyle(color: _leverage == value ? cs.primary : cs.onSurface, fontSize: 12, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    )),
                ]),

              ]),
            )),
            Divider(height: 1, color: border),
            Padding(
              padding: EdgeInsets.fromLTRB(18, 13, 18, 16 + MediaQuery.viewPaddingOf(context).bottom),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(height: 48, child: FilledButton.icon(
                  onPressed: _accountCreated
                      ? () => Navigator.pop(context)
                      : (_isCreating ? null : _createAccount),
                  style: FilledButton.styleFrom(backgroundColor: _brokerGold, foregroundColor: const Color(0xFF142238), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  icon: Icon(_accountCreated ? LucideIcons.check : LucideIcons.plus, size: 18),
                  label: Text(_accountCreated ? 'DONE' : (_isCreating ? 'CREATING...' : 'CREATE LIVE ACCOUNT'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .35)),
                )),
                const SizedBox(height: 9),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(LucideIcons.lockKeyhole, color: muted, size: 12),
                  const SizedBox(width: 5),
                  Flexible(child: Text(
                    _accountCreated
                        ? 'Preview credentials only; not valid for MT5 until provisioning is connected'
                        : 'Account provisioning is not connected in this preview',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 9),
                  )),
                ]),
              ]),
            ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionHeading(String title, String number) {
    final cs = Theme.of(context).colorScheme;
    return Row(children: [
      Text(number, style: TextStyle(color: cs.primary, fontSize: 10, fontWeight: FontWeight.w800)),
      const SizedBox(width: 8),
      Text(title, style: TextStyle(color: cs.onSurface, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
    ]);
  }

  Widget _fieldLabel(String value) => Text(value, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 11, fontWeight: FontWeight.w700));

  InputDecoration _inputDecoration(String hint, IconData icon, ColorScheme cs, Color border, Color muted) => InputDecoration(
    prefixIcon: Icon(icon, size: 17, color: muted),
    hintText: hint,
    hintStyle: TextStyle(color: muted, fontSize: 11),
    filled: true,
    fillColor: cs.surfaceContainerHighest.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .45 : .55),
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: border)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: cs.primary, width: 1.4)),
  );

  Future<void> _createAccount() async {
    final accountName = _nameController.text.trim();
    if (accountName.isEmpty) {
      showAppMessage('Enter an account name to continue.');
      return;
    }
    setState(() => _isCreating = true);
    final masterPassword = _generateAccountPassword();
    final investorPassword = _generateAccountPassword();

    try {
      final cleanLev = _leverage.contains(':') ? _leverage.split(':').last : _leverage;
      final groupVal = _selectedGroupId ?? _group;
      final res = await AuthApi.instance.createTradingAccount(
        accountName: accountName,
        leverage: cleanLev,
        group: groupVal,
        masterPassword: masterPassword,
        investorPassword: investorPassword,
        accountType: 'real',
      );
      final accData = res['account'] as Map<String, dynamic>?;
      final rawLogin = accData?['account_id'] ?? res['account_id'] ?? res['id'];
      final login = rawLogin?.toString().trim() ?? '';
      if (login.isEmpty) {
        throw const AuthApiException('Server did not return a valid account number.');
      }
      final serverMasterPass =
          accData?['master_password']?.toString() ?? masterPassword;
      final serverInvPass =
          accData?['investor_password']?.toString() ?? investorPassword;

      if (!mounted) return;
      final createdAcc = BrokerAccount(
        accountName,
        login,
        _leverage,
        r'$0.00',
        r'$0.00',
        'Live MT5',
        server: 'VTIndex-Live',
        currency: 'USD',
        groupName: _group,
        accountType: 'Standard',
      );
      widget.onCreated(createdAcc);
      setState(() {
        _isCreating = false;
        _accountNumber = login;
        _masterPassword = serverMasterPass;
        _investorPassword = serverInvPass;
      });
      unawaited(AppNotificationCenter.instance.sendNotification(
        title: 'Live Account Created (#$login)',
        body: 'Live MT5 account #$login has been created. Server: VTIndex-Live.',
        category: 'Trading',
        icon: LucideIcons.shieldCheck,
        isGold: true,
        sendToMobilePanel: true,
      ));
    } on AuthApiException catch (error) {
      if (!mounted) return;
      setState(() => _isCreating = false);
      showAppMessage('${error.message} Please try again.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _isCreating = false);
      showAppMessage('Unable to create live account. Check your connection and try again.');
    }
  }
}

class _DemoBalanceEntrySheet extends StatefulWidget {
  const _DemoBalanceEntrySheet({
    required this.operation,
    required this.account,
    required this.currentBalance,
    required this.onSubmit,
  });

  final String operation;
  final BrokerAccount account;
  final double currentBalance;
  final Future<String> Function(double amount) onSubmit;

  @override
  State<_DemoBalanceEntrySheet> createState() => _DemoBalanceEntrySheetState();
}

class _DemoBalanceEntrySheetState extends State<_DemoBalanceEntrySheet> {
  late final TextEditingController _amountController;
  String? _validationError;
  String? _requestError;
  bool _isSubmitting = false;
  bool _isSuccess = false;
  String _successMessage = '';

  bool get _isReset => widget.operation == 'reset';
  bool get _isAdd => widget.operation == 'add';

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController();
    _amountController.addListener(_refreshPreview);
  }

  @override
  void dispose() {
    _amountController.removeListener(_refreshPreview);
    _amountController.dispose();
    super.dispose();
  }

  void _refreshPreview() {
    if (mounted) setState(() => _validationError = null);
  }

  double? get _enteredAmount {
    if (_isReset) return 1000;
    final value = double.tryParse(_amountController.text.trim());
    if (value == null || !value.isFinite || value <= 0) return null;
    return value;
  }

  double? get _newBalance {
    final amount = _enteredAmount;
    if (amount == null) return null;
    return _isReset ? 1000 : widget.currentBalance + (_isAdd ? amount : -amount);
  }

  Future<void> _submit() async {
    if (_isSubmitting || _isSuccess) return;
    final amount = _enteredAmount;
    if (amount == null) { setState(() => _validationError = 'Enter a valid amount greater than zero.'); return; }
    if (!_isReset && !_isAdd && amount > widget.currentBalance) { setState(() => _validationError = 'The deduction cannot exceed the current balance.'); return; }
    if (_newBalance != null && _newBalance! < 0) { setState(() => _validationError = 'The resulting balance cannot be negative.'); return; }
    setState(() { _isSubmitting = true; _requestError = null; });
    try {
      final message = await widget.onSubmit(amount);
      if (!mounted) return;
      setState(() { _isSubmitting = false; _isSuccess = true; _successMessage = message; });
    } catch (error) {
      if (!mounted) return;
      setState(() { _isSubmitting = false; _requestError = error is AuthApiException ? error.message : 'The request failed. Please try again.'; });
    }
  }

  Widget _balanceResultRow(
    String label,
    String value,
    ColorScheme cs,
    Color muted, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: muted, fontSize: 10),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: valueColor ?? cs.onSurface,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final muted = cs.onSurfaceVariant;
    final border = theme.dividerColor;
    final screen = MediaQuery.sizeOf(context);
    final accent = _isReset
        ? const Color(0xFF3986E8)
        : _isAdd ? const Color(0xFF10A875) : const Color(0xFFE06B70);
    final title = _isReset ? 'Reset Demo Balance' : _isAdd ? 'Add Demo Balance' : 'Deduct Demo Balance';
    final subtitle = _isReset
        ? 'Restore this account to its default virtual balance.'
        : _isAdd ? 'Add virtual funds to this demo trading account.' : 'Remove virtual funds from this demo trading account.';
    final nextBalance = _newBalance;
    final displayTitle = _isSuccess
        ? (_isReset ? 'Balance Reset' : _isAdd ? 'Balance Added' : 'Balance Deducted')
        : title;

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 560, maxHeight: screen.height * .92),
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                border: Border.all(color: border),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: dark ? .34 : .12), blurRadius: 30, offset: const Offset(0, -8)),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 2),
                    child: Container(width: 38, height: 4, decoration: BoxDecoration(color: muted.withValues(alpha: .45), borderRadius: BorderRadius.circular(10))),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 12, 12, 14),
                    child: Row(
                      children: [
                        Container(
                          width: 44, height: 44,
                          decoration: BoxDecoration(color: accent.withValues(alpha: .13), borderRadius: BorderRadius.circular(15)),
                          child: Icon(_isReset ? LucideIcons.rotateCcw : _isAdd ? LucideIcons.plus : LucideIcons.minus, color: accent, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(displayTitle, style: TextStyle(color: cs.onSurface, fontSize: 16.5, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 3),
                          Text('Account #${widget.account.login}', style: TextStyle(color: muted, fontSize: 11)),
                        ])),
                        if (!_isSubmitting && !_isSuccess) IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(context), icon: Icon(LucideIcons.x, color: muted, size: 19)),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: border),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 17, 18, 18),
                      child: _isSuccess
                          ? Column(
                              children: [
                                const SizedBox(height: 10),
                                Container(width: 68, height: 68, decoration: BoxDecoration(color: const Color(0xFF10A875).withValues(alpha: .12), shape: BoxShape.circle), child: Icon(LucideIcons.checkCircle2, color: const Color(0xFF10A875), size: 38)),
                                const SizedBox(height: 15),
                                Text(displayTitle, textAlign: TextAlign.center, style: TextStyle(color: cs.onSurface, fontSize: 19, fontWeight: FontWeight.w900)),
                                const SizedBox(height: 7),
                                Text(_isReset ? 'The demo balance has been restored.' : _isAdd ? 'Virtual funds have been added successfully.' : 'Virtual funds have been deducted successfully.', textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11, height: 1.45)),
                                if (_successMessage.trim().isNotEmpty) ...[const SizedBox(height: 8), Text(_successMessage, textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 10, height: 1.35))],
                                const SizedBox(height: 20),
                                _balanceResultRow('Account', '#${widget.account.login}', cs, muted),
                                _balanceResultRow('Previous balance', widget.currentBalance.toStringAsFixed(2), cs, muted),
                                _balanceResultRow('Updated balance', (_isReset ? 1000.0 : widget.currentBalance + (_isAdd ? (_enteredAmount ?? 0) : -(_enteredAmount ?? 0))).toStringAsFixed(2), cs, muted, valueColor: const Color(0xFF10A875)),
                              ],
                            )
                          : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: .08),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: accent.withValues(alpha: .22)),
                            ),
                            child: Row(children: [
                              Icon(LucideIcons.info, color: accent, size: 18),
                              const SizedBox(width: 10),
                              Expanded(child: Text(subtitle, style: TextStyle(color: cs.onSurface, fontSize: 11, height: 1.4, fontWeight: FontWeight.w600))),
                            ]),
                          ),
                          const SizedBox(height: 18),
                          Text('CURRENT BALANCE', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
                          const SizedBox(height: 6),
                          Text(' ${widget.currentBalance.toStringAsFixed(2)}', style: TextStyle(color: cs.onSurface, fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: -.5)),
                          if (!_isReset) ...[
                            const SizedBox(height: 20),
                            Text(_isAdd ? 'AMOUNT TO ADD' : 'AMOUNT TO DEDUCT', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _amountController,
                              autofocus: true,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              style: TextStyle(color: cs.onSurface, fontSize: 17, fontWeight: FontWeight.w700),
                              decoration: InputDecoration(
                                prefixText: ' ',
                                hintText: '0.00',
                                filled: true,
                                fillColor: cs.surfaceContainerHighest.withValues(alpha: dark ? .28 : .42),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
                                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: border)),
                                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: accent, width: 1.5)),
                                errorText: _validationError,
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 20),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: dark ? .28 : .42), borderRadius: BorderRadius.circular(14), border: Border.all(color: border)),
                              child: Row(children: [
                                Icon(LucideIcons.rotateCcw, color: accent, size: 18),
                                const SizedBox(width: 10),
                                Expanded(child: Text('New balance after reset', style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600))),
                                Text('1,000.00', style: TextStyle(color: cs.onSurface, fontSize: 14, fontWeight: FontWeight.w900)),
                              ]),
                            ),
                          ],
                          if (!_isReset && nextBalance != null) ...[
                            const SizedBox(height: 16),
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: dark ? .28 : .42), borderRadius: BorderRadius.circular(14), border: Border.all(color: border)),
                              child: Row(children: [
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('NEW BALANCE PREVIEW', style: TextStyle(color: muted, fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: .7)),
                                  const SizedBox(height: 5),
                                  Text(' ${nextBalance.toStringAsFixed(2)}', style: TextStyle(color: nextBalance < 0 ? const Color(0xFFE06B70) : cs.onSurface, fontSize: 19, fontWeight: FontWeight.w900)),
                                ])),
                                Icon(_isAdd ? LucideIcons.trendingUp : LucideIcons.trendingDown, color: accent, size: 22),
                              ]),
                            ),
                          ],
                          if (_requestError != null)
                            Padding(padding: const EdgeInsets.only(top: 12), child: Text(_requestError!, style: const TextStyle(color: Color(0xFFE06B70), fontSize: 11))),
                          if (_isSubmitting)
                            const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator(minHeight: 2)),
                          if (_validationError != null && _isReset)
                            Padding(padding: const EdgeInsets.only(top: 10), child: Text(_validationError!, style: const TextStyle(color: Color(0xFFE06B70), fontSize: 11))),
                        ],
                      ),
                    ),
                  ),
                  Divider(height: 1, color: border),
                  Padding(
                    padding: EdgeInsets.fromLTRB(18, 13, 18, 16 + MediaQuery.viewPaddingOf(context).bottom),
                    child: _isSuccess
                        ? SizedBox(width: double.infinity, height: 48, child: FilledButton(
                            onPressed: () => Navigator.pop(context),
                            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF10A875), foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                            child: const Text('Done', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900)),
                          ))
                        : Row(children: [
                            Expanded(child: SizedBox(height: 46, child: OutlinedButton(
                              onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(foregroundColor: cs.onSurface, side: BorderSide(color: border), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
                              child: const Text('Cancel', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                            ))),
                            const SizedBox(width: 10),
                            Expanded(child: SizedBox(height: 46, child: FilledButton(
                              onPressed: _isSubmitting ? null : _submit,
                              style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: Colors.white, elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
                              child: _isSubmitting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : Text(_isReset ? 'Reset to 1,000' : _isAdd ? 'Add Funds' : 'Deduct Funds', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                            ))),
                          ]),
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

class _DemoBalanceActionsSheet extends StatelessWidget {
  const _DemoBalanceActionsSheet({
    required this.account,
    required this.onAction,
  });

  final BrokerAccount account;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final muted = cs.onSurfaceVariant;
    final border = theme.dividerColor;
    final screen = MediaQuery.sizeOf(context);

    Widget actionCard({
      required IconData icon,
      required Color color,
      required String title,
      required String subtitle,
      required String tag,
      required String operation,
    }) => Material(
      color: cs.surfaceContainerHighest.withValues(alpha: dark ? .28 : .42),
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        onTap: () => onAction(operation),
        borderRadius: BorderRadius.circular(15),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(color: cs.onSurface, fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(subtitle, style: TextStyle(color: muted, fontSize: 10, height: 1.3)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(tag, style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Icon(LucideIcons.chevronRight, color: muted, size: 17),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    return SafeArea(
      top: false,
      bottom: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 560, maxHeight: screen.height * .92),
          child: Container(
            width: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
              border: Border.all(color: border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: dark ? .34 : .12),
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
                      color: muted.withValues(alpha: .45),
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
                          color: const Color(0xFFD8A82E).withValues(alpha: .13),
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: const Icon(LucideIcons.wallet, color: Color(0xFFD8A82E), size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Demo Balance', style: TextStyle(color: cs.onSurface, fontSize: 16.5, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 3),
                            Text('Account #${account.login} · ${account.name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 11)),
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
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: cs.primary.withValues(alpha: .22)),
                          ),
                          child: Row(
                            children: [
                              Icon(LucideIcons.info, color: cs.primary, size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Choose how to adjust the virtual funds in this demo trading account. These actions do not affect live funds.',
                                  style: TextStyle(color: cs.onSurface, fontSize: 11, height: 1.4, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Text('01', style: TextStyle(color: cs.primary, fontSize: 10, fontWeight: FontWeight.w800)),
                            const SizedBox(width: 8),
                            Text('BALANCE FUNCTIONS', style: TextStyle(color: cs.onSurface, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
                          ],
                        ),
                        const SizedBox(height: 12),
                        actionCard(
                          icon: LucideIcons.rotateCcw,
                          color: const Color(0xFF3986E8),
                          title: 'Reset Balance',
                          subtitle: 'Restore the demo balance to the default amount',
                          tag: 'DEFAULT',
                          operation: 'reset',
                        ),
                        const SizedBox(height: 10),
                        actionCard(
                          icon: LucideIcons.plus,
                          color: const Color(0xFF10A875),
                          title: 'Add Balance',
                          subtitle: 'Increase available virtual trading funds',
                          tag: 'CREDIT',
                          operation: 'add',
                        ),
                        const SizedBox(height: 10),
                        actionCard(
                          icon: LucideIcons.minus,
                          color: const Color(0xFFE06B70),
                          title: 'Deduct Balance',
                          subtitle: 'Reduce available virtual trading funds',
                          tag: 'DEBIT',
                          operation: 'deduct',
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: border),
                Padding(
                  padding: EdgeInsets.fromLTRB(18, 13, 18, 16 + MediaQuery.viewPaddingOf(context).bottom),
                  child: SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: cs.onSurface,
                        side: BorderSide(color: border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      child: const Text('Close', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    ),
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

enum _SettingsView { menu, investorPassword, updateLeverage }
enum _PasswordStep { input, confirm, done }

class _BrokerAccountSettingsSheet extends StatefulWidget {
  const _BrokerAccountSettingsSheet({
    required this.account,
    this.onLeverageUpdated,
  });

  final BrokerAccount account;
  final ValueChanged<String>? onLeverageUpdated;

  @override
  State<_BrokerAccountSettingsSheet> createState() => _BrokerAccountSettingsSheetState();
}

class _BrokerAccountSettingsSheetState extends State<_BrokerAccountSettingsSheet> {
  _SettingsView _activeView = _SettingsView.menu;

  // Investor password state
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  String? _error;
  _PasswordStep _step = _PasswordStep.input;
  String? _savedPassword;

  // Leverage state
  late String _currentLeverage = widget.account.leverage;
  late String _selectedLeverage = widget.account.leverage;
  bool _leverageUpdated = false;
  bool _isSubmitting = false;

  static const List<String> _leverageOptions = [
    '1:50',
    '1:100',
    '1:200',
    '1:300',
    '1:400',
    '1:500',
  ];

  static const Map<String, String> _leverageMargins = {
    '1:50': '2% Margin',
    '1:100': '1% Margin',
    '1:200': '0.5% Margin',
    '1:300': '0.33% Margin',
    '1:400': '0.25% Margin',
    '1:500': '0.2% Margin',
  };

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _generatePassword() {
    final generated = _generateAccountPassword();
    setState(() {
      _passwordController.text = generated;
      _confirmController.text = generated;
      _obscurePassword = false;
      _obscureConfirm = false;
      _error = null;
    });
  }

  void _onContinue() {
    final pwd = _passwordController.text.trim();
    final confirm = _confirmController.text.trim();

    if (pwd.isEmpty) {
      setState(() => _error = 'Please enter a new investor password.');
      return;
    }
    if (pwd.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters long.');
      return;
    }
    if (pwd != confirm) {
      setState(() => _error = 'Passwords do not match. Please re-enter.');
      return;
    }

    setState(() {
      _savedPassword = pwd;
      _step = _PasswordStep.confirm;
      _error = null;
    });
  }

  Future<void> _onConfirm() async {
    if (_isSubmitting || _savedPassword == null) return;
    setState(() { _isSubmitting = true; _error = null; });
    try {
      final result = await AuthApi.instance.updateTradingAccountPassword(
        accountId: widget.account.login,
        newPassword: _savedPassword!,
      );
      if (result['success'] == false) {
        throw AuthApiException((result['message'] ?? result['error'] ?? 'Password update failed.').toString());
      }
      if (!mounted) return;
      setState(() { _step = _PasswordStep.done; _error = null; });
      unawaited(AppNotificationCenter.instance.sendNotification(
        title: 'Investor Password Updated (#${widget.account.login})',
        body: 'The investor password for account #${widget.account.login} was changed successfully.',
        category: 'Security',
        icon: LucideIcons.keyRound,
        isGold: true,
        sendToMobilePanel: true,
      ));
      showAppMessage((result['message'] ?? 'Investor password updated successfully.').toString());
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error is AuthApiException ? error.message : 'Unable to update the investor password. Please try again.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _onApplyLeverage() async {
    if (_isSubmitting) return;
    final leverageValue = _selectedLeverage.split(':').last;
    if (_selectedLeverage == _currentLeverage) {
      showAppMessage('Selected leverage is already active.');
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final result = await AuthApi.instance.updateTradingAccountLeverage(
        accountId: widget.account.login,
        leverage: leverageValue,
      );
      if (result['success'] == false) {
        throw AuthApiException((result['message'] ?? result['error'] ?? 'Leverage update failed.').toString());
      }
      if (!mounted) return;
      setState(() {
        _currentLeverage = _selectedLeverage;
        _leverageUpdated = true;
      });
      widget.onLeverageUpdated?.call(_selectedLeverage);
      unawaited(AppNotificationCenter.instance.sendNotification(
        title: 'Leverage Updated (#${widget.account.login})',
        body: 'Account #${widget.account.login} leverage changed to $_selectedLeverage.',
        category: 'Trading',
        icon: LucideIcons.scale,
        isGold: true,
        sendToMobilePanel: true,
      ));
      showAppMessage((result['message'] ?? 'Leverage updated successfully.').toString());
    } catch (error) {
      if (mounted) showAppMessage(error is AuthApiException ? error.message : 'Unable to update leverage. Please try again.');
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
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

    final isDone = _step == _PasswordStep.done;
    final isConfirm = _step == _PasswordStep.confirm;

    IconData headerIcon;
    Color headerIconColor;
    String headerTitle;
    String headerSubtitle;
    bool canGoBack;

    switch (_activeView) {
      case _SettingsView.menu:
        headerIcon = LucideIcons.settings;
        headerIconColor = _brokerGold;
        headerTitle = 'Account Settings';
        headerSubtitle = 'Account #${widget.account.login} (${widget.account.name})';
        canGoBack = false;
        break;
      case _SettingsView.investorPassword:
        headerIcon = isDone
            ? LucideIcons.shieldCheck
            : (isConfirm ? LucideIcons.shieldAlert : LucideIcons.keyRound);
        headerIconColor = isDone
            ? const Color(0xFF10B981)
            : (isConfirm ? const Color(0xFFD8A82E) : cs.primary);
        headerTitle = isDone
            ? 'Password Updated'
            : (isConfirm ? 'Confirm Password Change' : 'Change Investor Password');
        headerSubtitle = isDone
            ? 'Account #${widget.account.login} · Ready'
            : (isConfirm
                ? 'Review and confirm update for #${widget.account.login}'
                : 'MT5 Read-only access for #${widget.account.login}');
        canGoBack = !isDone;
        break;
      case _SettingsView.updateLeverage:
        if (_leverageUpdated) {
          headerIcon = LucideIcons.shieldCheck;
          headerIconColor = const Color(0xFF10B981);
          headerTitle = 'Leverage Updated';
          headerSubtitle = 'Account #${widget.account.login} · Active';
          canGoBack = false;
        } else {
          headerIcon = LucideIcons.scale;
          headerIconColor = const Color(0xFFD8A82E);
          headerTitle = 'Update Leverage';
          headerSubtitle = 'Account #${widget.account.login} · Current: $_currentLeverage';
          canGoBack = true;
        }
        break;
    }

    return SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 560, maxHeight: screen.height * .92),
            child: Container(
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: cs.surface,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
                border: Border.all(color: border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: dark ? .34 : .12),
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
                        color: muted.withValues(alpha: .45),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
                    child: Row(
                      children: [
                        if (canGoBack) ...[
                          IconButton(
                            tooltip: 'Back to Settings',
                            visualDensity: VisualDensity.compact,
                            onPressed: () {
                              if (_activeView == _SettingsView.investorPassword && _step == _PasswordStep.confirm) {
                                setState(() => _step = _PasswordStep.input);
                              } else {
                                setState(() => _activeView = _SettingsView.menu);
                              }
                            },
                            icon: Icon(LucideIcons.arrowLeft, color: cs.onSurface, size: 20),
                          ),
                          const SizedBox(width: 4),
                        ],
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: headerIconColor.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(15),
                          ),
                          child: Icon(headerIcon, color: headerIconColor, size: 22),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                headerTitle,
                                style: TextStyle(
                                  color: cs.onSurface,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                headerSubtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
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
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                      child: switch (_activeView) {
                        _SettingsView.menu => _buildMenuView(cs, border, muted, dark),
                        _SettingsView.investorPassword => switch (_step) {
                          _PasswordStep.input => _buildInputView(cs, border, muted, dark),
                          _PasswordStep.confirm => _buildConfirmView(cs, border, muted, dark),
                          _PasswordStep.done => _buildSuccessView(cs, border, muted),
                        },
                        _SettingsView.updateLeverage => _leverageUpdated
                            ? _buildLeverageSuccessView(cs, border, muted, dark)
                            : _buildLeverageInputView(cs, border, muted, dark),
                      },
                    ),
                  ),
                  Divider(height: 1, color: border),
                  Padding(
                    padding: EdgeInsets.fromLTRB(18, 13, 18, 16 + MediaQuery.viewPaddingOf(context).bottom),
                    child: _buildBottomActions(context, cs, border),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMenuView(ColorScheme cs, Color border, Color muted, bool dark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cs.primary.withValues(alpha: .22)),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.sparkles, color: cs.primary, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Manage security credentials and leverage parameters for MT5 Account #${widget.account.login}.',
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
        const SizedBox(height: 18),
        Row(
          children: [
            Text('01', style: TextStyle(color: cs.primary, fontSize: 10, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Text('ACCOUNT FUNCTIONS', style: TextStyle(color: cs.onSurface, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
          ],
        ),
        const SizedBox(height: 12),

        // Function 1: Change Investor Password
        _buildFunctionCard(
          cs: cs,
          border: border,
          muted: muted,
          dark: dark,
          icon: LucideIcons.keyRound,
          iconColor: cs.primary,
          title: 'Change Investor Password',
          subtitle: 'Set or update MT5 read-only access password',
          trailingText: 'Security',
          onTap: () => setState(() => _activeView = _SettingsView.investorPassword),
        ),

        const SizedBox(height: 12),

        // Function 2: Update Leverage
        _buildFunctionCard(
          cs: cs,
          border: border,
          muted: muted,
          dark: dark,
          icon: LucideIcons.scale,
          iconColor: const Color(0xFFD8A82E),
          title: 'Update Leverage',
          subtitle: 'Current: $_currentLeverage · Modify purchasing power & margin',
          trailingText: _currentLeverage,
          onTap: () => setState(() => _activeView = _SettingsView.updateLeverage),
        ),

        const SizedBox(height: 20),

        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: dark ? .35 : .45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.shieldCheck, size: 18, color: const Color(0xFF10B981)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Trading operations, floating P/L, and open positions are preserved during settings updates.',
                  style: TextStyle(color: muted, fontSize: 11, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFunctionCard({
    required ColorScheme cs,
    required Color border,
    required Color muted,
    required bool dark,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String trailingText,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? .18 : .04),
            offset: const Offset(0, 3),
            blurRadius: 8,
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: iconColor, size: 21),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: cs.onSurface,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: muted,
                          fontSize: 11,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: iconColor.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    trailingText,
                    style: TextStyle(
                      color: iconColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(LucideIcons.chevronRight, size: 17, color: muted),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeverageInputView(ColorScheme cs, Color border, Color muted, bool dark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: const Color(0xFFD8A82E).withValues(alpha: .10),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFD8A82E).withValues(alpha: .28)),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.info, color: Color(0xFFD8A82E), size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Changing your account leverage will adjust the margin requirements for all new positions.',
                  style: TextStyle(color: cs.onSurface, fontSize: 11, height: 1.4, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Current Leverage Tile
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: dark ? .35 : .45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.scale, size: 18, color: Color(0xFFD8A82E)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('CURRENT LEVERAGE', style: TextStyle(color: muted, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: .6)),
                    const SizedBox(height: 2),
                    Text(_currentLeverage, style: TextStyle(color: cs.onSurface, fontSize: 16, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: .14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF10B981).withValues(alpha: .30)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, color: Color(0xFF10B981), size: 7),
                    SizedBox(width: 5),
                    Text('ACTIVE', style: TextStyle(color: Color(0xFF10B981), fontSize: 10, fontWeight: FontWeight.w900)),
                  ],
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        Row(
          children: [
            Text('01', style: TextStyle(color: cs.primary, fontSize: 10, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Text('CHOOSE NEW LEVERAGE RATIO', style: TextStyle(color: cs.onSurface, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
          ],
        ),
        const SizedBox(height: 12),

        // Grid of leverage options
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _leverageOptions.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.1,
          ),
          itemBuilder: (context, index) {
            final option = _leverageOptions[index];
            final isSelected = option == _selectedLeverage;
            final isCurrent = option == _currentLeverage;
            final marginDesc = _leverageMargins[option] ?? '';

            return InkWell(
              onTap: () => setState(() => _selectedLeverage = option),
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected
                      ? _brokerGold.withValues(alpha: dark ? .15 : .10)
                      : cs.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected ? _brokerGold : border,
                    width: isSelected ? 1.8 : 1,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: _brokerGold.withValues(alpha: .18),
                            offset: const Offset(0, 3),
                            blurRadius: 8,
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Row(
                            children: [
                              Text(
                                option,
                                style: TextStyle(
                                  color: isSelected ? _brokerGold : cs.onSurface,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              if (isCurrent) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: muted.withValues(alpha: .15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text('Current', style: TextStyle(color: muted, fontSize: 8.5, fontWeight: FontWeight.w800)),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            marginDesc,
                            style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      isSelected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      color: isSelected ? _brokerGold : muted.withValues(alpha: .5),
                      size: 20,
                    ),
                  ],
                ),
              ),
            );
          },
        ),

        const SizedBox(height: 18),

        // Risk warning
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: dark ? .30 : .40),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(LucideIcons.alertTriangle, size: 15, color: Color(0xFFD8A82E)),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  'High leverage increases risk. Ensure your account margin is adequate before applying changes.',
                  style: TextStyle(color: muted, fontSize: 10.5, height: 1.35),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLeverageSuccessView(ColorScheme cs, Color border, Color muted, bool dark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: .15),
              shape: BoxShape.circle,
            ),
            child: const Icon(LucideIcons.checkCheck, color: Color(0xFF10B981), size: 30),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            'Leverage Successfully Updated',
            style: TextStyle(color: cs.onSurface, fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            'The new leverage ratio has been applied to account #${widget.account.login}.',
            style: TextStyle(color: muted, fontSize: 11),
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: dark ? .35 : .45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Column(
            children: [
              _summaryRow('Account Number', '#${widget.account.login}', cs, muted),
              Divider(height: 18, color: border.withValues(alpha: .5)),
              _summaryRow('Previous Leverage', widget.account.leverage, cs, muted),
              Divider(height: 18, color: border.withValues(alpha: .5)),
              _summaryRow('Active New Leverage', _selectedLeverage, cs, muted),
              Divider(height: 18, color: border.withValues(alpha: .5)),
              _summaryRow('Effective Margin', _leverageMargins[_selectedLeverage] ?? '', cs, muted),
              Divider(height: 18, color: border.withValues(alpha: .5)),
              _summaryRow('Status', 'Active & Applied', cs, muted),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildBottomActions(BuildContext context, ColorScheme cs, Color border) {
    switch (_activeView) {
      case _SettingsView.menu:
        return SizedBox(
          height: 48,
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: cs.onSurface,
              side: BorderSide(color: border),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            child: const Text('CLOSE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .35)),
          ),
        );
      case _SettingsView.investorPassword:
        switch (_step) {
          case _PasswordStep.input:
            return SizedBox(
              height: 48,
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _onContinue,
                style: FilledButton.styleFrom(
                  backgroundColor: _brokerGold,
                  foregroundColor: const Color(0xFF142238),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(LucideIcons.arrowRight, size: 18),
                label: const Text(
                  'CONTINUE',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .35),
                ),
              ),
            );
          case _PasswordStep.confirm:
            return Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: () => setState(() => _step = _PasswordStep.input),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: cs.onSurface,
                        side: BorderSide(color: border),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(LucideIcons.arrowLeft, size: 16),
                      label: const Text(
                        'CANCEL',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .35),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: _isSubmitting ? null : _onConfirm,
                      style: FilledButton.styleFrom(
                        backgroundColor: _brokerGold,
                        foregroundColor: const Color(0xFF142238),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(LucideIcons.check, size: 18),
                      label: Text(
                        _isSubmitting ? 'UPDATING...' : 'CONFIRM',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .35),
                      ),
                    ),
                  ),
                ),
              ],
            );
          case _PasswordStep.done:
            return SizedBox(
              height: 48,
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                icon: const Icon(LucideIcons.check, size: 18),
                label: const Text(
                  'DONE',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .35),
                ),
              ),
            );
        }
      case _SettingsView.updateLeverage:
        if (_leverageUpdated) {
          return SizedBox(
            height: 48,
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(LucideIcons.check, size: 18),
              label: const Text('DONE', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .35)),
            ),
          );
        }
        return Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _activeView = _SettingsView.menu),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: cs.onSurface,
                    side: BorderSide(color: border),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(LucideIcons.arrowLeft, size: 16),
                  label: const Text('BACK', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .35)),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: SizedBox(
                height: 48,
                child: FilledButton.icon(
                  onPressed: _isSubmitting ? null : _onApplyLeverage,
                  style: FilledButton.styleFrom(
                    backgroundColor: _brokerGold,
                    foregroundColor: const Color(0xFF142238),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(LucideIcons.check, size: 18),
                  label: Text(_isSubmitting ? 'UPDATING...' : 'CONFIRM LEVERAGE', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: .35)),
                ),
              ),
            ),
          ],
        );
    }
  }

  Widget _buildInputView(ColorScheme cs, Color border, Color muted, bool dark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: cs.primary.withValues(alpha: .08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: cs.primary.withValues(alpha: .22)),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.info, color: cs.primary, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'The investor password gives read-only access to view trades and performance. It cannot be used to open or close orders.',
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
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: dark ? .35 : .45),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.userRoundCheck, size: 17, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Account #${widget.account.login} (${widget.account.name})',
                  style: TextStyle(
                    color: cs.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                widget.account.type,
                style: TextStyle(
                  color: widget.account.type == 'Live MT5' ? const Color(0xFF10B981) : const Color(0xFF39B5FF),
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Text('01', style: TextStyle(color: cs.primary, fontSize: 10, fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Text('NEW INVESTOR PASSWORD', style: TextStyle(color: cs.onSurface, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8)),
          ],
        ),
        const SizedBox(height: 10),
        Text('New password', style: TextStyle(color: cs.onSurface, fontSize: 11, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        TextField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          style: TextStyle(color: cs.onSurface, fontSize: 13, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            prefixIcon: Icon(LucideIcons.lock, size: 17, color: muted),
            suffixIcon: IconButton(
              icon: Icon(_obscurePassword ? LucideIcons.eyeOff : LucideIcons.eye, size: 17, color: muted),
              onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
            ),
            hintText: 'Enter new investor password',
            hintStyle: TextStyle(color: muted, fontSize: 11),
            filled: true,
            fillColor: cs.surfaceContainerHighest.withValues(alpha: dark ? .45 : .55),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: border)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: cs.primary, width: 1.4)),
          ),
        ),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _generatePassword,
            icon: const Icon(LucideIcons.sparkles, size: 14),
            label: const Text('Generate Strong Password', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text('Confirm password', style: TextStyle(color: cs.onSurface, fontSize: 11, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        TextField(
          controller: _confirmController,
          obscureText: _obscureConfirm,
          style: TextStyle(color: cs.onSurface, fontSize: 13, fontWeight: FontWeight.w600),
          decoration: InputDecoration(
            prefixIcon: Icon(LucideIcons.lockKeyhole, size: 17, color: muted),
            suffixIcon: IconButton(
              icon: Icon(_obscureConfirm ? LucideIcons.eyeOff : LucideIcons.eye, size: 17, color: muted),
              onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
            ),
            hintText: 'Confirm new investor password',
            hintStyle: TextStyle(color: muted, fontSize: 11),
            filled: true,
            fillColor: cs.surfaceContainerHighest.withValues(alpha: dark ? .45 : .55),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: border)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide(color: cs.primary, width: 1.4)),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withValues(alpha: .12),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: .35)),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.alertCircle, color: Color(0xFFEF4444), size: 15),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Color(0xFFEF4444), fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildConfirmView(ColorScheme cs, Color border, Color muted, bool dark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFD8A82E).withValues(alpha: .10),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFD8A82E).withValues(alpha: .30)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.alertTriangle, color: Color(0xFFD8A82E), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Confirm Password Preview',
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Are you sure you want to change the investor password for account #${widget.account.login}? Any active read-only sessions will be disconnected.',
                      style: TextStyle(
                        color: cs.onSurface.withValues(alpha: .85),
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'SUMMARY OF CHANGES',
          style: TextStyle(color: cs.primary, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: .8),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: dark ? .35 : .45),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Column(
            children: [
              _summaryRow('Account Number', '#${widget.account.login}', cs, muted),
              Divider(height: 18, color: border.withValues(alpha: .5)),
              _summaryRow('Account Name', widget.account.name, cs, muted),
              Divider(height: 18, color: border.withValues(alpha: .5)),
              _summaryRow('Platform & Type', widget.account.type, cs, muted),
              Divider(height: 18, color: border.withValues(alpha: .5)),
              _summaryRow('Access Permission', 'Read-Only (Investor)', cs, muted),
              Divider(height: 18, color: border.withValues(alpha: .5)),
              _summaryRow('New Password', _savedPassword ?? '', cs, muted, isPassword: true),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Icon(LucideIcons.info, size: 15, color: muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tap "CONFIRM" to create this local preview. No MT5 password change will be submitted.',
                  style: TextStyle(color: muted, fontSize: 10.5, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value, ColorScheme cs, Color muted, {bool isPassword = false}) {
    return Row(
      children: [
        Text(label, style: TextStyle(color: muted, fontSize: 11, fontWeight: FontWeight.w600)),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            color: cs.onSurface,
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            fontFamily: isPassword ? 'monospace' : null,
          ),
        ),
      ],
    );
  }

  Widget _buildSuccessView(ColorScheme cs, Color border, Color muted) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: const Color(0xFF10B981).withValues(alpha: .15),
              shape: BoxShape.circle,
            ),
            child: const Icon(LucideIcons.checkCheck, color: Color(0xFF10B981), size: 30),
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            'Investor Password Preview Ready',
            style: TextStyle(color: cs.onSurface, fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            'This password is shown for preview only and has not been applied to MT5.',
            style: TextStyle(color: muted, fontSize: 11),
          ),
        ),
        const SizedBox(height: 20),
        _credentialRow('New investor password', _savedPassword ?? '', cs, border, muted),
      ],
    );
  }

  Widget _credentialRow(String label, String value, ColorScheme cs, Color border, Color muted) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 11, 5, 11),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: border),
      ),
      child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w700)),
          const SizedBox(height: 5),
          SelectableText(value, style: TextStyle(color: cs.onSurface, fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: .3)),
        ])),
        AppCopyButton(
          label: label,
          value: value,
          size: 16,
          color: cs.primary,
        ),
      ]),
    );
  }
}


class BrokerAccountDetailsPage extends StatefulWidget {
  const BrokerAccountDetailsPage({
    super.key,
    required this.account,
    required this.onBack,
    required this.onSelectPage,
    this.onSetPrimary,
    this.isSettingPrimary = false,
  });
  final BrokerAccount account;
  final VoidCallback onBack;
  final ValueChanged<String> onSelectPage;
  final VoidCallback? onSetPrimary;
  final bool isSettingPrimary;
  @override
  State<BrokerAccountDetailsPage> createState() => _BrokerAccountDetailsPageState();
}

class _BrokerAccountDetailsPageState extends State<BrokerAccountDetailsPage> {
  String _tab = 'Overview';
  String _range = '1W';
  late BrokerAccount _account = widget.account;
  List<Map<String, dynamic>> _livePositions = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _transactions = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _closedPositions = <Map<String, dynamic>>[];
  static const int _detailListPageSize = 20;
  static const int _historyPageSize = 10;
  int _visiblePositionCount = _detailListPageSize;
  int _historyPage = 1;
  bool _positionsLoading = false;
  bool _historyLoading = false;
  bool _historyHasMore = false;
  bool _closedPositionsLoading = false;
  String? _positionsError;
  String? _historyError;
  String? _closedPositionsError;
  final Set<String> _closingTickets = <String>{};
  int _positionsRequestId = 0;
  int _historyRequestId = 0;
  int _closedPositionsRequestId = 0;

  @override
  void initState() {
    super.initState();
    AppNotificationCenter.instance.portfolioPositionsNotifier.addListener(_applyLiveAccountSnapshot);
    _loadAccountData();
  }

  @override
  void dispose() {
    AppNotificationCenter.instance.portfolioPositionsNotifier.removeListener(_applyLiveAccountSnapshot);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant BrokerAccountDetailsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account.login != widget.account.login) {
      _account = widget.account;
      _livePositions = <Map<String, dynamic>>[];
      _transactions = <Map<String, dynamic>>[];
      _closedPositions = <Map<String, dynamic>>[];
      _visiblePositionCount = _detailListPageSize;
      _historyPage = 1;
      _historyHasMore = false;
      _loadAccountData();
    } else if (oldWidget.account != widget.account) {
      _account = widget.account;
    }
  }

  void _applyLiveAccountSnapshot() {
    final center = AppNotificationCenter.instance;
    if (!center.hasPortfolioSnapshot || !mounted) return;
    final login = _account.login;
    final rows = center.portfolioPositionsNotifier.value
        .where((row) => (row['_accountId'] ?? '').toString() == login)
        .toList(growable: false);
    final pnl = rows.fold<double>(
      0,
      (sum, row) => sum + _apiNumber(row['profit'] ?? row['pnl'] ?? row['floating_pnl']),
    );
    final balance = _detailMoneyNumber(_account.balance);
    final equity = balance + _account.credit + pnl;
    setState(() {
      _account = _account.copyWith(
        floatingPnl: pnl,
        equity: _apiMoney(equity, _account.currency),
        freeMargin: equity - _account.margin,
      );
      // Replace the REST position list with the account-scoped live snapshot.
      // An empty list is a valid snapshot when the account has no open trades.
      _livePositions = rows.map((row) => Map<String, dynamic>.from(row)).toList();
      _positionsLoading = false;
      _positionsError = null;
      _visiblePositionCount = _detailListPageSize;
    });
  }

  double _detailMoneyNumber(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString().replaceAll(RegExp(r'[^0-9.\\-]'), '') ?? '') ?? 0;
  }

  double _apiNumber(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _apiMoney(dynamic value, String currency) {
    final amount = _apiNumber(value);
    return '$currency ${amount.toStringAsFixed(2)}';
  }

  Future<void> _loadAccountData() async {
    _applyLiveAccountSnapshot();
    await Future.wait<void>([
      _loadOpenPositions(),
      _loadTradingHistory(),
      _loadClosedPositions(),
    ]);
  }

  int _daysForPerformanceRange([String? range]) {
    final selected = range ?? _range;
    final now = DateTime.now();
    return switch (selected) {
      '1D' => 1,
      '1W' => 7,
      '1M' => 30,
      '3M' => 90,
      'YTD' => now.difference(DateTime(now.year)).inDays + 1,
      _ => 365,
    };
  }

  Future<void> _loadClosedPositions({String? range}) async {
    final requestId = ++_closedPositionsRequestId;
    final targetLogin = _account.login;
    if (mounted) {
      setState(() {
        _closedPositionsLoading = true;
        _closedPositionsError = null;
      });
    }
    try {
      final positions = await AuthApi.instance.getClosedPositions(
        targetLogin,
        daysBack: _daysForPerformanceRange(range),
      );
      if (!mounted || requestId != _closedPositionsRequestId || _account.login != targetLogin) return;
      setState(() {
        _closedPositions = positions;
        _closedPositionsLoading = false;
      });
    } on AuthApiException catch (error) {
      if (!mounted || requestId != _closedPositionsRequestId || _account.login != targetLogin) return;
      setState(() {
        _closedPositionsLoading = false;
        _closedPositionsError = error.message;
      });
    } catch (error, stackTrace) {
      if (!mounted || requestId != _closedPositionsRequestId || _account.login != targetLogin) return;
      final accountLabel = targetLogin.length > 3
          ? '***${targetLogin.substring(targetLogin.length - 3)}'
          : '***';
      debugPrint(
        '[BrokerAccountDetails] Closed positions request failed '
        '(account=$accountLabel): $error\n$stackTrace',
      );
      setState(() {
        _closedPositionsLoading = false;
        _closedPositionsError = 'Unable to load closed positions. Try again.';
      });
    }
  }

  DateTime? _closedPositionTime(Map<String, dynamic> position) {
    final raw = (position['close_time'] ??
            position['time_close'] ??
            position['closeTime'] ??
            position['closed_at'] ??
            position['close_date'] ??
            position['date'] ??
            position['time'])
        ?.toString();
    if (raw == null || raw.isEmpty) return null;
    final normalized = raw.replaceFirstMapped(
      RegExp(r'^(\d{4})\.(\d{2})\.(\d{2})'),
      (match) => '${match[1]}-${match[2]}-${match[3]}',
    );
    return DateTime.tryParse(normalized)?.toUtc();
  }

  double _closedPositionProfit(Map<String, dynamic> position) =>
      parseFinancialNumber(position['profit'] ??
          position['net_profit'] ??
          position['pnl'] ??
          position['closed_profit']) ?? 0;

  Future<void> _loadOpenPositions() async {
    final requestId = ++_positionsRequestId;
    final targetLogin = _account.login;
    if (mounted) setState(() { _positionsLoading = true; _positionsError = null; });
    try {
      final positions = await AuthApi.instance.getOpenPositions(targetLogin);
      if (!mounted || requestId != _positionsRequestId || _account.login != targetLogin) return;
      if (AppNotificationCenter.instance.hasPortfolioSnapshot) {
        _applyLiveAccountSnapshot();
        return;
      }
      setState(() {
        _livePositions = positions;
        _visiblePositionCount = _detailListPageSize;
        _positionsLoading = false;
      });
    } on AuthApiException catch (error) {
      if (!mounted || requestId != _positionsRequestId || _account.login != targetLogin) return;
      setState(() { _positionsLoading = false; _positionsError = error.message; });
    } catch (_) {
      if (!mounted || requestId != _positionsRequestId || _account.login != targetLogin) return;
      setState(() {
        _positionsLoading = false;
        _positionsError = 'Unable to load open positions. Try again.';
      });
    }
  }

  Future<void> _loadTradingHistory({int? page}) async {
    final requestId = ++_historyRequestId;
    final targetLogin = _account.login;
    final targetPage = page ?? _historyPage;
    if (mounted) {
      setState(() {
        _historyLoading = true;
        _historyError = null;
        if (targetPage != _historyPage) _transactions = <Map<String, dynamic>>[];
        _historyPage = targetPage;
      });
    }
    try {
      final response = await AuthApi.instance.getUserTransactions(
        search: targetLogin,
        page: targetPage,
        pageSize: _historyPageSize,
      );
      var pageData = response;
      dynamic payload = response;
      var rows = const <dynamic>[];
      for (var depth = 0; depth < 4; depth++) {
        if (payload is List) {
          rows = payload;
          break;
        }
        if (payload is! Map) break;
        final map = payload.cast<String, dynamic>();
        pageData = map;
        final candidateRows = map['results'] ?? map['transactions'];
        if (candidateRows is List) {
          rows = candidateRows;
          break;
        }
        final data = map['data'];
        if (data is List) {
          rows = data;
          break;
        }
        payload = map['transactions'] ?? data ?? map['result'] ?? map['payload'];
      }
      final parsedRows = rows
          .whereType<Map>()
          .map((row) => row.cast<String, dynamic>())
          .toList();
      final nextPage = pageData['next'];
      final totalCount = int.tryParse(pageData['count']?.toString() ?? '');
      final hasMore = pageData.containsKey('next')
          ? nextPage != null && nextPage.toString().isNotEmpty
          : totalCount != null
          ? targetPage * _historyPageSize < totalCount
          : parsedRows.length == _historyPageSize;
      if (!mounted || requestId != _historyRequestId || _account.login != targetLogin) return;
      setState(() {
        _transactions = parsedRows.where((row) {
          final status = (row['status'] ?? '').toString().trim().toLowerCase();
          return status == 'approved' || status == 'rejected';
        }).toList();
        _historyHasMore = hasMore;
        _historyLoading = false;
      });
    } on AuthApiException catch (error) {
      if (!mounted || requestId != _historyRequestId || _account.login != targetLogin) return;
      setState(() { _historyLoading = false; _historyError = error.message; });
    } catch (_) {
      if (!mounted || requestId != _historyRequestId || _account.login != targetLogin) return;
      setState(() {
        _historyLoading = false;
        _historyError = 'Unable to load account history. Try again.';
      });
    }
  }

  Future<void> _confirmAndClosePosition(Map<String, dynamic> position) async {
    final ticket = (position['ticket'] ?? position['id'] ?? '').toString();
    if (ticket.isEmpty) {
      showAppMessage('This position does not include a valid MT5 ticket.');
      return;
    }
    final symbol = (position['symbol'] ?? 'this position').toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Close position?'),
        content: Text('You are about to close $symbol (ticket $ticket). This action will be sent to MT5 and cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Close position'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    AppHaptics.mediumImpact();
    setState(() => _closingTickets.add(ticket));
    try {
      final result = await AuthApi.instance.closePosition(
        accountId: _account.login,
        ticket: ticket,
      );
      if (!mounted) return;
      if (result['success'] == false) {
        throw AuthApiException(
          (result['message'] ?? 'MT5 could not close this position.').toString(),
        );
      }
      AppHaptics.lightImpact();
      showAppMessage((result['message'] ?? 'Position closed successfully.').toString(), type: AppFeedbackType.success);
      await _loadAccountData();
    } on AuthApiException catch (error) {
      AppHaptics.heavyImpact();
      if (mounted) showAppMessage(error.message, type: AppFeedbackType.error);
    } catch (_) {
      AppHaptics.heavyImpact();
      if (mounted) showAppMessage('Unable to close this position. Refresh and check its status before retrying.', type: AppFeedbackType.error);
    } finally {
      if (mounted) setState(() => _closingTickets.remove(ticket));
    }
  }

  void _showDemoBalanceActions() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) => _DemoBalanceActionsSheet(
        account: _account,
        onAction: (operation) {
          Navigator.of(context).pop();
          _manageDemoBalance(operation);
        },
      ),
    );
  }

  Future<void> _manageDemoBalance(String operation) async {
    final currentBalance = _apiNumber(_account.balance.replaceAll(RegExp(r'[^0-9.-]'), ''));
    await showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true,
      isDismissible: false, enableDrag: false,
      backgroundColor: Colors.transparent, barrierColor: Colors.black54,
      builder: (_) => _DemoBalanceEntrySheet(
        operation: operation, account: _account, currentBalance: currentBalance,
        onSubmit: (amount) async {
          final updatedBalance = operation == 'reset' ? 1000.0 : currentBalance + (operation == 'add' ? amount : -amount);
          final result = operation == 'reset'
              ? await AuthApi.instance.resetDemoAccountBalance(accountId: _account.login)
              : await AuthApi.instance.updateDemoAccountBalance(accountId: _account.login, balance: updatedBalance);
          if (result['success'] == false || result['status'] == 'error' || result['error'] != null) {
            throw AuthApiException((result['message'] ?? result['error'] ?? 'Unable to update demo balance.').toString());
          }
          if (!mounted) throw const AuthApiException('Account screen is no longer available.');
          final equity = updatedBalance +
              _account.credit +
              (_account.floatingPnl ?? 0);
          setState(() {
            _account = _account.copyWith(
              balance: _apiMoney(updatedBalance, _account.currency),
              equity: _apiMoney(equity, _account.currency),
              freeMargin: equity - _account.margin,
            );
          });
          return (result['message'] ?? '').toString();
        },
      ),
    );
  }

  String _money(double value) => (value < 0 ? '-' : '') + r'$' + value.abs().toStringAsFixed(2);

  void _showAccountSettings(BrokerAccount a) {
    showModalBottomSheet<void>(
      context: context, isScrollControlled: true, useSafeArea: true,
      backgroundColor: Colors.transparent, barrierColor: Colors.black54,
      builder: (_) => _BrokerAccountSettingsSheet(
        account: _account,
        onLeverageUpdated: (newLeverage) {
          setState(() {
            _account = _account.copyWith(leverage: newLeverage);
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = _account;
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    const navy = Color(0xFF071629);
    const panel = Color(0xFF101F34);
    final isLive = a.type == 'Live MT5';
    final accent = dark
        ? const Color(0xFF60A5FA)
        : const Color(0xFF0C2B68);
    const green = Color(0xFF08D879);
    const red = Color(0xFFFF6268);
    final neutralChartColor = dark ? const Color(0xFF75A9FF) : accent;
    final bg = dark ? navy : theme.scaffoldBackgroundColor;
    final surface = dark ? panel : Colors.white;
    final border = dark ? const Color(0xFF29415F) : const Color(0xFFDCE6F2);
    final fg = dark ? const Color(0xFFF5F7FC) : const Color(0xFF10213A);
    final muted = dark ? const Color(0xFFA9B9CE) : const Color(0xFF718096);
    final heroText = dark ? Colors.white : fg;
    final heroMuted = dark ? Colors.white.withValues(alpha: .70) : muted;
    final pnl = a.floatingPnl;
    final pnlColor = pnl == null ? muted : pnl >= 0 ? green : red;
    final cutoff = DateTime.now().toUtc().subtract(
      Duration(days: _daysForPerformanceRange()),
    );
    final closedRows = _closedPositions.where((position) {
      final closedAt = _closedPositionTime(position);
      return closedAt != null && !closedAt.isBefore(cutoff);
    }).toList()
      ..sort((a, b) => _closedPositionTime(a)!.compareTo(_closedPositionTime(b)!));
    var closedPnlTotal = 0.0;
    final closedPnlCurve = <double>[0];
    for (final position in closedRows) {
      closedPnlTotal += _closedPositionProfit(position);
      closedPnlCurve.add(closedPnlTotal);
    }
    final chartColor = closedPnlTotal > 0
        ? green
        : closedPnlTotal < 0
            ? red
            : neutralChartColor;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPadding = screenWidth < 360 ? 12.0 : 14.0;
    final bottomNavPadding = 116.0 + MediaQuery.paddingOf(context).bottom;
    final actionWidth = (screenWidth - horizontalPadding * 2 - 8) / 2;

    Widget infoCell(IconData icon, String label, String value) => Expanded(
      child: Row(children: [
        Icon(icon, color: accent, size: 17),
        const SizedBox(width: 7),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: muted, fontSize: 9, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w800)),
        ])),
      ]),
    );

    Widget action(IconData icon, String label, bool primary, VoidCallback onTap, double width) => SizedBox(
      width: width, height: 56,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: primary ? accent : surface,
          foregroundColor: primary ? Colors.white : fg,
          side: BorderSide(color: primary ? accent : border, width: 1),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 7),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: primary ? Colors.white : accent, size: 18), const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800))),
        ]),
      ),
    );

    Widget tab(String value) {
      final selected = _tab == value;
      return Expanded(child: Semantics(
        button: true, selected: selected, label: '$value tab',
        child: InkWell(
          onTap: () => setState(() => _tab = value),
          borderRadius: BorderRadius.circular(11),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160), height: 42,
            decoration: BoxDecoration(
              gradient: selected
                  ? LinearGradient(
                      colors: dark
                          ? const [Color(0xFF3182F6), Color(0xFF0752D5)]
                          : const [Color(0xFF173A60), Color(0xFF0C2B68)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: selected ? null : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: .20),
                        blurRadius: 7,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : const [],
            ),
            alignment: Alignment.center,
            child: Text(value, style: TextStyle(color: selected ? Colors.white : fg, fontSize: 10, fontWeight: FontWeight.w900)),
          ),
        ),
      ));
    }

    Widget stat(IconData icon, String label, String value, Color accent) => Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(15), border: Border.all(color: border)),
      child: Row(children: [
        Container(width: 32, height: 32, decoration: BoxDecoration(color: accent.withValues(alpha: .12), shape: BoxShape.circle), child: Icon(icon, color: accent, size: 16)),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 9, height: 1.2)),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: TextStyle(color: fg, fontSize: 13, fontWeight: FontWeight.w900))),
        ])),
      ]),
    );

    Widget sectionTitle(String title, {String? trailing}) => Row(children: [
      Expanded(child: Text(title, style: TextStyle(color: fg, fontSize: 14, fontWeight: FontWeight.w900, letterSpacing: -.2))),
      if (trailing != null) Text(trailing, style: TextStyle(color: muted, fontSize: 9, fontWeight: FontWeight.w700)),
    ]);

    Widget panelCard({required Widget child, EdgeInsets padding = const EdgeInsets.all(14)}) => Container(
      padding: padding,
      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: border)), 
      child: child,
    );

    return Container(
      color: bg,
      child: RefreshIndicator(
        onRefresh: _loadAccountData,
        color: accent,
        backgroundColor: Theme.of(context).colorScheme.surface,
        child: ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: EdgeInsets.fromLTRB(horizontalPadding, 8, horizontalPadding, bottomNavPadding),
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: dark
                    ? const [Color(0xFF061A38), Color(0xFF082B59), Color(0xFF04152F)]
                    : const [Color(0xFFF7FAFF), Color(0xFFFFFFFF), Color(0xFFEAF2FD)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: dark
                    ? const Color(0xFF36BDFB).withValues(alpha: .48)
                    : const Color(0xFFC9D8ED),
                width: 1.15,
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0875E8).withValues(alpha: dark ? .25 : .18),
                  blurRadius: 17,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -22,
                  top: 55,
                  child: Container(
                    width: 112,
                    height: 112,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          const Color(0xFF00B7FF).withValues(alpha: .16),
                          const Color(0xFF00B7FF).withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: -18,
                  bottom: 4,
                  child: Transform.rotate(
                    angle: -.22,
                    child: Container(
                      width: 115,
                      height: 2,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFF00C8FF).withValues(alpha: 0),
                            const Color(0xFF00C8FF).withValues(alpha: .65),
                            const Color(0xFFFFD34D).withValues(alpha: .85),
                          ],
                        ),
                        boxShadow: [
                          BoxShadow(color: const Color(0xFF00BFFF).withValues(alpha: .55), blurRadius: 9),
                        ],
                      ),
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 43,
                          height: 43,
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF123D73), Color(0xFF071A38)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: const Color(0xFF16BFFF).withValues(alpha: .75), width: 1.3),
                            boxShadow: [
                              BoxShadow(color: const Color(0xFF00BFFF).withValues(alpha: .20), blurRadius: 12),
                            ],
                          ),
                          child: const _AccountLogoBadge(size: 33),
                        ),
                        const SizedBox(width: 13),
                        Container(width: 1, height: 43, color: heroMuted.withValues(alpha: dark ? .25 : .35)),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                a.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: heroText,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -.25,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  Text(
                                    'ACCOUNT ID',
                                    style: TextStyle(
                                      color: heroMuted,
                                      fontSize: 8,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: .7,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: dark
                                            ? const Color(0xFF0D4A86).withValues(alpha: .75)
                                            : const Color(0xFFE8F1FC),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: dark
                                              ? const Color(0xFF19C8FF).withValues(alpha: .65)
                                              : const Color(0xFFB6CAE5),
                                        ),
                                        boxShadow: [
                                          BoxShadow(color: const Color(0xFF00BFFF).withValues(alpha: .16), blurRadius: 9),
                                        ],
                                      ),
                                      child: Text(
                                        a.login,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: heroText,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: .6,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: a.isPrimary || widget.isSettingPrimary
                              ? null
                              : widget.onSetPrimary,
                          tooltip: a.isPrimary
                              ? 'Primary trading account'
                              : widget.onSetPrimary == null
                              ? 'Not a primary trading account'
                              : 'Set as primary trading account',
                          visualDensity: VisualDensity.compact,
                          constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                          padding: EdgeInsets.zero,
                          icon: widget.isSettingPrimary
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.8,
                                  ),
                                )
                              : Icon(
                                  a.isPrimary
                                      ? Icons.star_rounded
                                      : Icons.star_outline_rounded,
                                  color: a.isPrimary
                                      ? const Color(0xFFFFD34D)
                                      : heroText.withValues(alpha: .85),
                                  size: 20,
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const SizedBox(height: 11),
                    const SizedBox(height: 11),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 13),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: dark
                              ? const [Color(0xFF102A4B), Color(0xFF0B1C32), Color(0xFF102B4D)]
                              : const [Color(0xFFFBFDFF), Color(0xFFF0F6FF), Color(0xFFFBFDFF)],
                        ),
                        borderRadius: BorderRadius.circular(17),
                        border: Border.all(
                          color: dark ? const Color(0xFF31577F) : const Color(0xFFD7E5F7),
                          width: 1.1,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: dark ? .16 : .09),
                            blurRadius: 17,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          Positioned(
                            right: -28,
                            top: -34,
                            child: Container(
                              width: 145,
                              height: 100,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: const Color(0xFFFFD34D).withValues(alpha: .22),
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(100),
                              ),
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  _AccountLogoBadge(size: 42),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          a.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: heroText,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: -.2,
                                          ),
                                        ),
                                        const SizedBox(height: 5),
                                        Row(
                                          children: [
                                            Text(
                                              'ACCOUNT ID',
                                              style: TextStyle(
                                                color: heroMuted,
                                                fontSize: 7,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: .8,
                                              ),
                                            ),
                                            const SizedBox(width: 7),
                                            Text(
                                              a.login,
                                              style: TextStyle(
                                                color: dark ? const Color(0xFFBBD8FF) : const Color(0xFF124A91),
                                                fontSize: 11,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: .35,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: a.isPrimary || widget.isSettingPrimary
                                        ? null
                                        : widget.onSetPrimary,
                                    tooltip: a.isPrimary
                                        ? 'Primary trading account'
                                        : widget.onSetPrimary == null
                                            ? 'Not a primary trading account'
                                            : 'Set as primary trading account',
                                    visualDensity: VisualDensity.compact,
                                    constraints: const BoxConstraints.tightFor(width: 34, height: 34),
                                    padding: EdgeInsets.zero,
                                    icon: widget.isSettingPrimary
                                        ? const SizedBox(
                                            width: 15,
                                            height: 15,
                                            child: CircularProgressIndicator(strokeWidth: 1.8),
                                          )
                                        : Icon(
                                            a.isPrimary ? Icons.star_rounded : Icons.star_outline_rounded,
                                            color: a.isPrimary ? const Color(0xFFFFC533) : heroMuted,
                                            size: 21,
                                          ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Container(
                                    width: 43,
                                    height: 43,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: const Color(0xFFFFD34D).withValues(alpha: dark ? .12 : .10),
                                      border: Border.all(
                                        color: const Color(0xFFFFD34D).withValues(alpha: .55),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.account_balance_wallet_rounded,
                                      color: Color(0xFFFFC533),
                                      size: 23,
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
                                              'TOTAL BALANCE',
                                              style: TextStyle(
                                                color: heroMuted,
                                                fontSize: 9,
                                                fontWeight: FontWeight.w900,
                                                letterSpacing: 1.15,
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                            Icon(Icons.info_outline_rounded, color: heroMuted, size: 13),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            a.balance,
                                            maxLines: 1,
                                            style: TextStyle(
                                              color: heroText,
                                              fontSize: 29,
                                              height: 1.05,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: -1.1,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: dark ? const Color(0xFF183A61) : const Color(0xFFE6F0FF),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: dark ? const Color(0xFF4778A9) : const Color(0xFFBBD2F1),
                                      ),
                                    ),
                                    child: Text(
                                      a.currency,
                                      style: TextStyle(
                                        color: heroText,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 15),
                              Container(height: 1, color: heroMuted.withValues(alpha: .18)),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 3,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF258BFF),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                        ),
                                        const SizedBox(width: 9),
                                        const Icon(Icons.layers_rounded, color: Color(0xFF258BFF), size: 24),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('EQUITY', style: TextStyle(color: heroMuted, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: .8)),
                                              const SizedBox(height: 4),
                                              FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                child: Text(
                                                  a.equity,
                                                  maxLines: 1,
                                                  style: TextStyle(color: heroText, fontSize: 16, fontWeight: FontWeight.w900),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Container(width: 1, height: 42, color: heroMuted.withValues(alpha: .2)),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 3,
                                          height: 48,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF11B98B),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                        ),
                                        const SizedBox(width: 9),
                                        const Icon(Icons.trending_up_rounded, color: Color(0xFF2998E8), size: 24),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text('FLOATING P/L', style: TextStyle(color: heroMuted, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: .55)),
                                              const SizedBox(height: 4),
                                              FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                child: Text(
                                                  pnl == null ? '—' : _money(pnl),
                                                  maxLines: 1,
                                                  style: TextStyle(
                                                    color: pnl == null
                                                        ? heroMuted
                                                        : pnl >= 0
                                                            ? (dark ? const Color(0xFF36DEA9) : const Color(0xFF078451))
                                                            : (dark ? const Color(0xFFFF7880) : const Color(0xFFC43B48)),
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w900,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),,
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (isLive) ...[
              action(LucideIcons.arrowDownToLine, 'Deposit', true, () => widget.onSelectPage('Deposit'), actionWidth),
              action(LucideIcons.arrowUpFromLine, 'Withdraw', false, () => widget.onSelectPage('Withdraw'), actionWidth),
              action(LucideIcons.arrowLeftRight, 'Transfer', false, () => widget.onSelectPage('Internal Transfer'), actionWidth),
            ] else
              action(LucideIcons.wallet, 'Demo Balance', false, _showDemoBalanceActions, actionWidth),
            action(LucideIcons.settings, 'Settings', false, () => _showAccountSettings(_account), actionWidth),
          ]),
          const SizedBox(height: 17),
          panelCard(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
            child: Row(
              children: [
                infoCell(LucideIcons.scale, 'Leverage', a.leverage),
                Container(width: 1, height: 34, color: border),
                const SizedBox(width: 14),
                infoCell(LucideIcons.coins, 'Currency', a.currency),
              ],
            ),
          ),
          const SizedBox(height: 13),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(15), border: Border.all(color: border)),
            child: Row(children: [tab('Overview'), tab('Trading Stats'), tab('History')]),
          ),
          const SizedBox(height: 13),
          if (_tab == 'Overview') ...[
            panelCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 34, height: 34, decoration: BoxDecoration(color: accent.withValues(alpha: .16), borderRadius: BorderRadius.circular(11)), child: Icon(LucideIcons.chartNoAxesCombined, color: accent, size: 18)),
                const SizedBox(width: 9),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Account performance', style: TextStyle(color: fg, fontSize: 14, fontWeight: FontWeight.w900)),
                  Text('Closed position P&L · $_range', style: TextStyle(color: muted, fontSize: 9)),
                ])),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                    color: (isLive ? green : accent).withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isLive ? 'LIVE ACCOUNT' : 'DEMO ACCOUNT',
                    style: TextStyle(
                      color: isLive ? green : accent,
                      fontSize: 9,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 13),
              Row(children: [
                Expanded(child: _performanceMetric('Balance', a.balance, fg, muted)),
                Expanded(child: _performanceMetric('Equity', a.equity, fg, muted)),
                Expanded(child: _performanceMetric('Floating P/L', pnl == null ? '—' : _money(pnl), pnlColor, muted)),
              ]),
              const SizedBox(height: 12),
              if (_closedPositionsLoading)
                const SizedBox(
                  height: 105,
                  child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else if (_closedPositionsError != null)
                SizedBox(
                  height: 105,
                  child: Center(
                    child: Text(
                      _closedPositionsError!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: red, fontSize: 10),
                    ),
                  ),
                )
              else if (closedPnlCurve.length > 1)
                LayoutBuilder(builder: (context, constraints) {
                  final chartHeight = (constraints.maxWidth * .30).clamp(92.0, 124.0);
                  return SizedBox(
                    height: chartHeight,
                    width: double.infinity,
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: const ValueKey('account_detail_performance_chart'),
                        painter: _PortfolioLinePainter(
                          values: closedPnlCurve,
                          lineColor: chartColor,
                          fillColor: chartColor.withValues(alpha: .10),
                        ),
                      ),
                    ),
                  );
                })
              else
                SizedBox(
                  height: 105,
                  child: Center(
                    child: Text(
                      'No positions closed in this period.',
                      style: TextStyle(color: muted, fontSize: 10),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Row(children: ['1D', '1W', '1M', '3M', 'YTD', 'All'].map((value) {
                final selected = _range == value;
                return Expanded(child: Semantics(button: true, selected: selected, label: '$value performance range', child: InkWell(
                  onTap: () {
                    if (_range == value) return;
                    setState(() => _range = value);
                    unawaited(_loadClosedPositions(range: value));
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    constraints: const BoxConstraints(minHeight: 40),
                    decoration: BoxDecoration(
                      color: selected ? accent.withValues(alpha: .12) : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      value,
                      style: TextStyle(
                        color: selected ? accent : muted,
                        fontSize: 10,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                      ),
                    ),
                  ),
                )));
              }).toList()),
            ])),
            const SizedBox(height: 13),
            Builder(builder: (context) {
              final openProfit = _livePositions.fold<double>(
                0, (sum, position) => sum + _apiNumber(position['profit']),
              );
              final openVolume = _livePositions.fold<double>(
                0, (sum, position) => sum + _apiNumber(position['volume']),
              );
              final buyCount = _livePositions.where((position) {
                final side = (position['type'] ?? position['side'] ?? '').toString().toLowerCase();
                return side == 'buy' || side == '0';
              }).length;
              final sellCount = _livePositions.where((position) {
                final side = (position['type'] ?? position['side'] ?? '').toString().toLowerCase();
                return side == 'sell' || side == '1';
              }).length;
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                sectionTitle('Trading snapshot', trailing: 'Live MT5 positions'),
                const SizedBox(height: 9),
                if (_positionsLoading && _livePositions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_positionsError != null && _livePositions.isEmpty)
                  Row(children: [
                    Expanded(child: Text(_positionsError!, style: TextStyle(color: red, fontSize: 10))),
                    TextButton(onPressed: _loadOpenPositions, child: const Text('Retry')),
                  ])
                else ...[
                  Row(children: [
                    Expanded(child: stat(LucideIcons.activity, 'Open positions', _livePositions.length.toString(), accent)),
                    const SizedBox(width: 9),
                    Expanded(child: stat(LucideIcons.wallet, 'Open volume', '${openVolume.toStringAsFixed(2)} lots', accent)),
                  ]),
                  const SizedBox(height: 9),
                  Row(children: [
                    Expanded(child: stat(LucideIcons.trendingUp, 'Buy positions', buyCount.toString(), green)),
                    const SizedBox(width: 9),
                    Expanded(child: stat(LucideIcons.trendingDown, 'Sell positions', sellCount.toString(), red)),
                  ]),
                  const SizedBox(height: 9),
                  Row(children: [
                    Expanded(child: stat(LucideIcons.walletCards, 'Floating P/L', _money(openProfit), openProfit >= 0 ? green : red)),
                    const SizedBox(width: 9),
                    Expanded(child: stat(LucideIcons.history, 'History records', _transactions.length.toString(), muted)),
                  ]),
                ],
              ]);
            }),
            const SizedBox(height: 13),
            panelCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              sectionTitle('Account information'),
              const SizedBox(height: 9),
              _detailInfoRow(context, LucideIcons.hash, 'Login ID', a.login, fg, muted, border, accent),
              _detailInfoRow(context, LucideIcons.gauge, 'Leverage', a.leverage, fg, muted, border, accent),
              _detailInfoRow(context, LucideIcons.coins, 'Currency', a.currency, fg, muted, border, accent),
              _detailInfoRow(context, LucideIcons.wallet, 'Used margin', _apiMoney(a.margin, a.currency), fg, muted, border, accent),
              _detailInfoRow(context, LucideIcons.wallet, 'Free margin', _apiMoney(a.freeMargin, a.currency), fg, muted, border, accent),
              _detailInfoRow(context, LucideIcons.gauge, 'Margin level', a.marginLevel > 0 ? '${a.marginLevel.toStringAsFixed(2)}%' : '—', fg, muted, border, accent),
              _detailInfoRow(context, LucideIcons.coins, 'Credit', _apiMoney(a.credit, a.currency), fg, muted, border, accent),
              _detailInfoRow(context, LucideIcons.shieldCheck, 'Account type', a.accountType.isEmpty ? 'Standard' : a.accountType, fg, muted, border, accent),
              _detailInfoRow(context, LucideIcons.settings, 'Algo trading', a.algoTradingEnabled ? 'Enabled' : 'Disabled', fg, muted, border, accent),
              _detailInfoRow(context, LucideIcons.shieldCheck, 'Account status', a.accountStatus, fg, muted, border, accent),
            ])),
          ] else if (_tab == 'Trading Stats') ...[
            Builder(builder: (context) {
              final openProfit = _livePositions.fold<double>(
                0, (sum, position) => sum + _apiNumber(position['profit']),
              );
              final openVolume = _livePositions.fold<double>(
                0, (sum, position) => sum + _apiNumber(position['volume']),
              );
              return Column(children: [
                Row(children: [
                  Expanded(child: stat(LucideIcons.activity, 'Open positions', _livePositions.length.toString(), accent)),
                  const SizedBox(width: 9),
                  Expanded(child: stat(LucideIcons.wallet, 'Open volume', '${openVolume.toStringAsFixed(2)} lots', fg)),
                ]),
                const SizedBox(height: 9),
                Row(children: [
                  Expanded(child: stat(LucideIcons.chartLine, 'Floating P/L', _money(openProfit), openProfit >= 0 ? green : red)),
                  const SizedBox(width: 9),
                  Expanded(child: stat(LucideIcons.info, 'History records', _transactions.length.toString(), muted)),
                ]),
              ]);
            }),
            const SizedBox(height: 13),
            panelCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: sectionTitle('Open positions', trailing: '${_livePositions.length} positions')),
                IconButton(
                  tooltip: 'Refresh positions',
                  onPressed: _positionsLoading ? null : _loadOpenPositions,
                  icon: _positionsLoading
                      ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(LucideIcons.refreshCw, size: 17),
                ),
              ]),
              if (_positionsError != null) ...[
                Text(_positionsError!, style: TextStyle(color: red, fontSize: 10)),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(onPressed: _loadOpenPositions, child: const Text('Retry')),
                ),
              ] else if (_positionsLoading && _livePositions.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 22),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_livePositions.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 17),
                  child: Center(child: Text('No open positions on this account.', style: TextStyle(color: muted, fontSize: 11))),
                )
              else ...[
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _livePositions.length < _visiblePositionCount
                      ? _livePositions.length
                      : _visiblePositionCount,
                  itemBuilder: (context, index) {
                    final position = _livePositions[index];
                    final ticket = (position['ticket'] ?? position['id'] ?? '').toString();
                  final symbol = (position['symbol'] ?? 'Unknown symbol').toString();
                  final side = (position['type'] ?? position['side'] ?? '').toString().toUpperCase();
                  final volume = _apiNumber(position['volume']).toStringAsFixed(2);
                  final openPrice = _apiNumber(position['open_price'] ?? position['price']).toString();
                  final currentPrice = _apiNumber(position['current_price'] ?? position['open_price'] ?? position['price']).toString();
                  final profit = _apiNumber(position['profit']);
                  final closing = _closingTickets.contains(ticket);
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Column(children: [
                      Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(symbol, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 3),
                          Text('$side • $volume lots • Ticket $ticket', style: TextStyle(color: muted, fontSize: 9)),
                          const SizedBox(height: 3),
                          Text('Open $openPrice  ·  Current $currentPrice', style: TextStyle(color: muted, fontSize: 9)),
                        ])),
                        const SizedBox(width: 8),
                        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text(_money(profit), style: TextStyle(color: profit >= 0 ? green : red, fontSize: 11, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          OutlinedButton(
                            onPressed: closing ? null : () => _confirmAndClosePosition(position),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: red,
                              side: BorderSide(color: red.withValues(alpha: .65)),
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                              minimumSize: const Size(0, 30),
                            ),
                            child: closing
                                ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Text('Close', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                          ),
                        ]),
                      ]),
                      const SizedBox(height: 9),
                      Container(height: 1, color: border),
                    ]),
                  );
                  },
                ),
                if (_visiblePositionCount < _livePositions.length)
                  Align(
                    alignment: Alignment.center,
                    child: TextButton(
                      onPressed: () => setState(() {
                        _visiblePositionCount = (_visiblePositionCount + _detailListPageSize)
                            .clamp(0, _livePositions.length).toInt();
                      }),
                      child: Text('Load more positions (${_livePositions.length - _visiblePositionCount} remaining)'),
                    ),
                  ),
              ],
            ])),
          ] else ...[
            panelCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: sectionTitle('Account history', trailing: '${_transactions.length} records')),
                IconButton(
                  tooltip: 'Refresh history',
                  onPressed: _historyLoading ? null : _loadTradingHistory,
                  icon: _historyLoading
                      ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(LucideIcons.refreshCw, size: 17),
                ),
              ]),
              if (_historyError != null) ...[
                Text(_historyError!, style: TextStyle(color: red, fontSize: 10)),
                Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _loadTradingHistory, child: const Text('Retry'))),
              ] else if (_historyLoading && _transactions.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 22), child: Center(child: CircularProgressIndicator()))
              else if (_transactions.isEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 17), child: Center(child: Text('No account transactions found for this period.', style: TextStyle(color: muted, fontSize: 10))))
              else ...[
                ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _transactions.length,
                  itemBuilder: (context, index) {
                    final tx = _transactions[index];
                    final type = (tx['transaction_type_display'] ??
                            tx['transaction_type'] ??
                            tx['transactionType'] ??
                            tx['type'] ??
                            'transaction')
                        .toString()
                        .replaceAll(RegExp(r'[_-]+'), ' ')
                        .toUpperCase();
                  final description = (tx['description'] ?? tx['source'] ?? '').toString();
                  final date = (tx['created_at'] ??
                          tx['createdAt'] ??
                          tx['created'] ??
                          tx['dateTime'] ??
                          tx['rawDate'] ??
                          tx['date'] ??
                          '')
                      .toString();
                  final status = (tx['status'] ?? '').toString();
                  final amount = _apiNumber(
                    tx['amount'] ??
                        tx['amountUSD'] ??
                        tx['amount_usd'] ??
                        tx['raw_amount'],
                  );
                  final isDeposit = type.contains('DEPOSIT');
                  final isWithdrawal = type.contains('WITHDRAW');
                  final isCreditIn = type.contains('CREDIT IN');
                  final isCreditOut = type.contains('CREDIT OUT');
                  final isIncoming =
                      isDeposit ||
                      isCreditIn ||
                      (type.contains('CREDIT') && !isCreditOut);
                  final amountColor = isDeposit
                      ? green
                      : isWithdrawal
                      ? red
                      : isCreditIn
                      ? (dark
                            ? const Color(0xFFFACC15)
                            : const Color(0xFFCA8A04))
                      : isCreditOut
                      ? (dark
                            ? const Color(0xFFFF7A45)
                            : const Color(0xFFC2410C))
                      : type.contains('CREDIT')
                      ? green
                      : fg;
                  final partialFlag = tx['partially_paid'] ?? tx['partiallyPaid'];
                  final isPartial = _isPartialPaymentFlag(partialFlag);
                  final receivedAmount = isPartial
                      ? parsePartialReceivedAmount(tx)
                      : amount;
                  return _detailTradeRow(
                    context,
                    type,
                    '${date.isEmpty ? '' : date} • ${status.toUpperCase()}${description.isEmpty ? '' : ' • $description'}',
                    receivedAmount == null
                        ? '—'
                        : '${isIncoming ? '+' : ''}${_money(receivedAmount)}',
                    amountColor,
                    fg, muted, border, accent,
                    requestedAmount: isPartial ? 'Req: ${_money(amount)}' : null,
                  );
                  },
                ),
              ],
              if (_historyError == null &&
                  (_historyPage > 1 || _historyHasMore))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: _historyLoading || _historyPage <= 1
                            ? null
                            : () => _loadTradingHistory(page: _historyPage - 1),
                        icon: const Icon(Icons.chevron_left_rounded),
                        label: const Text('Previous'),
                      ),
                      Text(
                        'Page $_historyPage',
                        style: TextStyle(
                          color: muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _historyLoading || !_historyHasMore
                            ? null
                            : () => _loadTradingHistory(page: _historyPage + 1),
                        icon: const Icon(Icons.chevron_right_rounded),
                        label: const Text('Next'),
                      ),
                    ],
                  ),
                ),
            ])),
          ],
        ],
        ),
      ),
    );
  }
}

Widget _performanceMetric(String label, String value, Color valueColor, Color muted) => Padding(
  padding: const EdgeInsets.only(right: 5),
  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(label, style: TextStyle(color: muted, fontSize: 9, fontWeight: FontWeight.w700)),
    const SizedBox(height: 5),
    FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Text(value, style: TextStyle(color: valueColor, fontSize: 12, fontWeight: FontWeight.w900))),
  ]),
);

Widget _detailInfoRow(BuildContext context, IconData icon, String label, String value, Color fg, Color muted, Color border, Color accent) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8),
  child: Column(children: [
    Row(children: [Icon(icon, color: accent, size: 16), const SizedBox(width: 10), Expanded(child: Text(label, style: TextStyle(color: muted, fontSize: 10))), Text(value, style: TextStyle(color: fg, fontSize: 10, fontWeight: FontWeight.w700))]),
    const SizedBox(height: 8),
    Container(height: 1, color: border),
  ]),
);

Widget _detailTradeRow(
  BuildContext context,
  String symbol,
  String detail,
  String profit,
  Color profitColor,
  Color fg,
  Color muted,
  Color border,
  Color accent, {
  String? requestedAmount,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 9),
  child: Column(children: [
    Row(children: [
      Container(width: 34, height: 34, decoration: BoxDecoration(color: accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)), child: Icon(LucideIcons.activity, color: accent, size: 17)),
      const SizedBox(width: 9),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(symbol, style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w800)),
        const SizedBox(height: 3),
        Text(detail, style: TextStyle(color: muted, fontSize: 8)),
      ])),
      if (requestedAmount == null)
        Text(profit, style: TextStyle(color: profitColor, fontSize: 11, fontWeight: FontWeight.w800))
      else
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(profit, style: TextStyle(color: profitColor, fontSize: 11, fontWeight: FontWeight.w800)),
                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF1D6),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'PARTIAL',
                    style: TextStyle(
                      color: Color(0xFFAE6B00),
                      fontSize: 7,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              requestedAmount,
              style: TextStyle(
                color: muted,
                fontSize: 8,
                decoration: TextDecoration.lineThrough,
              ),
            ),
          ],
        ),
    ]),
    const SizedBox(height: 9),
    Container(height: 1, color: border),
  ]),
);
