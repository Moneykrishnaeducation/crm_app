import 'dart:math' as math;

import 'package:flutter/material.dart';

enum Mt5IndicatorCategory {
  trend,
  oscillators,
  volumes,
  billWilliams,
}

extension Mt5IndicatorCategoryX on Mt5IndicatorCategory {
  String get label => switch (this) {
        Mt5IndicatorCategory.trend => 'TREND',
        Mt5IndicatorCategory.oscillators => 'OSCILLATORS',
        Mt5IndicatorCategory.volumes => 'VOLUMES',
        Mt5IndicatorCategory.billWilliams => 'BILL WILLIAMS',
      };
}

enum Mt5IndicatorType {
  // Trend
  ma,
  bollinger,
  envelopes,
  ichimoku,
  sar,
  stddev,
  adx,
  // Oscillators
  rsi,
  macd,
  osma,
  stochastic,
  atr,
  cci,
  wpr,
  momentum,
  rvi,
  demarker,
  force,
  bulls,
  bears,
  trix,
  // Volumes
  volumes,
  obv,
  mfi,
  ad,
  // Bill Williams
  alligator,
  fractals,
  ao,
  ac,
  gator,
}

enum Mt5MaMethod {
  sma,
  ema,
  smma,
  lwma,
}

enum Mt5ApplyPrice {
  close,
  open,
  high,
  low,
  median,
}

extension Mt5IndicatorTypeX on Mt5IndicatorType {
  bool get isOverlay =>
      this == Mt5IndicatorType.ma ||
      this == Mt5IndicatorType.bollinger ||
      this == Mt5IndicatorType.envelopes ||
      this == Mt5IndicatorType.ichimoku ||
      this == Mt5IndicatorType.sar ||
      this == Mt5IndicatorType.alligator ||
      this == Mt5IndicatorType.fractals;

  Mt5IndicatorCategory get category => switch (this) {
        Mt5IndicatorType.ma ||
        Mt5IndicatorType.bollinger ||
        Mt5IndicatorType.envelopes ||
        Mt5IndicatorType.ichimoku ||
        Mt5IndicatorType.sar ||
        Mt5IndicatorType.stddev ||
        Mt5IndicatorType.adx =>
          Mt5IndicatorCategory.trend,
        Mt5IndicatorType.rsi ||
        Mt5IndicatorType.macd ||
        Mt5IndicatorType.osma ||
        Mt5IndicatorType.stochastic ||
        Mt5IndicatorType.atr ||
        Mt5IndicatorType.cci ||
        Mt5IndicatorType.wpr ||
        Mt5IndicatorType.momentum ||
        Mt5IndicatorType.rvi ||
        Mt5IndicatorType.demarker ||
        Mt5IndicatorType.force ||
        Mt5IndicatorType.bulls ||
        Mt5IndicatorType.bears ||
        Mt5IndicatorType.trix =>
          Mt5IndicatorCategory.oscillators,
        Mt5IndicatorType.volumes ||
        Mt5IndicatorType.obv ||
        Mt5IndicatorType.mfi ||
        Mt5IndicatorType.ad =>
          Mt5IndicatorCategory.volumes,
        Mt5IndicatorType.alligator ||
        Mt5IndicatorType.fractals ||
        Mt5IndicatorType.ao ||
        Mt5IndicatorType.ac ||
        Mt5IndicatorType.gator =>
          Mt5IndicatorCategory.billWilliams,
      };

  String get displayName => switch (this) {
        Mt5IndicatorType.ma => 'Moving Average',
        Mt5IndicatorType.bollinger => 'Bollinger Bands',
        Mt5IndicatorType.envelopes => 'Envelopes',
        Mt5IndicatorType.ichimoku => 'Ichimoku Kinko Hyo',
        Mt5IndicatorType.sar => 'Parabolic SAR',
        Mt5IndicatorType.stddev => 'Standard Deviation',
        Mt5IndicatorType.adx => 'Average Directional Index',
        Mt5IndicatorType.rsi => 'Relative Strength Index',
        Mt5IndicatorType.macd => 'MACD',
        Mt5IndicatorType.osma => 'Moving Average of Oscillator (OsMA)',
        Mt5IndicatorType.stochastic => 'Stochastic Oscillator',
        Mt5IndicatorType.atr => 'Average True Range',
        Mt5IndicatorType.cci => 'Commodity Channel Index',
        Mt5IndicatorType.wpr => "Williams' Percent Range",
        Mt5IndicatorType.momentum => 'Momentum',
        Mt5IndicatorType.rvi => 'Relative Vigor Index',
        Mt5IndicatorType.demarker => 'DeMarker',
        Mt5IndicatorType.force => 'Force Index',
        Mt5IndicatorType.bulls => 'Bulls Power',
        Mt5IndicatorType.bears => 'Bears Power',
        Mt5IndicatorType.trix => 'Triple Exponential Average (TRIX)',
        Mt5IndicatorType.volumes => 'Volumes',
        Mt5IndicatorType.obv => 'On Balance Volume',
        Mt5IndicatorType.mfi => 'Money Flow Index',
        Mt5IndicatorType.ad => 'Accumulation/Distribution',
        Mt5IndicatorType.alligator => 'Alligator',
        Mt5IndicatorType.fractals => 'Fractals',
        Mt5IndicatorType.ao => 'Awesome Oscillator',
        Mt5IndicatorType.ac => 'Accelerator Oscillator',
        Mt5IndicatorType.gator => 'Gator Oscillator',
      };

  String get subtitle => switch (this) {
        Mt5IndicatorType.ma => 'SMA, EMA, SMMA, LWMA trend line',
        Mt5IndicatorType.bollinger => 'Upper, middle & lower volatility bands',
        Mt5IndicatorType.envelopes => 'Percentage bands around moving average',
        Mt5IndicatorType.ichimoku => 'Tenkan, Kijun, Senkou Span A/B & Chikou',
        Mt5IndicatorType.sar => 'Stop & reverse trend dots',
        Mt5IndicatorType.stddev => 'Price dispersion / volatility measure',
        Mt5IndicatorType.adx => 'Trend strength with +DI / -DI',
        Mt5IndicatorType.rsi => 'Momentum oscillator (0–100)',
        Mt5IndicatorType.macd => 'Histogram & SMA signal line',
        Mt5IndicatorType.osma => 'Difference between MACD and Signal',
        Mt5IndicatorType.stochastic => '%K and %D momentum lines (0–100)',
        Mt5IndicatorType.atr => 'Market volatility average range',
        Mt5IndicatorType.cci => 'Typical price deviation (-100/+100)',
        Mt5IndicatorType.wpr => 'Overbought/oversold (-100 to 0)',
        Mt5IndicatorType.momentum => 'Price rate of change around 100',
        Mt5IndicatorType.rvi => 'Close-open vigor vs high-low range',
        Mt5IndicatorType.demarker => 'High/low demand oscillator (0–1)',
        Mt5IndicatorType.force => 'Price change weighted by volume',
        Mt5IndicatorType.bulls => 'High minus EMA(Close)',
        Mt5IndicatorType.bears => 'Low minus EMA(Close)',
        Mt5IndicatorType.trix => 'Triple-smoothed EMA rate of change',
        Mt5IndicatorType.volumes => 'Tick volume activity bars',
        Mt5IndicatorType.obv => 'Cumulative volume flow',
        Mt5IndicatorType.mfi => 'Volume-weighted RSI (0–100)',
        Mt5IndicatorType.ad => 'Cumulative money flow by close location',
        Mt5IndicatorType.alligator => 'Jaw (13), Teeth (8), Lips (5) SMMA',
        Mt5IndicatorType.fractals => '5-bar swing high/low markers',
        Mt5IndicatorType.ao => 'SMA(5) - SMA(34) of Median Price',
        Mt5IndicatorType.ac => 'AO minus SMA(5) of AO',
        Mt5IndicatorType.gator => 'Alligator convergence/divergence histogram',
      };
}

extension Mt5MaMethodX on Mt5MaMethod {
  String get label => switch (this) {
        Mt5MaMethod.sma => 'Simple (SMA)',
        Mt5MaMethod.ema => 'Exponential (EMA)',
        Mt5MaMethod.smma => 'Smoothed (SMMA)',
        Mt5MaMethod.lwma => 'Linear Weighted (LWMA)',
      };

  String get shortLabel => switch (this) {
        Mt5MaMethod.sma => 'SMA',
        Mt5MaMethod.ema => 'EMA',
        Mt5MaMethod.smma => 'SMMA',
        Mt5MaMethod.lwma => 'LWMA',
      };
}

extension Mt5ApplyPriceX on Mt5ApplyPrice {
  String get label => switch (this) {
        Mt5ApplyPrice.close => 'Close',
        Mt5ApplyPrice.open => 'Open',
        Mt5ApplyPrice.high => 'High',
        Mt5ApplyPrice.low => 'Low',
        Mt5ApplyPrice.median => 'Median Price (HL/2)',
      };
}

class Mt5IndicatorConfig {
  const Mt5IndicatorConfig({
    required this.id,
    required this.type,
    this.period = 14,
    this.maMethod = Mt5MaMethod.ema,
    this.applyTo = Mt5ApplyPrice.close,
    this.deviation = 2.0,
    this.sarStep = 0.02,
    this.sarMax = 0.2,
    this.fastPeriod = 12,
    this.slowPeriod = 26,
    this.signalPeriod = 9,
    this.kPeriod = 5,
    this.dPeriod = 3,
    this.slowing = 3,
    this.color = const Color(0xFF8B5CF6),
  });

  factory Mt5IndicatorConfig.defaults(Mt5IndicatorType type, {String? id}) {
    final resolvedId = id ?? '${type.name}_${DateTime.now().microsecondsSinceEpoch}';
    return switch (type) {
      Mt5IndicatorType.ma => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 20,
          maMethod: Mt5MaMethod.ema,
          color: const Color(0xFF8B5CF6),
        ),
      Mt5IndicatorType.bollinger => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 20,
          deviation: 2.0,
          color: const Color(0xFF8B5CF6),
        ),
      Mt5IndicatorType.envelopes => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          maMethod: Mt5MaMethod.sma,
          deviation: 0.10,
          color: const Color(0xFF2563EB),
        ),
      Mt5IndicatorType.ichimoku => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          fastPeriod: 9,
          slowPeriod: 26,
          signalPeriod: 52,
          color: const Color(0xFF2563EB),
        ),
      Mt5IndicatorType.sar => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          sarStep: 0.02,
          sarMax: 0.2,
          color: const Color(0xFF0EA5E9),
        ),
      Mt5IndicatorType.stddev => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 20,
          maMethod: Mt5MaMethod.sma,
          color: const Color(0xFF10B981),
        ),
      Mt5IndicatorType.adx => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          color: const Color(0xFF3B82F6),
        ),
      Mt5IndicatorType.rsi => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          color: const Color(0xFF8B5CF6),
        ),
      Mt5IndicatorType.macd || Mt5IndicatorType.osma => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          fastPeriod: 12,
          slowPeriod: 26,
          signalPeriod: 9,
          color: const Color(0xFF2563EB),
        ),
      Mt5IndicatorType.stochastic => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          kPeriod: 5,
          dPeriod: 3,
          slowing: 3,
          color: const Color(0xFF10B981),
        ),
      Mt5IndicatorType.atr => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          color: const Color(0xFFF59E0B),
        ),
      Mt5IndicatorType.cci => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          color: const Color(0xFF06B6D4),
        ),
      Mt5IndicatorType.wpr => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          color: const Color(0xFF8B5CF6),
        ),
      Mt5IndicatorType.momentum => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          color: const Color(0xFF2563EB),
        ),
      Mt5IndicatorType.rvi => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 10,
          color: const Color(0xFF10B981),
        ),
      Mt5IndicatorType.demarker => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          color: const Color(0xFF06B6D4),
        ),
      Mt5IndicatorType.force => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 13,
          maMethod: Mt5MaMethod.sma,
          color: const Color(0xFF3B82F6),
        ),
      Mt5IndicatorType.bulls => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 13,
          color: const Color(0xFF10B981),
        ),
      Mt5IndicatorType.bears => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 13,
          color: const Color(0xFFEF4444),
        ),
      Mt5IndicatorType.trix => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          color: const Color(0xFFEC4899),
        ),
      Mt5IndicatorType.volumes => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          color: const Color(0xFF10B981),
        ),
      Mt5IndicatorType.obv => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          color: const Color(0xFF2563EB),
        ),
      Mt5IndicatorType.mfi => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          period: 14,
          color: const Color(0xFF8B5CF6),
        ),
      Mt5IndicatorType.ad => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          color: const Color(0xFF0EA5E9),
        ),
      Mt5IndicatorType.alligator => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          fastPeriod: 13, // Jaw
          slowPeriod: 8, // Teeth
          signalPeriod: 5, // Lips
          color: const Color(0xFF2563EB),
        ),
      Mt5IndicatorType.fractals => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          color: const Color(0xFF6366F1),
        ),
      Mt5IndicatorType.ao => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          color: const Color(0xFF10B981),
        ),
      Mt5IndicatorType.ac => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          color: const Color(0xFF10B981),
        ),
      Mt5IndicatorType.gator => Mt5IndicatorConfig(
          id: resolvedId,
          type: type,
          fastPeriod: 13,
          slowPeriod: 8,
          signalPeriod: 5,
          color: const Color(0xFF10B981),
        ),
    };
  }

  final String id;
  final Mt5IndicatorType type;
  final int period;
  final Mt5MaMethod maMethod;
  final Mt5ApplyPrice applyTo;
  final double deviation;
  final double sarStep;
  final double sarMax;
  final int fastPeriod;
  final int slowPeriod;
  final int signalPeriod;
  final int kPeriod;
  final int dPeriod;
  final int slowing;
  final Color color;

  Mt5IndicatorConfig copyWith({
    int? period,
    Mt5MaMethod? maMethod,
    Mt5ApplyPrice? applyTo,
    double? deviation,
    double? sarStep,
    double? sarMax,
    int? fastPeriod,
    int? slowPeriod,
    int? signalPeriod,
    int? kPeriod,
    int? dPeriod,
    int? slowing,
    Color? color,
  }) {
    return Mt5IndicatorConfig(
      id: id,
      type: type,
      period: period ?? this.period,
      maMethod: maMethod ?? this.maMethod,
      applyTo: applyTo ?? this.applyTo,
      deviation: deviation ?? this.deviation,
      sarStep: sarStep ?? this.sarStep,
      sarMax: sarMax ?? this.sarMax,
      fastPeriod: fastPeriod ?? this.fastPeriod,
      slowPeriod: slowPeriod ?? this.slowPeriod,
      signalPeriod: signalPeriod ?? this.signalPeriod,
      kPeriod: kPeriod ?? this.kPeriod,
      dPeriod: dPeriod ?? this.dPeriod,
      slowing: slowing ?? this.slowing,
      color: color ?? this.color,
    );
  }

  String get shortLabel => switch (type) {
        Mt5IndicatorType.ma => '${maMethod.shortLabel}($period)',
        Mt5IndicatorType.bollinger =>
          'Bands($period, ${deviation.toStringAsFixed(deviation == deviation.roundToDouble() ? 0 : 1)})',
        Mt5IndicatorType.envelopes => 'Env($period, ${deviation.toStringAsFixed(2)}%)',
        Mt5IndicatorType.ichimoku => 'Ichimoku($fastPeriod,$slowPeriod,$signalPeriod)',
        Mt5IndicatorType.sar => 'SAR(${sarStep.toStringAsFixed(2)}, ${sarMax.toStringAsFixed(1)})',
        Mt5IndicatorType.stddev => 'StdDev($period)',
        Mt5IndicatorType.adx => 'ADX($period)',
        Mt5IndicatorType.rsi => 'RSI($period)',
        Mt5IndicatorType.macd => 'MACD($fastPeriod,$slowPeriod,$signalPeriod)',
        Mt5IndicatorType.osma => 'OsMA($fastPeriod,$slowPeriod,$signalPeriod)',
        Mt5IndicatorType.stochastic => 'Stoch($kPeriod,$dPeriod,$slowing)',
        Mt5IndicatorType.atr => 'ATR($period)',
        Mt5IndicatorType.cci => 'CCI($period)',
        Mt5IndicatorType.wpr => '%R($period)',
        Mt5IndicatorType.momentum => 'Mom($period)',
        Mt5IndicatorType.rvi => 'RVI($period)',
        Mt5IndicatorType.demarker => 'DeM($period)',
        Mt5IndicatorType.force => 'Force($period)',
        Mt5IndicatorType.bulls => 'Bulls($period)',
        Mt5IndicatorType.bears => 'Bears($period)',
        Mt5IndicatorType.trix => 'TRIX($period)',
        Mt5IndicatorType.volumes => 'Volumes',
        Mt5IndicatorType.obv => 'OBV',
        Mt5IndicatorType.mfi => 'MFI($period)',
        Mt5IndicatorType.ad => 'A/D',
        Mt5IndicatorType.alligator => 'Alligator($fastPeriod,$slowPeriod,$signalPeriod)',
        Mt5IndicatorType.fractals => 'Fractals',
        Mt5IndicatorType.ao => 'AO',
        Mt5IndicatorType.ac => 'AC',
        Mt5IndicatorType.gator => 'Gator($fastPeriod,$slowPeriod,$signalPeriod)',
      };

  String get signature =>
      '$id|${type.name}|$period|${maMethod.name}|${applyTo.name}|$deviation|$sarStep|$sarMax|$fastPeriod|$slowPeriod|$signalPeriod|$kPeriod|$dPeriod|$slowing|${color.toARGB32()}';
}

class Mt5IndicatorSeries {
  const Mt5IndicatorSeries({
    required this.config,
    this.primary = const [],
    this.secondary = const [],
    this.tertiary = const [],
    this.quaternary = const [],
    this.quinary = const [],
  });

  final Mt5IndicatorConfig config;
  final List<double?> primary;
  final List<double?> secondary;
  final List<double?> tertiary;
  final List<double?> quaternary;
  final List<double?> quinary;
}

class Mt5IndicatorEngine {
  static List<double> _extractPrices(
    Mt5ApplyPrice applyTo,
    List<double> opens,
    List<double> highs,
    List<double> lows,
    List<double> closes,
  ) {
    final len = closes.length;
    return switch (applyTo) {
      Mt5ApplyPrice.close => closes,
      Mt5ApplyPrice.open => opens,
      Mt5ApplyPrice.high => highs,
      Mt5ApplyPrice.low => lows,
      Mt5ApplyPrice.median => List<double>.generate(len, (i) => (highs[i] + lows[i]) / 2, growable: false),
    };
  }

  static List<double?> computeMa(
    List<double> values,
    int period,
    Mt5MaMethod method,
  ) {
    final len = values.length;
    final out = List<double?>.filled(len, null);
    if (len == 0 || period <= 0 || len < period) return out;

    switch (method) {
      case Mt5MaMethod.sma:
        var sum = 0.0;
        for (var i = 0; i < len; i++) {
          sum += values[i];
          if (i >= period) sum -= values[i - period];
          if (i >= period - 1) out[i] = sum / period;
        }
        return out;

      case Mt5MaMethod.ema:
        var seed = 0.0;
        for (var i = 0; i < period; i++) {
          seed += values[i];
        }
        var ema = seed / period;
        out[period - 1] = ema;
        final k = 2.0 / (period + 1);
        for (var i = period; i < len; i++) {
          ema = values[i] * k + ema * (1 - k);
          out[i] = ema;
        }
        return out;

      case Mt5MaMethod.smma:
        var seed = 0.0;
        for (var i = 0; i < period; i++) {
          seed += values[i];
        }
        var smma = seed / period;
        out[period - 1] = smma;
        for (var i = period; i < len; i++) {
          smma = (smma * (period - 1) + values[i]) / period;
          out[i] = smma;
        }
        return out;

      case Mt5MaMethod.lwma:
        final denom = period * (period + 1) / 2;
        for (var i = period - 1; i < len; i++) {
          var weighted = 0.0;
          for (var j = 0; j < period; j++) {
            weighted += values[i - j] * (period - j);
          }
          out[i] = weighted / denom;
        }
        return out;
    }
  }

  static List<double?> _computeMaNullable(
    List<double?> values,
    int period,
    Mt5MaMethod method,
  ) {
    final valid = <double>[];
    final idx = <int>[];
    for (var i = 0; i < values.length; i++) {
      final v = values[i];
      if (v != null) {
        valid.add(v);
        idx.add(i);
      }
    }
    final ma = computeMa(valid, period, method);
    final out = List<double?>.filled(values.length, null);
    for (var k = 0; k < idx.length; k++) {
      out[idx[k]] = ma[k];
    }
    return out;
  }

  static List<double?> _shiftForward(List<double?> values, int shift) {
    final len = values.length;
    final out = List<double?>.filled(len, null);
    for (var i = 0; i < len; i++) {
      final target = i + shift;
      if (target >= 0 && target < len) {
        out[target] = values[i];
      }
    }
    return out;
  }

  static List<double?> _wilderSmooth(List<double> values, int period) {
    final len = values.length;
    final out = List<double?>.filled(len, null);
    if (len < period || period <= 0) return out;
    var sum = 0.0;
    for (var i = 0; i < period; i++) {
      sum += values[i];
    }
    var smoothed = sum / period;
    out[period - 1] = smoothed;
    for (var i = period; i < len; i++) {
      smoothed = (smoothed * (period - 1) + values[i]) / period;
      out[i] = smoothed;
    }
    return out;
  }

  static Mt5IndicatorSeries calculateOne(
    Mt5IndicatorConfig config, {
    required List<double> opens,
    required List<double> highs,
    required List<double> lows,
    required List<double> closes,
    required List<double> volumes,
  }) {
    final len = closes.length;
    if (len == 0) return Mt5IndicatorSeries(config: config);

    switch (config.type) {
      case Mt5IndicatorType.ma:
        final prices = _extractPrices(config.applyTo, opens, highs, lows, closes);
        return Mt5IndicatorSeries(
          config: config,
          primary: computeMa(prices, config.period, config.maMethod),
        );

      case Mt5IndicatorType.bollinger:
        final prices = _extractPrices(config.applyTo, opens, highs, lows, closes);
        final period = config.period.clamp(2, 500);
        final upper = List<double?>.filled(len, null);
        final middle = List<double?>.filled(len, null);
        final lower = List<double?>.filled(len, null);
        var sum = 0.0;
        var sqSum = 0.0;
        for (var i = 0; i < len; i++) {
          final v = prices[i];
          sum += v;
          sqSum += v * v;
          if (i >= period) {
            final old = prices[i - period];
            sum -= old;
            sqSum -= old * old;
          }
          if (i < period - 1) continue;
          final mean = sum / period;
          final variance = math.max(0.0, sqSum / period - mean * mean);
          final dev = math.sqrt(variance) * config.deviation;
          middle[i] = mean;
          upper[i] = mean + dev;
          lower[i] = mean - dev;
        }
        return Mt5IndicatorSeries(config: config, primary: upper, secondary: middle, tertiary: lower);

      case Mt5IndicatorType.envelopes:
        final prices = _extractPrices(config.applyTo, opens, highs, lows, closes);
        final ma = computeMa(prices, config.period.clamp(1, 500), config.maMethod);
        final upper = List<double?>.filled(len, null);
        final lower = List<double?>.filled(len, null);
        final factor = config.deviation / 100.0;
        for (var i = 0; i < len; i++) {
          final m = ma[i];
          if (m == null) continue;
          upper[i] = m * (1.0 + factor);
          lower[i] = m * (1.0 - factor);
        }
        return Mt5IndicatorSeries(config: config, primary: upper, secondary: lower);

      case Mt5IndicatorType.ichimoku:
        final tenkanP = config.fastPeriod.clamp(1, 200);
        final kijunP = config.slowPeriod.clamp(1, 200);
        final spanBP = config.signalPeriod.clamp(1, 300);
        double? midExtremum(int endIdx, int p) {
          if (endIdx < p - 1) return null;
          var hh = highs[endIdx];
          var ll = lows[endIdx];
          for (var j = 1; j < p; j++) {
            hh = math.max(hh, highs[endIdx - j]);
            ll = math.min(ll, lows[endIdx - j]);
          }
          return (hh + ll) / 2.0;
        }
        final tenkan = List<double?>.generate(len, (i) => midExtremum(i, tenkanP), growable: false);
        final kijun = List<double?>.generate(len, (i) => midExtremum(i, kijunP), growable: false);
        final spanARaw = List<double?>.generate(
          len,
          (i) => (tenkan[i] != null && kijun[i] != null) ? (tenkan[i]! + kijun[i]!) / 2.0 : null,
          growable: false,
        );
        final spanBRaw = List<double?>.generate(len, (i) => midExtremum(i, spanBP), growable: false);
        final spanA = _shiftForward(spanARaw, kijunP);
        final spanB = _shiftForward(spanBRaw, kijunP);
        final chikou = _shiftForward(closes.map<double?>((e) => e).toList(growable: false), -kijunP);
        return Mt5IndicatorSeries(
          config: config,
          primary: tenkan,
          secondary: kijun,
          tertiary: spanA,
          quaternary: spanB,
          quinary: chikou,
        );

      case Mt5IndicatorType.sar:
        final out = List<double?>.filled(len, null);
        if (len < 2) return Mt5IndicatorSeries(config: config, primary: out);
        final step = config.sarStep.clamp(0.001, 0.2);
        final maxAf = config.sarMax.clamp(step, 1.0);
        var isUp = closes[1] >= closes[0];
        var sar = isUp ? lows[0] : highs[0];
        var ep = isUp ? math.max(highs[0], highs[1]) : math.min(lows[0], lows[1]);
        var af = step;
        out[0] = sar;
        for (var i = 1; i < len; i++) {
          sar = sar + af * (ep - sar);
          if (isUp) {
            if (i >= 2) {
              sar = math.min(sar, math.min(lows[i - 1], lows[i - 2]));
            } else {
              sar = math.min(sar, lows[i - 1]);
            }
            if (lows[i] < sar) {
              isUp = false;
              sar = ep;
              ep = lows[i];
              af = step;
            } else if (highs[i] > ep) {
              ep = highs[i];
              af = math.min(maxAf, af + step);
            }
          } else {
            if (i >= 2) {
              sar = math.max(sar, math.max(highs[i - 1], highs[i - 2]));
            } else {
              sar = math.max(sar, highs[i - 1]);
            }
            if (highs[i] > sar) {
              isUp = true;
              sar = ep;
              ep = highs[i];
              af = step;
            } else if (lows[i] < ep) {
              ep = lows[i];
              af = math.min(maxAf, af + step);
            }
          }
          out[i] = sar;
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.stddev:
        final prices = _extractPrices(config.applyTo, opens, highs, lows, closes);
        final period = config.period.clamp(2, 500);
        final ma = computeMa(prices, period, config.maMethod);
        final out = List<double?>.filled(len, null);
        for (var i = period - 1; i < len; i++) {
          final mean = ma[i];
          if (mean == null) continue;
          var sumSq = 0.0;
          for (var j = 0; j < period; j++) {
            final d = prices[i - j] - mean;
            sumSq += d * d;
          }
          out[i] = math.sqrt(sumSq / period);
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.rsi:
        final prices = _extractPrices(config.applyTo, opens, highs, lows, closes);
        final period = config.period.clamp(2, 200);
        final out = List<double?>.filled(len, null);
        if (len <= period) return Mt5IndicatorSeries(config: config, primary: out);
        var gainTotal = 0.0;
        var lossTotal = 0.0;
        for (var i = 1; i <= period; i++) {
          final diff = prices[i] - prices[i - 1];
          if (diff > 0) {
            gainTotal += diff;
          } else if (diff < 0) {
            lossTotal -= diff;
          }
        }
        var avgGain = gainTotal / period;
        var avgLoss = lossTotal / period;
        double rsiVal() {
          if (avgLoss == 0) return avgGain == 0 ? 50.0 : 100.0;
          if (avgGain == 0) return 0.0;
          final rs = avgGain / avgLoss;
          return 100.0 - 100.0 / (1.0 + rs);
        }
        out[period] = rsiVal();
        for (var i = period + 1; i < len; i++) {
          final diff = prices[i] - prices[i - 1];
          final gain = diff > 0 ? diff : 0.0;
          final loss = diff < 0 ? -diff : 0.0;
          avgGain = (avgGain * (period - 1) + gain) / period;
          avgLoss = (avgLoss * (period - 1) + loss) / period;
          out[i] = rsiVal();
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.macd:
      case Mt5IndicatorType.osma:
        final prices = _extractPrices(config.applyTo, opens, highs, lows, closes);
        final fastP = math.max(1, math.min(config.fastPeriod, config.slowPeriod));
        final slowP = math.max(fastP + 1, math.max(config.fastPeriod, config.slowPeriod));
        final sigP = config.signalPeriod.clamp(1, 200);
        final fastEma = computeMa(prices, fastP, Mt5MaMethod.ema);
        final slowEma = computeMa(prices, slowP, Mt5MaMethod.ema);
        final main = List<double?>.filled(len, null);
        final signal = List<double?>.filled(len, null);
        final osma = List<double?>.filled(len, null);
        final validMain = <double>[];
        final validIndices = <int>[];
        for (var i = 0; i < len; i++) {
          final f = fastEma[i];
          final s = slowEma[i];
          if (f != null && s != null) {
            final v = f - s;
            main[i] = v;
            validMain.add(v);
            validIndices.add(i);
          }
        }
        final sigSeries = computeMa(validMain, sigP, Mt5MaMethod.sma);
        for (var k = 0; k < validIndices.length; k++) {
          final idx = validIndices[k];
          signal[idx] = sigSeries[k];
          if (sigSeries[k] != null && main[idx] != null) {
            osma[idx] = main[idx]! - sigSeries[k]!;
          }
        }
        if (config.type == Mt5IndicatorType.osma) {
          return Mt5IndicatorSeries(config: config, primary: osma);
        }
        return Mt5IndicatorSeries(config: config, primary: main, secondary: signal);

      case Mt5IndicatorType.stochastic:
        final kP = config.kPeriod.clamp(1, 200);
        final dP = config.dPeriod.clamp(1, 200);
        final slowing = config.slowing.clamp(1, 50);
        final kLine = List<double?>.filled(len, null);
        final dLine = List<double?>.filled(len, null);
        if (len < kP + slowing - 1) return Mt5IndicatorSeries(config: config, primary: kLine, secondary: dLine);
        final numList = List<double?>.filled(len, null);
        final denList = List<double?>.filled(len, null);
        for (var i = kP - 1; i < len; i++) {
          var hh = highs[i];
          var ll = lows[i];
          for (var j = 1; j < kP; j++) {
            hh = math.max(hh, highs[i - j]);
            ll = math.min(ll, lows[i - j]);
          }
          numList[i] = closes[i] - ll;
          denList[i] = hh - ll;
        }
        final validK = <double>[];
        final validKIndices = <int>[];
        for (var i = kP - 1 + slowing - 1; i < len; i++) {
          var sumNum = 0.0;
          var sumDen = 0.0;
          for (var j = 0; j < slowing; j++) {
            sumNum += numList[i - j] ?? 0.0;
            sumDen += denList[i - j] ?? 0.0;
          }
          final kVal = sumDen == 0 ? 50.0 : (sumNum / sumDen * 100.0).clamp(0.0, 100.0).toDouble();
          kLine[i] = kVal;
          validK.add(kVal);
          validKIndices.add(i);
        }
        final dSeries = computeMa(validK, dP, Mt5MaMethod.sma);
        for (var idx = 0; idx < validKIndices.length; idx++) {
          dLine[validKIndices[idx]] = dSeries[idx];
        }
        return Mt5IndicatorSeries(config: config, primary: kLine, secondary: dLine);

      case Mt5IndicatorType.atr:
        final period = config.period.clamp(1, 200);
        final tr = List<double>.filled(len, 0.0);
        for (var i = 0; i < len; i++) {
          final hl = highs[i] - lows[i];
          if (i == 0) {
            tr[i] = hl;
          } else {
            final hc = (highs[i] - closes[i - 1]).abs();
            final lc = (lows[i] - closes[i - 1]).abs();
            tr[i] = math.max(hl, math.max(hc, lc));
          }
        }
        return Mt5IndicatorSeries(config: config, primary: _wilderSmooth(tr, period));

      case Mt5IndicatorType.cci:
        final period = config.period.clamp(2, 200);
        final out = List<double?>.filled(len, null);
        if (len < period) return Mt5IndicatorSeries(config: config, primary: out);
        final tp = List<double>.generate(len, (i) => (highs[i] + lows[i] + closes[i]) / 3.0, growable: false);
        final sma = computeMa(tp, period, Mt5MaMethod.sma);
        for (var i = period - 1; i < len; i++) {
          final mean = sma[i]!;
          var md = 0.0;
          for (var j = 0; j < period; j++) {
            md += (tp[i - j] - mean).abs();
          }
          md /= period;
          out[i] = md == 0 ? 0.0 : (tp[i] - mean) / (0.015 * md);
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.adx:
        final period = config.period.clamp(2, 200);
        final adxOut = List<double?>.filled(len, null);
        final plusDiOut = List<double?>.filled(len, null);
        final minusDiOut = List<double?>.filled(len, null);
        if (len <= period) {
          return Mt5IndicatorSeries(config: config, primary: adxOut, secondary: plusDiOut, tertiary: minusDiOut);
        }
        final tr = List<double>.filled(len, 0.0);
        final plusDm = List<double>.filled(len, 0.0);
        final minusDm = List<double>.filled(len, 0.0);
        for (var i = 1; i < len; i++) {
          final upMove = highs[i] - highs[i - 1];
          final downMove = lows[i - 1] - lows[i];
          plusDm[i] = (upMove > downMove && upMove > 0) ? upMove : 0.0;
          minusDm[i] = (downMove > upMove && downMove > 0) ? downMove : 0.0;
          final hl = highs[i] - lows[i];
          final hc = (highs[i] - closes[i - 1]).abs();
          final lc = (lows[i] - closes[i - 1]).abs();
          tr[i] = math.max(hl, math.max(hc, lc));
        }
        final smTr = _wilderSmooth(tr.sublist(1), period);
        final smPlus = _wilderSmooth(plusDm.sublist(1), period);
        final smMinus = _wilderSmooth(minusDm.sublist(1), period);
        final dxValues = <double>[];
        final dxIndices = <int>[];
        for (var j = 0; j < smTr.length; j++) {
          final trVal = smTr[j];
          final pVal = smPlus[j];
          final mVal = smMinus[j];
          if (trVal == null || pVal == null || mVal == null || trVal == 0) continue;
          final pDi = 100.0 * pVal / trVal;
          final mDi = 100.0 * mVal / trVal;
          final candleIndex = j + 1;
          plusDiOut[candleIndex] = pDi;
          minusDiOut[candleIndex] = mDi;
          final sumDi = pDi + mDi;
          final dx = sumDi == 0 ? 0.0 : 100.0 * (pDi - mDi).abs() / sumDi;
          dxValues.add(dx);
          dxIndices.add(candleIndex);
        }
        final smAdx = _wilderSmooth(dxValues, period);
        for (var k = 0; k < dxIndices.length; k++) {
          adxOut[dxIndices[k]] = smAdx[k];
        }
        return Mt5IndicatorSeries(config: config, primary: adxOut, secondary: plusDiOut, tertiary: minusDiOut);

      case Mt5IndicatorType.wpr:
        final period = config.period.clamp(1, 200);
        final out = List<double?>.filled(len, null);
        for (var i = period - 1; i < len; i++) {
          var hh = highs[i];
          var ll = lows[i];
          for (var j = 1; j < period; j++) {
            hh = math.max(hh, highs[i - j]);
            ll = math.min(ll, lows[i - j]);
          }
          final den = hh - ll;
          out[i] = den == 0 ? -50.0 : -100.0 * (hh - closes[i]) / den;
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.momentum:
        final prices = _extractPrices(config.applyTo, opens, highs, lows, closes);
        final period = config.period.clamp(1, 200);
        final out = List<double?>.filled(len, null);
        for (var i = period; i < len; i++) {
          final prev = prices[i - period];
          out[i] = prev == 0 ? 100.0 : (prices[i] / prev) * 100.0;
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.rvi:
        final period = config.period.clamp(1, 200);
        final rvi = List<double?>.filled(len, null);
        final signal = List<double?>.filled(len, null);
        if (len < period + 3) return Mt5IndicatorSeries(config: config, primary: rvi, secondary: signal);
        final numArr = List<double?>.filled(len, null);
        final denArr = List<double?>.filled(len, null);
        for (var i = 3; i < len; i++) {
          numArr[i] = ((closes[i] - opens[i]) +
                  2 * (closes[i - 1] - opens[i - 1]) +
                  2 * (closes[i - 2] - opens[i - 2]) +
                  (closes[i - 3] - opens[i - 3])) /
              6.0;
          denArr[i] = ((highs[i] - lows[i]) +
                  2 * (highs[i - 1] - lows[i - 1]) +
                  2 * (highs[i - 2] - lows[i - 2]) +
                  (highs[i - 3] - lows[i - 3])) /
              6.0;
        }
        final smaNum = _computeMaNullable(numArr, period, Mt5MaMethod.sma);
        final smaDen = _computeMaNullable(denArr, period, Mt5MaMethod.sma);
        for (var i = 0; i < len; i++) {
          final n = smaNum[i];
          final d = smaDen[i];
          if (n != null && d != null && d != 0) {
            rvi[i] = n / d;
          }
        }
        for (var i = 3; i < len; i++) {
          final r0 = rvi[i];
          final r1 = rvi[i - 1];
          final r2 = rvi[i - 2];
          final r3 = rvi[i - 3];
          if (r0 != null && r1 != null && r2 != null && r3 != null) {
            signal[i] = (r0 + 2 * r1 + 2 * r2 + r3) / 6.0;
          }
        }
        return Mt5IndicatorSeries(config: config, primary: rvi, secondary: signal);

      case Mt5IndicatorType.demarker:
        final period = config.period.clamp(1, 200);
        final out = List<double?>.filled(len, null);
        if (len <= period) return Mt5IndicatorSeries(config: config, primary: out);
        final deMax = List<double>.filled(len, 0.0);
        final deMin = List<double>.filled(len, 0.0);
        for (var i = 1; i < len; i++) {
          deMax[i] = math.max(0.0, highs[i] - highs[i - 1]);
          deMin[i] = math.max(0.0, lows[i - 1] - lows[i]);
        }
        final smaMax = computeMa(deMax, period, Mt5MaMethod.sma);
        final smaMin = computeMa(deMin, period, Mt5MaMethod.sma);
        for (var i = period; i < len; i++) {
          final mx = smaMax[i];
          final mn = smaMin[i];
          if (mx != null && mn != null) {
            final sum = mx + mn;
            out[i] = sum == 0 ? 0.5 : mx / sum;
          }
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.force:
        final prices = _extractPrices(config.applyTo, opens, highs, lows, closes);
        final period = config.period.clamp(1, 200);
        final raw = List<double>.filled(len, 0.0);
        for (var i = 1; i < len; i++) {
          final vol = volumes[i] > 0 ? volumes[i] : 1.0;
          raw[i] = vol * (prices[i] - prices[i - 1]);
        }
        return Mt5IndicatorSeries(config: config, primary: computeMa(raw, period, config.maMethod));

      case Mt5IndicatorType.bulls:
        final period = config.period.clamp(1, 200);
        final ema = computeMa(closes, period, Mt5MaMethod.ema);
        final out = List<double?>.filled(len, null);
        for (var i = 0; i < len; i++) {
          if (ema[i] != null) out[i] = highs[i] - ema[i]!;
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.bears:
        final period = config.period.clamp(1, 200);
        final ema = computeMa(closes, period, Mt5MaMethod.ema);
        final out = List<double?>.filled(len, null);
        for (var i = 0; i < len; i++) {
          if (ema[i] != null) out[i] = lows[i] - ema[i]!;
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.trix:
        final prices = _extractPrices(config.applyTo, opens, highs, lows, closes);
        final period = config.period.clamp(1, 200);
        final e1 = computeMa(prices, period, Mt5MaMethod.ema);
        final e2 = _computeMaNullable(e1, period, Mt5MaMethod.ema);
        final e3 = _computeMaNullable(e2, period, Mt5MaMethod.ema);
        final out = List<double?>.filled(len, null);
        for (var i = 1; i < len; i++) {
          final curr = e3[i];
          final prev = e3[i - 1];
          if (curr != null && prev != null && prev != 0) {
            out[i] = (curr - prev) / prev * 100.0;
          }
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.volumes:
        return Mt5IndicatorSeries(
          config: config,
          primary: volumes.map<double?>((v) => v).toList(growable: false),
        );

      case Mt5IndicatorType.obv:
        final out = List<double?>.filled(len, null);
        var obv = 0.0;
        out[0] = obv;
        for (var i = 1; i < len; i++) {
          final vol = volumes[i] > 0 ? volumes[i] : 1.0;
          if (closes[i] > closes[i - 1]) {
            obv += vol;
          } else if (closes[i] < closes[i - 1]) {
            obv -= vol;
          }
          out[i] = obv;
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.mfi:
        final period = config.period.clamp(2, 200);
        final out = List<double?>.filled(len, null);
        if (len <= period) return Mt5IndicatorSeries(config: config, primary: out);
        final tp = List<double>.generate(len, (i) => (highs[i] + lows[i] + closes[i]) / 3.0, growable: false);
        for (var i = period; i < len; i++) {
          var pos = 0.0;
          var neg = 0.0;
          for (var j = 0; j < period; j++) {
            final idx = i - j;
            final vol = volumes[idx] > 0 ? volumes[idx] : 1.0;
            final mf = tp[idx] * vol;
            if (tp[idx] > tp[idx - 1]) {
              pos += mf;
            } else if (tp[idx] < tp[idx - 1]) {
              neg += mf;
            }
          }
          out[i] = neg == 0 ? (pos == 0 ? 50.0 : 100.0) : 100.0 - 100.0 / (1.0 + pos / neg);
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.ad:
        final out = List<double?>.filled(len, null);
        var acc = 0.0;
        for (var i = 0; i < len; i++) {
          final range = highs[i] - lows[i];
          final vol = volumes[i] > 0 ? volumes[i] : 1.0;
          final clv = range == 0 ? 0.0 : ((closes[i] - lows[i]) - (highs[i] - closes[i])) / range;
          acc += clv * vol;
          out[i] = acc;
        }
        return Mt5IndicatorSeries(config: config, primary: out);

      case Mt5IndicatorType.alligator:
        final median = _extractPrices(Mt5ApplyPrice.median, opens, highs, lows, closes);
        final jaw = _shiftForward(computeMa(median, config.fastPeriod.clamp(2, 200), Mt5MaMethod.smma), 8);
        final teeth = _shiftForward(computeMa(median, config.slowPeriod.clamp(2, 200), Mt5MaMethod.smma), 5);
        final lips = _shiftForward(computeMa(median, config.signalPeriod.clamp(2, 200), Mt5MaMethod.smma), 3);
        return Mt5IndicatorSeries(config: config, primary: jaw, secondary: teeth, tertiary: lips);

      case Mt5IndicatorType.fractals:
        final upFractals = List<double?>.filled(len, null);
        final downFractals = List<double?>.filled(len, null);
        for (var i = 2; i < len - 2; i++) {
          if (highs[i] > highs[i - 1] &&
              highs[i] > highs[i - 2] &&
              highs[i] >= highs[i + 1] &&
              highs[i] > highs[i + 2]) {
            upFractals[i] = highs[i];
          }
          if (lows[i] < lows[i - 1] &&
              lows[i] < lows[i - 2] &&
              lows[i] <= lows[i + 1] &&
              lows[i] < lows[i + 2]) {
            downFractals[i] = lows[i];
          }
        }
        return Mt5IndicatorSeries(config: config, primary: upFractals, secondary: downFractals);

      case Mt5IndicatorType.ao:
      case Mt5IndicatorType.ac:
        final median = _extractPrices(Mt5ApplyPrice.median, opens, highs, lows, closes);
        final sma5 = computeMa(median, 5, Mt5MaMethod.sma);
        final sma34 = computeMa(median, 34, Mt5MaMethod.sma);
        final ao = List<double?>.filled(len, null);
        for (var i = 0; i < len; i++) {
          if (sma5[i] != null && sma34[i] != null) {
            ao[i] = sma5[i]! - sma34[i]!;
          }
        }
        if (config.type == Mt5IndicatorType.ao) {
          return Mt5IndicatorSeries(config: config, primary: ao);
        }
        final aoSma5 = _computeMaNullable(ao, 5, Mt5MaMethod.sma);
        final ac = List<double?>.filled(len, null);
        for (var i = 0; i < len; i++) {
          if (ao[i] != null && aoSma5[i] != null) {
            ac[i] = ao[i]! - aoSma5[i]!;
          }
        }
        return Mt5IndicatorSeries(config: config, primary: ac);

      case Mt5IndicatorType.gator:
        final median = _extractPrices(Mt5ApplyPrice.median, opens, highs, lows, closes);
        final jaw = _shiftForward(computeMa(median, config.fastPeriod.clamp(2, 200), Mt5MaMethod.smma), 8);
        final teeth = _shiftForward(computeMa(median, config.slowPeriod.clamp(2, 200), Mt5MaMethod.smma), 5);
        final lips = _shiftForward(computeMa(median, config.signalPeriod.clamp(2, 200), Mt5MaMethod.smma), 3);
        final upper = List<double?>.filled(len, null);
        final lower = List<double?>.filled(len, null);
        for (var i = 0; i < len; i++) {
          if (jaw[i] != null && teeth[i] != null) {
            upper[i] = (jaw[i]! - teeth[i]!).abs();
          }
          if (teeth[i] != null && lips[i] != null) {
            lower[i] = -(teeth[i]! - lips[i]!).abs();
          }
        }
        return Mt5IndicatorSeries(config: config, primary: upper, secondary: lower);
    }
  }
}

const List<Color> _mt5Palette = <Color>[
  Color(0xFF8B5CF6),
  Color(0xFF2563EB),
  Color(0xFF10B981),
  Color(0xFFF59E0B),
  Color(0xFFEF4444),
  Color(0xFF06B6D4),
  Color(0xFFEC4899),
  Color(0xFF6366F1),
];

Future<List<Mt5IndicatorConfig>?> showMt5IndicatorsSheet(
  BuildContext context, {
  required List<Mt5IndicatorConfig> activeIndicators,
}) async {
  var current = List<Mt5IndicatorConfig>.from(activeIndicators);
  final scheme = Theme.of(context).colorScheme;
  final isDark = Theme.of(context).brightness == Brightness.dark;

  return showModalBottomSheet<List<Mt5IndicatorConfig>>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: scheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setSheetState) {
        Future<void> openConfig({
          required Mt5IndicatorConfig initial,
          required bool isNew,
        }) async {
          final updated = await _showMt5IndicatorConfigSheet(
            sheetContext,
            initial: initial,
            isNew: isNew,
          );
          if (updated == null) return;
          setSheetState(() {
            if (isNew) {
              current = [...current, updated];
            } else {
              current = current.map((item) => item.id == updated.id ? updated : item).toList();
            }
          });
        }

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.82,
          minChildSize: 0.45,
          maxChildSize: 0.94,
          builder: (context, scrollController) => Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334B6E) : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 12, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'MT5 Indicators',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (current.isNotEmpty)
                      TextButton(
                        onPressed: () => setSheetState(() => current = []),
                        child: const Text('Clear all'),
                      ),
                    FilledButton(
                      onPressed: () => Navigator.of(sheetContext).pop(current),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: const Text('Apply', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  children: [
                    if (current.isNotEmpty) ...[
                      Text(
                        'ACTIVE ON CHART (${current.length})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final item in current)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.5)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(color: item.color, shape: BoxShape.circle),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.shortLabel,
                                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                                    ),
                                    Text(
                                      item.type.isOverlay ? 'Main Chart' : 'Indicator Window',
                                      style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Edit parameters',
                                icon: const Icon(Icons.tune_rounded, size: 19),
                                onPressed: () => openConfig(initial: item, isNew: false),
                              ),
                              IconButton(
                                tooltip: 'Remove',
                                icon: const Icon(Icons.delete_outline_rounded, size: 19, color: Color(0xFFDC2626)),
                                onPressed: () => setSheetState(() {
                                  current = current.where((c) => c.id != item.id).toList();
                                }),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                    for (final category in Mt5IndicatorCategory.values) ...[
                      Text(
                        category.label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final type in Mt5IndicatorType.values.where((t) => t.category == category))
                        _IndicatorCatalogTile(
                          type: type,
                          onTap: () => openConfig(
                            initial: Mt5IndicatorConfig.defaults(type),
                            isNew: true,
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _IndicatorCatalogTile extends StatelessWidget {
  const _IndicatorCatalogTile({required this.type, required this.onTap});

  final Mt5IndicatorType type;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: ListTile(
        dense: true,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text(type.displayName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Text(type.subtitle, style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
        trailing: Icon(Icons.add_circle_outline_rounded, color: scheme.primary),
        onTap: onTap,
      ),
    );
  }
}

Future<Mt5IndicatorConfig?> _showMt5IndicatorConfigSheet(
  BuildContext context, {
  required Mt5IndicatorConfig initial,
  required bool isNew,
}) async {
  var draft = initial;
  final periodCtrl = TextEditingController(text: '${initial.period}');
  final deviationCtrl = TextEditingController(text: '${initial.deviation}');
  final stepCtrl = TextEditingController(text: '${initial.sarStep}');
  final maxCtrl = TextEditingController(text: '${initial.sarMax}');
  final fastCtrl = TextEditingController(text: '${initial.fastPeriod}');
  final slowCtrl = TextEditingController(text: '${initial.slowPeriod}');
  final sigCtrl = TextEditingController(text: '${initial.signalPeriod}');
  final kCtrl = TextEditingController(text: '${initial.kPeriod}');
  final dCtrl = TextEditingController(text: '${initial.dPeriod}');
  final slowingCtrl = TextEditingController(text: '${initial.slowing}');
  String? errorText;

  final hasPeriod = initial.type == Mt5IndicatorType.ma ||
      initial.type == Mt5IndicatorType.bollinger ||
      initial.type == Mt5IndicatorType.envelopes ||
      initial.type == Mt5IndicatorType.stddev ||
      initial.type == Mt5IndicatorType.adx ||
      initial.type == Mt5IndicatorType.rsi ||
      initial.type == Mt5IndicatorType.atr ||
      initial.type == Mt5IndicatorType.cci ||
      initial.type == Mt5IndicatorType.wpr ||
      initial.type == Mt5IndicatorType.momentum ||
      initial.type == Mt5IndicatorType.rvi ||
      initial.type == Mt5IndicatorType.demarker ||
      initial.type == Mt5IndicatorType.force ||
      initial.type == Mt5IndicatorType.bulls ||
      initial.type == Mt5IndicatorType.bears ||
      initial.type == Mt5IndicatorType.trix ||
      initial.type == Mt5IndicatorType.mfi;

  final hasMethod = initial.type == Mt5IndicatorType.ma ||
      initial.type == Mt5IndicatorType.envelopes ||
      initial.type == Mt5IndicatorType.stddev ||
      initial.type == Mt5IndicatorType.force;

  final hasApplyTo = initial.type == Mt5IndicatorType.ma ||
      initial.type == Mt5IndicatorType.bollinger ||
      initial.type == Mt5IndicatorType.envelopes ||
      initial.type == Mt5IndicatorType.stddev ||
      initial.type == Mt5IndicatorType.rsi ||
      initial.type == Mt5IndicatorType.macd ||
      initial.type == Mt5IndicatorType.osma ||
      initial.type == Mt5IndicatorType.momentum ||
      initial.type == Mt5IndicatorType.force ||
      initial.type == Mt5IndicatorType.trix;

  final hasTriplePeriod = initial.type == Mt5IndicatorType.macd ||
      initial.type == Mt5IndicatorType.osma ||
      initial.type == Mt5IndicatorType.ichimoku ||
      initial.type == Mt5IndicatorType.alligator ||
      initial.type == Mt5IndicatorType.gator;

  try {
    return await showModalBottomSheet<Mt5IndicatorConfig>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) {
          final scheme = Theme.of(ctx).colorScheme;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              14,
              20,
              MediaQuery.of(ctx).viewInsets.bottom + MediaQuery.of(ctx).padding.bottom + 20,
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
                        color: scheme.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    initial.type.displayName,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    initial.type.isOverlay ? 'Main Chart Window' : 'Separate Indicator Window',
                    style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 16),
                  if (hasPeriod) ...[
                    TextField(
                      controller: periodCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Period'),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (hasMethod) ...[
                    DropdownButtonFormField<Mt5MaMethod>(
                      initialValue: draft.maMethod,
                      decoration: const InputDecoration(labelText: 'MA Method'),
                      items: Mt5MaMethod.values
                          .map((m) => DropdownMenuItem(value: m, child: Text(m.label)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => draft = draft.copyWith(maMethod: v));
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (initial.type == Mt5IndicatorType.bollinger || initial.type == Mt5IndicatorType.envelopes) ...[
                    TextField(
                      controller: deviationCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: initial.type == Mt5IndicatorType.envelopes ? 'Deviation (%)' : 'Deviations',
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (hasApplyTo) ...[
                    DropdownButtonFormField<Mt5ApplyPrice>(
                      initialValue: draft.applyTo,
                      decoration: const InputDecoration(labelText: 'Apply to'),
                      items: Mt5ApplyPrice.values
                          .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => draft = draft.copyWith(applyTo: v));
                      },
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (initial.type == Mt5IndicatorType.sar) ...[
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: stepCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Step'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: maxCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(labelText: 'Maximum'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                  ],
                  if (hasTriplePeriod) ...[
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: fastCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: initial.type == Mt5IndicatorType.ichimoku
                                ? 'Tenkan'
                                : (initial.type == Mt5IndicatorType.alligator || initial.type == Mt5IndicatorType.gator)
                                    ? 'Jaw'
                                    : 'Fast EMA',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: slowCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: initial.type == Mt5IndicatorType.ichimoku
                                ? 'Kijun'
                                : (initial.type == Mt5IndicatorType.alligator || initial.type == Mt5IndicatorType.gator)
                                    ? 'Teeth'
                                    : 'Slow EMA',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: sigCtrl,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: initial.type == Mt5IndicatorType.ichimoku
                                ? 'Senkou B'
                                : (initial.type == Mt5IndicatorType.alligator || initial.type == Mt5IndicatorType.gator)
                                    ? 'Lips'
                                    : 'MACD SMA',
                          ),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                  ],
                  if (initial.type == Mt5IndicatorType.stochastic) ...[
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: kCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: '%K Period'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: dCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: '%D Period'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: slowingCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(labelText: 'Slowing'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 4),
                  Text('Style Color', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final color in _mt5Palette)
                        GestureDetector(
                          onTap: () => setState(() => draft = draft.copyWith(color: color)),
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: color,
                              shape: BoxShape.circle,
                              border: draft.color.toARGB32() == color.toARGB32()
                                  ? Border.all(color: scheme.onSurface, width: 2.5)
                                  : null,
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (errorText != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorText!,
                      style: const TextStyle(color: Color(0xFFDC2626), fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () {
                      final p = int.tryParse(periodCtrl.text.trim());
                      final dev = double.tryParse(deviationCtrl.text.trim());
                      final st = double.tryParse(stepCtrl.text.trim());
                      final mx = double.tryParse(maxCtrl.text.trim());
                      final fp = int.tryParse(fastCtrl.text.trim());
                      final sp = int.tryParse(slowCtrl.text.trim());
                      final sg = int.tryParse(sigCtrl.text.trim());
                      final kp = int.tryParse(kCtrl.text.trim());
                      final dp = int.tryParse(dCtrl.text.trim());
                      final slw = int.tryParse(slowingCtrl.text.trim());

                      final isMacd = initial.type == Mt5IndicatorType.macd || initial.type == Mt5IndicatorType.osma;
                      if (p == null || p < 1 || p > 500 ||
                          dev == null || dev <= 0 ||
                          st == null || st <= 0 ||
                          mx == null || mx < st ||
                          fp == null || fp < 1 ||
                          sp == null || sp < 1 || (isMacd && sp <= fp) ||
                          sg == null || sg < 1 ||
                          kp == null || kp < 1 ||
                          dp == null || dp < 1 ||
                          slw == null || slw < 1) {
                        setState(() => errorText = 'Enter valid positive MT5 parameter values.');
                        return;
                      }
                      Navigator.of(ctx).pop(
                        draft.copyWith(
                          period: p,
                          deviation: dev,
                          sarStep: st,
                          sarMax: mx,
                          fastPeriod: fp,
                          slowPeriod: sp,
                          signalPeriod: sg,
                          kPeriod: kp,
                          dPeriod: dp,
                          slowing: slw,
                        ),
                      );
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: Text(
                      isNew ? 'Add Indicator' : 'Save Parameters',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  } finally {
    periodCtrl.dispose();
    deviationCtrl.dispose();
    stepCtrl.dispose();
    maxCtrl.dispose();
    fastCtrl.dispose();
    slowCtrl.dispose();
    sigCtrl.dispose();
    kCtrl.dispose();
    dCtrl.dispose();
    slowingCtrl.dispose();
  }
}
