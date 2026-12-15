import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/flutter_app_websocket_service.dart';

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

class MarketChartPage extends StatefulWidget {
  const MarketChartPage({
    super.key,
    required this.symbol,
    required this.accountLogin,
    this.onBack,
  });

  final String symbol;
  final String accountLogin;
  final VoidCallback? onBack;

  @override
  State<MarketChartPage> createState() => _MarketChartPageState();
}

class _MarketChartPageState extends State<MarketChartPage> {
  static const _timeframes = ['M1', 'M5', 'M15', 'M30', 'H1', 'H4', 'D1', 'W1', 'MN1'];
  final _ws = FlutterAppWebSocketService.instance;
  StreamSubscription<Map<String, dynamic>>? _subscription;
  List<ChartCandle> _candles = const [];
  String _timeframe = 'H1';
  String? _error;
  bool _loading = true;
  bool _isLive = false;
  double? _bid;
  double? _ask;
  int _requestSequence = 0;
  String? _activeRequestId;

  @override
  void initState() {
    super.initState();
    _subscription = _ws.messages.listen(_handleMessage);
    unawaited(_startLiveSubscription());
    unawaited(_loadHistory());
  }

  Future<void> _startLiveSubscription() async {
    final connected = await _ws.connect();
    if (!mounted || !connected) return;
    _ws.sendJson(<String, dynamic>{
      'type': 'symbols_subscribe',
      'account_id': widget.accountLogin,
      'symbols': <String>[widget.symbol],
    });
    final quote = _ws.cachedSymbolQuote(widget.symbol, accountId: widget.accountLogin);
    if (quote != null && mounted) {
      setState(() {
        _bid = (quote['bid'] as num?)?.toDouble();
        _ask = (quote['ask'] as num?)?.toDouble();
      });
    }
  }

  @override
  void dispose() {
    _activeRequestId = null;
    _subscription?.cancel();
    _ws.sendJson(<String, dynamic>{'type': 'symbols_unsubscribe'});
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final requestId = 'chart_${DateTime.now().microsecondsSinceEpoch}_${++_requestSequence}';
    _activeRequestId = requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await _ws.requestChartHistory(
        accountId: widget.accountLogin,
        symbol: widget.symbol,
        timeframe: _timeframe,
        limit: 500,
      );
      if (!mounted || _activeRequestId != requestId) return;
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
      parsed.sort((a, b) => a.time.compareTo(b.time));
      setState(() {
        _candles = parsed;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || _activeRequestId != requestId) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  void _handleMessage(Map<String, dynamic> message) {
    if (message['type'] == 'symbols_error') {
      if (mounted) setState(() => _isLive = false);
      return;
    }
    if (message['type'] != 'symbol_quote' ||
        (message['symbol'] ?? '').toString().toUpperCase() != widget.symbol.toUpperCase() ||
        (message['account_id'] ?? widget.accountLogin).toString() != widget.accountLogin) {
      return;
    }
    final bid = (message['bid'] as num?)?.toDouble();
    final ask = (message['ask'] as num?)?.toDouble();
    final tickTime = (message['time'] as num?)?.toInt() ??
        DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (!mounted) return;
    setState(() {
      _bid = bid;
      _ask = ask;
      _isLive = bid != null && bid > 0 && ask != null && ask > 0;
      if (bid != null && bid > 0 && !_loading) _applyLiveBidTick(bid, tickTime);
    });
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
      _candles[_candles.length - 1] = ChartCandle(
        time: last.time,
        open: last.open,
        high: math.max(last.high, price).toDouble(),
        low: math.min(last.low, price).toDouble(),
        close: price,
        volume: last.volume,
      );
    } else {
      _candles.add(ChartCandle(
        time: bucket,
        open: last.close,
        high: math.max(last.close, price).toDouble(),
        low: math.min(last.close, price).toDouble(),
        close: price,
      ));
      if (_candles.length > 500) _candles.removeAt(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final foreground = theme.colorScheme.onSurface;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: widget.onBack ?? () => Navigator.of(context).maybePop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.symbol, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('MT5 · Account ${widget.accountLogin}', style: TextStyle(fontSize: 11, color: muted)),
          ],
        ),
        actions: [
          IconButton(tooltip: 'Refresh chart', onPressed: _loading ? null : _loadHistory, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                _QuoteValue(label: 'BID', value: _bid, color: const Color(0xFF2563EB)),
                const SizedBox(width: 24),
                _QuoteValue(label: 'ASK', value: _ask, color: const Color(0xFFD4A017)),
                const Spacer(),
                Text(_isLive ? 'LIVE' : 'WAITING FOR MT5 TICKS', style: TextStyle(color: _isLive ? const Color(0xFF16A34A) : muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
              ],
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              children: _timeframes.map((tf) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                child: ChoiceChip(
                  label: Text(tf),
                  selected: tf == _timeframe,
                  onSelected: (_) {
                    if (_timeframe == tf) return;
                    setState(() => _timeframe = tf);
                    _loadHistory();
                  },
                  visualDensity: VisualDensity.compact,
                ),
              )).toList(),
            ),
          ),
          Expanded(
            child: _loading
              ? const Center(child: CircularProgressIndicator())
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
                  ? Center(child: Text('No historical candles available for ${widget.symbol}.', style: TextStyle(color: muted)))
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(8, 12, 12, 8),
                      child: _CandleChart(candles: _candles, isDark: isDark),
                    ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
            child: Row(children: [
              Text('${_candles.length} candles', style: TextStyle(color: muted, fontSize: 11)),
              const Spacer(),
              Text(_timeframe, style: TextStyle(color: foreground, fontSize: 11, fontWeight: FontWeight.w700)),
            ]),
          ),
        ],
      ),
    );
  }
}

class _QuoteValue extends StatelessWidget {
  const _QuoteValue({required this.label, required this.value, required this.color});
  final String label;
  final double? value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 3),
      Text(value?.toStringAsFixed(5) ?? '—', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: color)),
    ],
  );
}

class _CandleChart extends StatelessWidget {
  const _CandleChart({required this.candles, required this.isDark});
  final List<ChartCandle> candles;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: InteractiveViewer(
        minScale: 0.7,
        maxScale: 5,
        boundaryMargin: const EdgeInsets.all(80),
        child: CustomPaint(
          painter: _CandlePainter(candles: candles, isDark: isDark),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _CandlePainter extends CustomPainter {
  _CandlePainter({required this.candles, required this.isDark});
  final List<ChartCandle> candles;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    if (candles.isEmpty || size.isEmpty) return;
    const left = 8.0, right = 62.0, top = 16.0, bottom = 24.0;
    final chartHeight = size.height * 0.76;
    final plot = Rect.fromLTRB(left, top, size.width - right, chartHeight);
    final volumePlot = Rect.fromLTRB(left, chartHeight + 28, size.width - right, size.height - bottom);
    final minPrice = candles.map((c) => c.low).reduce((a, b) => a < b ? a : b);
    final maxPrice = candles.map((c) => c.high).reduce((a, b) => a > b ? a : b);
    final range = (maxPrice - minPrice).abs();
    final pad = range == 0 ? (maxPrice.abs() * 0.001 + 0.01) : range * 0.08;
    final low = minPrice - pad, high = maxPrice + pad;
    final usable = high - low;
    double py(double price) => plot.bottom - (price - low) / usable * plot.height;
    final gridColor = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.10);
    final grid = Paint()..color = gridColor..strokeWidth = 0.7;
    final labelStyle = TextStyle(color: isDark ? Colors.white60 : Colors.black54, fontSize: 9);
    for (var i = 0; i <= 5; i++) {
      final y = plot.top + plot.height * i / 5;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      final price = high - usable * i / 5;
      final tp = TextPainter(
        text: TextSpan(text: price.toStringAsFixed(2), style: labelStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: right - 4);
      tp.paint(canvas, Offset(plot.right + 5, y - 6));
    }

    final step = plot.width / candles.length;
    final bodyWidth = (step * 0.64).clamp(1.5, 14.0).toDouble();
    final upColor = const Color(0xFF16A36A);
    final downColor = const Color(0xFFE34D59);
    final maxVolume = candles.map((c) => c.volume).fold<int>(1, (a, b) => a > b ? a : b);
    for (var i = 0; i < candles.length; i++) {
      final candle = candles[i];
      final x = plot.left + step * (i + 0.5);
      final rising = candle.close >= candle.open;
      final color = rising ? upColor : downColor;
      final wick = Paint()..color = color..strokeWidth = 1.1;
      canvas.drawLine(Offset(x, py(candle.high)), Offset(x, py(candle.low)), wick);
      final bodyTop = math.min(py(candle.open), py(candle.close)).toDouble();
      final bodyHeight = math.max(1.2, (py(candle.open) - py(candle.close)).abs()).toDouble();
      canvas.drawRect(
        Rect.fromLTWH(x - bodyWidth / 2, bodyTop, bodyWidth, bodyHeight),
        Paint()..color = color,
      );
      final volumeHeight = volumePlot.height * candle.volume / maxVolume;
      canvas.drawRect(
        Rect.fromLTWH(x - bodyWidth / 2, volumePlot.bottom - volumeHeight, bodyWidth, volumeHeight),
        Paint()..color = color.withValues(alpha: 0.55),
      );
    }

    const averages = <int, Color>{
      5: Color(0xFFE4B64B),
      10: Color(0xFF39A7C8),
      20: Color(0xFF3976C8),
      50: Color(0xFFCE6B91),
    };
    for (final entry in averages.entries) {
      final period = entry.key;
      if (candles.length < period) continue;
      final path = Path();
      var started = false;
      for (var i = period - 1; i < candles.length; i++) {
        var total = 0.0;
        for (var j = i - period + 1; j <= i; j++) {
          total += candles[j].close;
        }
        final point = Offset(plot.left + step * (i + 0.5), py(total / period));
        if (!started) {
          path.moveTo(point.dx, point.dy);
          started = true;
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      canvas.drawPath(path, Paint()
        ..color = entry.value
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.15
        ..strokeCap = StrokeCap.round);
    }

    final lastPriceY = py(candles.last.close);
    final livePaint = Paint()
      ..color = upColor.withValues(alpha: 0.8)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    const dashWidth = 5.0, dashGap = 4.0;
    for (var x = plot.left; x < plot.right; x += dashWidth + dashGap) {
      canvas.drawLine(Offset(x, lastPriceY), Offset(math.min(x + dashWidth, plot.right).toDouble(), lastPriceY), livePaint);
    }

    final volumeLabel = TextPainter(
      text: TextSpan(text: 'VOLUME  ·  MA(5, 10, 20, 50)', style: labelStyle.copyWith(fontSize: 9, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: plot.width);
    volumeLabel.paint(canvas, Offset(plot.left, chartHeight + 8));

    final indices = <int>{0, candles.length ~/ 2, candles.length - 1};
    for (final index in indices) {
      final date = DateTime.fromMillisecondsSinceEpoch(candles[index].time * 1000, isUtc: true).toLocal();
      final label = '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
      final tp = TextPainter(text: TextSpan(text: label, style: labelStyle), textDirection: TextDirection.ltr)..layout();
      final x = (plot.left + step * (index + 0.5) - tp.width / 2).clamp(plot.left, plot.right - tp.width).toDouble();
      tp.paint(canvas, Offset(x, size.height - bottom + 5));
    }
  }

  @override
  bool shouldRepaint(covariant _CandlePainter oldDelegate) =>
    oldDelegate.candles != candles || oldDelegate.isDark != isDark;
}
