import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../services/auth_api.dart';

typedef MarketInsightsEmbedBuilder = Widget Function(
  BuildContext context,
  String html,
  double height,
);

class MarketInsightsPage extends StatelessWidget {
  const MarketInsightsPage({
    super.key,
    this.loadMarketSessions,
    this.embedBuilder,
  });

  final Future<List<Map<String, dynamic>>> Function()? loadMarketSessions;
  final MarketInsightsEmbedBuilder? embedBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = _MarketInsightsColors.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: DefaultTabController(
        length: 4,
        initialIndex: 1,
        child: Column(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.card,
                border: Border(bottom: BorderSide(color: colors.border)),
              ),
              child: Material(
                color: Colors.transparent,
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelColor: colors.blue,
                  unselectedLabelColor: colors.muted,
                  indicatorColor: colors.blue,
                  indicatorWeight: 2,
                  dividerHeight: 0,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                  labelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: const [
                    Tab(text: 'Analytics'),
                    Tab(text: 'Financial Calendar'),
                    Tab(text: 'Events'),
                    Tab(text: 'Market Timing'),
                  ],
                ),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _AnalyticsTab(colors: colors, embedBuilder: embedBuilder),
                  _FinancialCalendarTab(
                    colors: colors,
                    embedBuilder: embedBuilder,
                  ),
                  _EventsTab(colors: colors, embedBuilder: embedBuilder),
                  _MarketTimingTab(
                    colors: colors,
                    loadSessions: loadMarketSessions,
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

class _AnalyticsTab extends StatefulWidget {
  const _AnalyticsTab({required this.colors, this.embedBuilder});

  final _MarketInsightsColors colors;
  final MarketInsightsEmbedBuilder? embedBuilder;

  @override
  State<_AnalyticsTab> createState() => _AnalyticsTabState();
}

class _AnalyticsTabState extends State<_AnalyticsTab>
    with AutomaticKeepAliveClientMixin {
  static const _popularSymbols = <String>[
    'OANDA:XAUUSD',
    'OANDA:EURUSD',
    'BINANCE:BTCUSDT',
    'FOREXCOM:NSXUSD',
  ];

  final _symbolController = TextEditingController();
  String _symbol = _popularSymbols.first;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _symbolController.dispose();
    super.dispose();
  }

  void _applySymbol() {
    final value = _symbolController.text.trim().toUpperCase();
    if (value.isEmpty) return;
    final resolved = value.contains(':')
        ? value
        : value.endsWith('USDT')
        ? 'BINANCE:$value'
        : RegExp(r'^[A-Z]{6}$').hasMatch(value)
        ? 'OANDA:$value'
        : 'NASDAQ:$value';
    setState(() {
      _symbol = resolved;
      _symbolController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = widget.colors;
    final isDark = colors.isDark;
    final bottomNavPadding = 112.0 + MediaQuery.paddingOf(context).bottom;
    final chipSymbols = <String>[
      ..._popularSymbols,
      if (!_popularSymbols.contains(_symbol)) _symbol,
    ];

    return ListView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, bottomNavPadding),
      children: [
        _SectionHeading(
          title: 'Market analysis',
          subtitle: 'TradingView technical analysis for the selected symbol',
          colors: colors,
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final symbol in chipSymbols)
              ChoiceChip(
                label: Text(symbol.split(':').last),
                selected: _symbol == symbol,
                onSelected: (_) => setState(() => _symbol = symbol),
                selectedColor: colors.blue.withValues(alpha: 0.14),
                labelStyle: TextStyle(
                  color: _symbol == symbol ? colors.blue : colors.text,
                  fontWeight: FontWeight.w600,
                ),
                side: BorderSide(color: colors.border),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _symbolController,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) => _applySymbol(),
                decoration: InputDecoration(
                  hintText: 'Search ticker (e.g. AAPL or NASDAQ:AAPL)',
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  filled: true,
                  fillColor: colors.card,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: colors.border),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: _applySymbol,
              tooltip: 'Apply symbol',
              icon: const Icon(LucideIcons.arrowRight),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _buildTradingViewEmbed(
          context,
          colors: colors,
          height: 520,
          html: _technicalAnalysisHtml(_symbol, isDark: isDark),
          builder: widget.embedBuilder,
          captureGestures: true,
          key: ValueKey('analysis-${colors.isDark}'),
        ),
      ],
    );
  }
}

class _FinancialCalendarTab extends StatefulWidget {
  const _FinancialCalendarTab({required this.colors, this.embedBuilder});

  final _MarketInsightsColors colors;
  final MarketInsightsEmbedBuilder? embedBuilder;

  @override
  State<_FinancialCalendarTab> createState() => _FinancialCalendarTabState();
}

class _FinancialCalendarTabState extends State<_FinancialCalendarTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final bottomNavPadding = 112.0 + MediaQuery.paddingOf(context).bottom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: _SectionHeading(
            title: 'Economic Calendar',
            subtitle:
                'Global financial announcements, rate decisions, and economic releases',
            colors: widget.colors,
          ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, bottomNavPadding),
            child: _buildTradingViewEmbed(
              context,
              colors: widget.colors,
              html: _economicCalendarHtml(isDark: widget.colors.isDark),
              builder: widget.embedBuilder,
              captureGestures: true,
              key: ValueKey('calendar-${widget.colors.isDark}'),
            ),
          ),
        ),
      ],
    );
  }
}

class _EventsTab extends StatefulWidget {
  const _EventsTab({required this.colors, this.embedBuilder});

  final _MarketInsightsColors colors;
  final MarketInsightsEmbedBuilder? embedBuilder;

  @override
  State<_EventsTab> createState() => _EventsTabState();
}

class _EventsTabState extends State<_EventsTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final bottomNavPadding = 112.0 + MediaQuery.paddingOf(context).bottom;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: _SectionHeading(
            title: 'Market Events',
            subtitle: 'Live market headlines and symbol updates',
            colors: widget.colors,
          ),
        ),
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, bottomNavPadding),
            child: _buildTradingViewEmbed(
              context,
              colors: widget.colors,
              html: _marketTimelineHtml(isDark: widget.colors.isDark),
              builder: widget.embedBuilder,
              captureGestures: true,
              key: ValueKey('events-${widget.colors.isDark}'),
            ),
          ),
        ),
      ],
    );
  }
}

Widget _buildTradingViewEmbed(
  BuildContext context, {
  required _MarketInsightsColors colors,
  double? height,
  required String html,
  required MarketInsightsEmbedBuilder? builder,
  bool captureGestures = false,
  required Key key,
}) {
  if (builder != null) {
    return builder(context, html, height ?? MediaQuery.sizeOf(context).height);
  }
  return _TradingViewEmbed(
    key: key,
    height: height,
    colors: colors,
    html: html,
    captureGestures: captureGestures,
  );
}

class _TradingViewEmbed extends StatefulWidget {
  const _TradingViewEmbed({
    super.key,
    required this.html,
    required this.height,
    required this.colors,
    this.captureGestures = false,
  });

  final String html;
  final double? height;
  final _MarketInsightsColors colors;
  final bool captureGestures;

  @override
  State<_TradingViewEmbed> createState() => _TradingViewEmbedState();
}

class _TradingViewEmbedState extends State<_TradingViewEmbed> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(widget.colors.card)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (!mounted) return;
            setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (!mounted || error.isForMainFrame == false) return;
            setState(() {
              _loading = false;
              _error = 'Unable to load the live market widget. Check your connection and retry.';
            });
          },
        ),
      );
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant _TradingViewEmbed oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.html != oldWidget.html) {
      unawaited(_load());
    }
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _controller.loadHtmlString(
        widget.html,
        baseUrl: 'https://www.tradingview.com/',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Unable to load the live market widget. Check your connection and retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: widget.height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: widget.colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: widget.colors.border),
      ),
      child: Stack(
        children: [
          WebViewWidget(
            controller: _controller,
            gestureRecognizers: widget.captureGestures
                ? <Factory<OneSequenceGestureRecognizer>>{
                    Factory<VerticalDragGestureRecognizer>(
                      () => VerticalDragGestureRecognizer(),
                    ),
                  }
                : const <Factory<OneSequenceGestureRecognizer>>{},
          ),
          if (_loading)
            ColoredBox(
              color: widget.colors.card,
              child: const Center(child: CircularProgressIndicator()),
            ),
          if (_error case final error?)
            ColoredBox(
              color: widget.colors.card,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.wifiOff,
                        color: widget.colors.muted,
                        size: 28,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        error,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: widget.colors.text,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: _load,
                        icon: const Icon(LucideIcons.rotateCw, size: 16),
                        label: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

String _tradingViewHtml(Map<String, Object> config, {required bool isDark}) {
  final widgetName = config['widget'];
  final widgetConfig = Map<String, Object>.of(config)..remove('widget');
  final jsonConfig = jsonEncode(widgetConfig)
      .replaceAll('<', r'\u003c')
      .replaceAll('>', r'\u003e')
      .replaceAll('&', r'\u0026');
  final background = isDark ? '#17243A' : '#FFFFFF';
  return '''
<!doctype html>
<html>
<head>
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <style>
    html, body, .tradingview-widget-container {
      width: 100%;
      height: 100%;
      margin: 0;
      padding: 0;
      overflow: hidden;
      background: $background;
    }
    .tradingview-widget-container__widget {
      width: 100%;
      height: calc(100% + 36px);
    }
    .tradingview-widget-copyright {
      display: none !important;
      height: 0 !important;
      overflow: hidden !important;
    }
  </style>
</head>
<body>
  <div class="tradingview-widget-container">
    <div class="tradingview-widget-container__widget"></div>
    <script type="text/javascript" src="https://s3.tradingview.com/external-embedding/embed-widget-$widgetName.js" async>
      $jsonConfig
    </script>
  </div>
</body>
</html>
''';
}

String _technicalAnalysisHtml(String symbol, {required bool isDark}) =>
    _tradingViewHtml(<String, Object>{
      'widget': 'technical-analysis',
      'colorTheme': isDark ? 'dark' : 'light',
      'displayMode': 'multiple',
      'isTransparent': false,
      'locale': 'en',
      'interval': '15m',
      'disableInterval': false,
      'width': '100%',
      'height': 556,
      'symbol': symbol,
      'showIntervalTabs': true,
    }, isDark: isDark);

String _economicCalendarHtml({required bool isDark}) =>
    _tradingViewHtml(<String, Object>{
      'widget': 'events',
      'colorTheme': isDark ? 'dark' : 'light',
      'isTransparent': false,
      'locale': 'en',
      'countryFilter': '',
      'importanceFilter': '-1,0,1',
      'width': '100%',
      'height': '100%',
    }, isDark: isDark);

String _marketTimelineHtml({required bool isDark}) =>
    _tradingViewHtml(<String, Object>{
      'widget': 'timeline',
      'displayMode': 'regular',
      'feedMode': 'all_symbols',
      'colorTheme': isDark ? 'dark' : 'light',
      'isTransparent': false,
      'locale': 'en',
      'width': '100%',
      'height': '100%',
    }, isDark: isDark);

class _MarketTimingTab extends StatefulWidget {
  const _MarketTimingTab({required this.colors, this.loadSessions});

  final _MarketInsightsColors colors;
  final Future<List<Map<String, dynamic>>> Function()? loadSessions;

  @override
  State<_MarketTimingTab> createState() => _MarketTimingTabState();
}

class _MarketTimingTabState extends State<_MarketTimingTab>
    with AutomaticKeepAliveClientMixin {
  static const _days = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const _categories = <(String, String)>[
    ('all', 'All Assets'),
    ('forex', 'Forex'),
    ('crypto', 'Crypto'),
    ('indices', 'Indices'),
    ('commodities', 'Commodities'),
    ('cfd', 'CFD / Shares'),
    ('other', 'Other'),
  ];
  static const _timezones = <(int, String)>[
    (180, 'Server Time (UTC+3)'),
    (0, 'UTC / GMT (UTC+0)'),
    (330, 'IST - India Standard Time (UTC+5:30)'),
    (-300, 'EST - Eastern Standard Time (UTC-5)'),
    (-240, 'EDT - Eastern Daylight Time (UTC-4)'),
    (60, 'London / West Europe (UTC+1)'),
    (120, 'EET - East Europe (UTC+2)'),
    (240, 'Gulf Standard Time (UTC+4)'),
    (480, 'Singapore / HK (UTC+8)'),
    (540, 'Japan Standard Time (UTC+9)'),
    (600, 'AEST - Australian East (UTC+10)'),
  ];
  static const _pageSize = 30;

  final _searchController = TextEditingController();
  List<_MarketSymbolSessions> _symbols = const [];
  bool _loading = true;
  String? _error;
  String _category = 'all';
  int _timezoneOffset = 180;
  int _page = 1;
  int _requestId = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final requestId = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final records =
          await (widget.loadSessions ??
              AuthApi.instance.getSymbolMarketSessions)();
      final symbols = records.map(_MarketSymbolSessions.fromJson).toList();
      if (!mounted || requestId != _requestId) return;
      final presentCategories = symbols.map((item) => item.category).toSet();
      setState(() {
        _symbols = symbols;
        if (_category != 'all' && !presentCategories.contains(_category)) {
          _category = 'all';
        }
        _loading = false;
      });
    } catch (error) {
      debugPrint('[MarketInsights] Failed to load market schedules: $error');
      if (!mounted || requestId != _requestId) return;
      debugPrint('Market schedule load failed: $error');
      setState(() {
        _error = switch (error) {
          AuthApiException() => error.message,
          FormatException() =>
            'The trading server returned invalid market schedule data.',
          TimeoutException() =>
            'The market schedule request timed out. Please retry.',
          _ => 'Unable to load market schedules. Please retry.',
        };
        _loading = false;
      });
    }
  }

  List<_MarketSymbolSessions> get _filteredSymbols {
    final query = _searchController.text.trim().toLowerCase();
    return _symbols
        .where(
          (item) =>
              (_category == 'all' || item.category == _category) &&
              (query.isEmpty || item.symbol.toLowerCase().contains(query)),
        )
        .toList(growable: false);
  }

  List<_ConvertedSession> _convertSessions(List<_TradingSession> sessions) {
    const weekdayIndices = <String, int>{
      'Sunday': 0,
      'Monday': 1,
      'Tuesday': 2,
      'Wednesday': 3,
      'Thursday': 4,
      'Friday': 5,
      'Saturday': 6,
    };
    const minutesPerDay = 1440;
    const minutesPerWeek = 7 * minutesPerDay;
    final offsetDifference = _timezoneOffset - 180;
    final byDay = List<List<_ConvertedSession>>.generate(7, (_) => []);

    for (final session in sessions) {
      final dayIndex = weekdayIndices[session.day];
      if (dayIndex == null) continue;
      final start =
          (dayIndex * minutesPerDay + session.openMinutes) + offsetDifference;
      final end =
          (dayIndex * minutesPerDay + session.closeMinutes) + offsetDifference;
      var current =
          ((start % minutesPerWeek) + minutesPerWeek) % minutesPerWeek;
      var remaining = end - start;
      if (remaining <= 0) remaining += minutesPerWeek;

      while (remaining > 0) {
        final day = current ~/ minutesPerDay;
        final open = current % minutesPerDay;
        final length = remaining < minutesPerDay - open
            ? remaining
            : minutesPerDay - open;
        final close = open + length;
        byDay[day].add(
          _ConvertedSession(openMinutes: open, closeMinutes: close),
        );
        current = (current + length) % minutesPerWeek;
        remaining -= length;
      }
    }

    return [
      for (var dayIndex = 0; dayIndex < _days.length; dayIndex++)
        for (final session in byDay[(dayIndex + 1) % 7])
          session.withDay(_days[dayIndex]),
    ];
  }

  String _timeLabel(int minutes) {
    final hour = minutes ~/ 60;
    final minute = minutes % 60;
    return '${hour.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final colors = widget.colors;
    final filtered = _filteredSymbols;
    final pageCount = (filtered.length / _pageSize).ceil();
    final safePage = pageCount == 0 ? 1 : _page.clamp(1, pageCount);
    final start = (safePage - 1) * _pageSize;
    final visible = filtered.skip(start).take(_pageSize);
    final localOffset = DateTime.now().timeZoneOffset.inMinutes;
    final timezoneOptions = [
      if (!_timezones.any((entry) => entry.$1 == localOffset))
        (localOffset, 'Local Time (${_formatOffset(localOffset)})'),
      ..._timezones,
    ];
    final presentCategories = _symbols.map((item) => item.category).toSet();
    final visibleCategories = _symbols.isEmpty
        ? _categories
        : <(String, String)>[
            _categories.first,
            for (final category in _categories.skip(1))
              if (presentCategories.contains(category.$1)) category,
          ];
    final todayName = _days[DateTime.now().weekday - 1];
    final bottomNavPadding = 112.0 + MediaQuery.paddingOf(context).bottom;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, bottomNavPadding),
        children: [
          _SectionHeading(
            title: 'All Symbol Trading Hours',
            subtitle: 'MT5 server schedules converted to your selected timezone',
            colors: colors,
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in visibleCategories)
                ChoiceChip(
                  label: Text(category.$2),
                  selected: _category == category.$1,
                  onSelected: (_) => setState(() {
                    _category = category.$1;
                    _page = 1;
                  }),
                  selectedColor: colors.blue.withValues(alpha: 0.14),
                  labelStyle: TextStyle(
                    color: _category == category.$1 ? colors.blue : colors.text,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                  side: BorderSide(color: colors.border),
                ),
            ],
          ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          isExpanded: true,
          initialValue: _timezoneOffset,
          decoration: InputDecoration(
            labelText: 'Timezone',
            prefixIcon: const Icon(LucideIcons.clock3, size: 18),
            filled: true,
            fillColor: colors.card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.border),
            ),
          ),
          items: [
            for (final timezone in timezoneOptions)
              DropdownMenuItem(
                value: timezone.$1,
                child: Text(timezone.$2, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (value) {
            if (value == null) return;
            setState(() => _timezoneOffset = value);
          },
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _searchController,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => setState(() => _page = 1),
          decoration: InputDecoration(
            hintText: 'Search symbols (e.g. EURUSD, XAUUSD)',
            prefixIcon: const Icon(LucideIcons.search, size: 18),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _page = 1);
                    },
                    icon: const Icon(LucideIcons.x, size: 18),
                  ),
            filled: true,
            fillColor: colors.card,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: colors.border),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          _LoadError(message: _error!, onRetry: _load, colors: colors)
        else if (filtered.isEmpty)
          _EmptySchedule(colors: colors)
        else ...[
          for (final item in visible) ...[
            _MarketTimingCard(
              item: item,
              sessions: _convertSessions(item.sessions),
              timeLabel: _timeLabel,
              todayName: todayName,
              colors: colors,
            ),
            const SizedBox(height: 10),
          ],
          if (pageCount > 1)
            _PaginationControl(
              page: safePage,
              pageCount: pageCount,
              totalCount: filtered.length,
              onPrevious: safePage > 1
                  ? () => setState(() => _page = safePage - 1)
                  : null,
              onNext: safePage < pageCount
                  ? () => setState(() => _page = safePage + 1)
                  : null,
              colors: colors,
            ),
        ],
      ],
      ),
    );
  }
}

String _formatOffset(int offset) {
  final sign = offset >= 0 ? '+' : '-';
  final absolute = offset.abs();
  return 'UTC$sign${(absolute ~/ 60).toString().padLeft(2, '0')}:'
      '${(absolute % 60).toString().padLeft(2, '0')}';
}

class _MarketSymbolSessions {
  const _MarketSymbolSessions({
    required this.symbol,
    required this.category,
    required this.sessions,
  });

  final String symbol;
  final String category;
  final List<_TradingSession> sessions;

  factory _MarketSymbolSessions.fromJson(Map<String, dynamic> json) {
    final symbol = json['symbol'];
    final category = json['category'];
    final sessions = json['sessions'];
    if (symbol is! String || category is! String || sessions is! List) {
      throw const FormatException('Invalid market schedule record.');
    }
    final parsedSessions = <_TradingSession>[];
    for (final item in sessions) {
      if (item is! Map) {
        throw const FormatException('Invalid market session record.');
      }
      try {
        parsedSessions.add(
          _TradingSession.fromJson(item.cast<String, dynamic>()),
        );
      } on FormatException catch (e) {
        debugPrint('[MarketInsights] Skipping invalid session for $symbol: $e');
      }
    }
    return _MarketSymbolSessions(
      symbol: symbol,
      category: category,
      sessions: parsedSessions,
    );
  }
}

class _TradingSession {
  const _TradingSession({
    required this.day,
    required this.openMinutes,
    required this.closeMinutes,
  });

  final String day;
  final int openMinutes;
  final int closeMinutes;

  factory _TradingSession.fromJson(Map<String, dynamic> json) {
    final day = json['day'];
    final open = json['open'];
    final close = json['close'];
    if (day is! String || open is! String || close is! String) {
      throw const FormatException('Invalid market session hours.');
    }
    return _TradingSession(
      day: day,
      openMinutes: _parseMinutes(open),
      closeMinutes: _parseMinutes(close),
    );
  }

  static int _parseMinutes(String value) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})(?::\d{2})?$')
        .firstMatch(value.trim());
    if (match == null) {
      throw FormatException('Invalid market session time: "$value"');
    }
    final hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (hour == 24 && minute == 0) {
      return 24 * 60;
    }
    if (hour > 23 || minute > 59) {
      throw FormatException('Invalid market session time: "$value"');
    }
    return hour * 60 + minute;
  }
}

class _ConvertedSession {
  const _ConvertedSession({
    required this.openMinutes,
    required this.closeMinutes,
    this.day,
  });

  final int openMinutes;
  final int closeMinutes;
  final String? day;

  _ConvertedSession withDay(String value) => _ConvertedSession(
    openMinutes: openMinutes,
    closeMinutes: closeMinutes,
    day: value,
  );
}

class _MarketTimingCard extends StatelessWidget {
  const _MarketTimingCard({
    required this.item,
    required this.sessions,
    required this.timeLabel,
    required this.todayName,
    required this.colors,
  });

  final _MarketSymbolSessions item;
  final List<_ConvertedSession> sessions;
  final String Function(int) timeLabel;
  final String todayName;
  final _MarketInsightsColors colors;

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<_ConvertedSession>>{};
    for (final session in sessions) {
      grouped.putIfAbsent(session.day!, () => []).add(session);
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  item.symbol,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                _categoryLabel(item.category),
                style: TextStyle(
                  color: colors.blue,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (grouped.isEmpty)
            Text('Closed', style: TextStyle(color: colors.muted, fontSize: 12))
          else
            for (final day in _MarketTimingTabState._days)
              if (grouped[day] case final daySessions?)
                Container(
                  padding: EdgeInsets.symmetric(
                    vertical: day == todayName ? 5 : 3,
                    horizontal: day == todayName ? 8 : 0,
                  ),
                  margin: EdgeInsets.symmetric(
                    vertical: day == todayName ? 2 : 0,
                  ),
                  decoration: day == todayName
                      ? BoxDecoration(
                          color: colors.blue.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                        )
                      : null,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: Text(
                          day == todayName ? 'Today' : day.substring(0, 3),
                          style: TextStyle(
                            color: day == todayName ? colors.blue : colors.muted,
                            fontSize: 11,
                            fontWeight: day == todayName
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            for (final session in daySessions)
                              Text(
                                '${timeLabel(session.openMinutes)} – '
                                '${timeLabel(session.closeMinutes)}',
                                style: TextStyle(
                                  color: colors.blue,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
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
    );
  }

  static String _categoryLabel(String category) => switch (category) {
    'forex' => 'Forex',
    'crypto' => 'Crypto',
    'indices' => 'Indices',
    'commodities' => 'Commodities',
    'cfd' => 'CFD / Shares',
    _ => 'Other',
  };
}

class _LoadError extends StatelessWidget {
  const _LoadError({
    required this.message,
    required this.onRetry,
    required this.colors,
  });

  final String message;
  final VoidCallback onRetry;
  final _MarketInsightsColors colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          Icon(LucideIcons.triangleAlert, color: colors.red, size: 28),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.text, fontSize: 13),
          ),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(LucideIcons.rotateCw, size: 16),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}

class _EmptySchedule extends StatelessWidget {
  const _EmptySchedule({required this.colors});

  final _MarketInsightsColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          Icon(LucideIcons.info, color: colors.muted, size: 28),
          const SizedBox(height: 8),
          Text(
            'No market schedules found',
            style: TextStyle(color: colors.text, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            'Try a different symbol or category.',
            style: TextStyle(color: colors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _PaginationControl extends StatelessWidget {
  const _PaginationControl({
    required this.page,
    required this.pageCount,
    required this.totalCount,
    required this.onPrevious,
    required this.onNext,
    required this.colors,
  });

  final int page;
  final int pageCount;
  final int totalCount;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final _MarketInsightsColors colors;

  @override
  Widget build(BuildContext context) {
    final first = (page - 1) * _MarketTimingTabState._pageSize + 1;
    final last = (page * _MarketTimingTabState._pageSize).clamp(0, totalCount);
    return Row(
      children: [
        Expanded(
          child: Text(
            'Showing $first–$last of $totalCount symbols',
            style: TextStyle(color: colors.muted, fontSize: 11),
          ),
        ),
        IconButton(
          tooltip: 'Previous page',
          onPressed: onPrevious,
          icon: const Icon(LucideIcons.chevronLeft),
        ),
        Text(
          '$page / $pageCount',
          style: TextStyle(color: colors.text, fontSize: 12),
        ),
        IconButton(
          tooltip: 'Next page',
          onPressed: onNext,
          icon: const Icon(LucideIcons.chevronRight),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.title,
    required this.subtitle,
    required this.colors,
  });

  final String title;
  final String subtitle;
  final _MarketInsightsColors colors;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: colors.text,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(subtitle, style: TextStyle(color: colors.muted, fontSize: 12)),
      ],
    );
  }
}

class _MarketInsightsColors {
  const _MarketInsightsColors({
    required this.isDark,
    required this.background,
    required this.card,
    required this.border,
    required this.text,
    required this.muted,
    required this.blue,
    required this.red,
  });

  factory _MarketInsightsColors.of(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return _MarketInsightsColors(
      isDark: dark,
      background: Theme.of(context).scaffoldBackgroundColor,
      card: Theme.of(context).cardColor,
      border: dark ? const Color(0xFF263A56) : const Color(0xFFE5EBF5),
      text: Theme.of(context).colorScheme.onSurface,
      muted: Theme.of(context).colorScheme.onSurfaceVariant,
      blue: dark ? const Color(0xFF73A7FF) : const Color(0xFF2457D6),
      red: dark ? const Color(0xFFFF7B83) : const Color(0xFFCA3E4B),
    );
  }

  final bool isDark;
  final Color background;
  final Color card;
  final Color border;
  final Color text;
  final Color muted;
  final Color blue;
  final Color red;
}
