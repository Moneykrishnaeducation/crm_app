import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Icon and accent color associated with a market category tab.
({IconData icon, Color color}) marketTabVisual(String tab) => switch (tab) {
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

/// Overlapping currency flags for FX pairs, or category icon badge otherwise.
class InstrumentFlagBadge extends StatelessWidget {
  const InstrumentFlagBadge({
    super.key,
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

    final visual = marketTabVisual(tab);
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
