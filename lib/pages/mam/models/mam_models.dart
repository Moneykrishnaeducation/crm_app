import 'package:crm_app/app_notifications.dart';
import 'package:crm_app/pages/funds_action_dialog.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:crm_app/utils/app_error_message.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// -----------------------------------------------------------------------------
// DATA MODELS
// -----------------------------------------------------------------------------

/// Master MAM trading account managed by a strategy provider.
class MamMasterAccount {
  MamMasterAccount({
    required this.name,
    required this.login,
    required this.profitShare,
    required this.leverage,
    required this.balance,
    required this.status,
    required this.risk,
    required this.payout,
    this.allocationMethod = 'Lot Proportional',
    this.investorsCount = 0,
    this.totalAum = 0.0,
    this.monthlyGain = 0.0,
    this.server = 'VTindex-MT5',
    this.tradingPlatform = 'MetaTrader 5 (MT5)',
    this.algoTrading = 'Manual',
    this.pendingRelease = 0.00,
    this.releasedPayout = 0.00,
    this.pendingWallet = 0.00,
    this.totalSettled = 0.00,
    this.tradesProcessed = 0,
  });

  String name;
  String login;
  double profitShare;
  String leverage;
  double balance;
  String status; // 'Active', 'Paused', 'Disabled'
  String risk;
  String payout;
  String allocationMethod;
  int investorsCount;
  double totalAum;
  double monthlyGain;
  String server;
  String tradingPlatform;
  String algoTrading;
  double pendingRelease;
  double releasedPayout;
  double pendingWallet;
  double totalSettled;
  int tradesProcessed;

  /// Placeholder items used by skeleton loaders while master accounts load.
  static List<MamMasterAccount> skeletonSamples() => List.generate(
    2,
    (i) => MamMasterAccount(
      name: 'Alpha Quant Yield Fund ${i + 1}',
      login: '1000${i + 1}',
      profitShare: 20.0,
      leverage: '1:500',
      balance: 50000.0 * (i + 1),
      status: 'Active',
      risk: 'Medium',
      payout: 'Bi-Weekly',
      allocationMethod: 'Lot Proportional',
      investorsCount: 14 + (i * 8),
      totalAum: 125000.0 * (i + 1),
      monthlyGain: 14.8,
      server: 'VTIndex-Live',
    ),
  );
}

/// Client-owned MAM investor account linked to a master strategy.
class MamInvestorAccount {
  MamInvestorAccount({
    required this.accountId,
    required this.alias,
    required this.masterAccountId,
    required this.balance,
    required this.totalProfit,
    required this.profitShare,
    required this.isCopying,
    this.riskLevel = '',
    this.leverage = '',
    this.copyMode = 'balance_ratio',
    this.copyFactor = 1.0,
    this.dualTradeEnabled = false,
    this.multiTradeCount = 1,
    this.investorAllowCopy = false,
  });

  final String accountId;
  final String alias;
  final String masterAccountId;
  final double balance;
  final double totalProfit;
  final double profitShare;
  final bool isCopying;
  final String riskLevel;
  final String leverage;
  final String copyMode;
  final double copyFactor;
  final bool dualTradeEnabled;
  final int multiTradeCount;
  final bool investorAllowCopy;

  /// Placeholder items used by skeleton loaders while investor accounts load.
  static List<MamInvestorAccount> skeletonSamples() => [
    MamInvestorAccount(
      accountId: '9042101',
      alias: 'Alpha Quant Yield Investment',
      masterAccountId: '8401001',
      balance: 12500.00,
      totalProfit: 1840.50,
      profitShare: 20.0,
      isCopying: true,
      riskLevel: 'Medium',
      leverage: '1:500',
    ),
    MamInvestorAccount(
      accountId: '9042188',
      alias: 'Steady FX Growth Investment',
      masterAccountId: '8401045',
      balance: 6400.00,
      totalProfit: 520.00,
      profitShare: 25.0,
      isCopying: false,
      riskLevel: 'Low',
      leverage: '1:200',
    ),
  ];
}

/// Subscription summary model shared across MAM overview and investor views.
class MamInvestmentSubscription {
  MamInvestmentSubscription({
    required this.id,
    required this.poolName,
    required this.managerLogin,
    required this.initialCapital,
    required this.currentEquity,
    required this.unrealizedPnl,
    required this.allocationMethod,
    required this.feePercentage,
    required this.joinedDate,
    required this.isMirroringActive,
    required this.riskLevel,
  });

  final String id;
  final String poolName;
  final String managerLogin;
  final double initialCapital;
  double currentEquity;
  double unrealizedPnl;
  final String allocationMethod;
  final double feePercentage;
  final String joinedDate;
  bool isMirroringActive;
  final String riskLevel;

  double get returnPercentage => initialCapital == 0
      ? 0
      : ((currentEquity - initialCapital) / initialCapital) * 100;

  /// Placeholder items used by skeleton loaders while subscriptions load.
  static List<MamInvestmentSubscription> skeletonSamples() => [
    MamInvestmentSubscription(
      id: '9042101',
      poolName: 'Alpha Quant Yield Investment',
      managerLogin: '8401001',
      initialCapital: 10000.00,
      currentEquity: 11840.50,
      unrealizedPnl: 420.25,
      allocationMethod: 'Balance Ratio',
      feePercentage: 20.0,
      joinedDate: '2026-01-15',
      isMirroringActive: true,
      riskLevel: 'Medium',
    ),
  ];
}

/// Discoverable MAM manager pool available for client investment.
class AvailableMamPool {
  AvailableMamPool({
    required this.id,
    required this.name,
    required this.traderHandle,
    required this.winRate,
    required this.monthlyRoi,
    required this.maxDrawdown,
    required this.copiersCount,
    required this.totalAum,
    required this.riskScore,
    required this.performanceFee,
    required this.minDeposit,
    required this.pairs,
    required this.isVerified,
    this.managerName = '',
    this.leverage = '',
    this.balance = 0,
    this.equity = 0,
    this.accountAge = '',
    this.totalProfit = 0,
    this.totalDeposits = 0,
    this.totalWithdrawals = 0,
    this.profitSharingPercentage = 0,
    this.historicalGrowth = '0.00%',
    this.isEnabled = true,
  });

  final String id;
  final String name;
  final String traderHandle;
  final double winRate;
  final double monthlyRoi;
  final double maxDrawdown;
  int copiersCount;
  double totalAum;
  final String riskScore;
  final double performanceFee;
  final double minDeposit;
  final List<String> pairs;
  final bool isVerified;
  final String managerName;
  final String leverage;
  final double balance;
  final double equity;
  final String accountAge;
  final double totalProfit;
  final double totalDeposits;
  final double totalWithdrawals;
  final double profitSharingPercentage;
  final String historicalGrowth;
  final bool isEnabled;

  /// Placeholder items used by skeleton loaders while available pools load.
  static List<AvailableMamPool> skeletonSamples() => List.generate(
    3,
    (i) => AvailableMamPool(
      id: 'POOL_${i + 1}',
      name: 'Global FX Growth Pool ${i + 1}',
      traderHandle: '@pro_manager_${i + 1}',
      winRate: 78.5,
      monthlyRoi: 16.4,
      maxDrawdown: 5.2,
      copiersCount: 120 + (i * 45),
      totalAum: 450000.0,
      riskScore: '3',
      performanceFee: 15.0,
      minDeposit: 500.0,
      pairs: const ['EURUSD', 'GBPUSD', 'XAUUSD'],
      isVerified: true,
      managerName: 'Alex Vance',
      leverage: '1:500',
    ),
  );
}

/// Manager profile payload used by profile and allocation modals.
class MamManagerProfileData {
  const MamManagerProfileData({
    required this.name,
    required this.login,
    this.isLive = false,
    this.accountBalance = 0.0,
    this.currentEquity = 0.0,
    this.performanceFee = 0.0,
    this.historicalGrowth = 0.0,
    this.riskProfile = 'Unknown',
    this.trackRecordDays = 0,
    this.execution = '',
    this.isVerified = false,
  });

  final String name;
  final String login;
  final bool isLive;
  final double accountBalance;
  final double currentEquity;
  final double performanceFee;
  final double historicalGrowth;
  final String riskProfile;
  final int trackRecordDays;
  final String execution;
  final bool isVerified;

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) {
      return double.tryParse(value.replaceAll(',', '').trim()) ?? 0.0;
    }
    return 0.0;
  }

  static int _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim()) ?? 0;
    return 0;
  }

  static dynamic _tryGet(dynamic Function() getter) {
    try {
      return getter();
    } on NoSuchMethodError {
      return null;
    }
  }

  /// Safely builds a profile snapshot from either a raw API map or pool model.
  factory MamManagerProfileData.fromPool(dynamic pool) {
    try {
      if (pool is Map) {
        final name = pool['name']?.toString() ?? '';
        final rawLogin = (pool['id'] ?? pool['login'] ?? '').toString();
        final login = rawLogin.replaceAll(RegExp(r'[^0-9]'), '');
        final status = pool['status']?.toString().toLowerCase() ?? '';
        final isEnabled = pool['is_enabled'] ?? pool['isEnabled'];

        return MamManagerProfileData(
          name: name,
          login: login,
          isLive: status.isNotEmpty
              ? status == 'active'
              : (isEnabled is bool ? isEnabled : true),
          accountBalance: _toDouble(pool['balance'] ?? pool['totalAum']),
          currentEquity: _toDouble(
            pool['currentEquity'] ?? pool['equity'] ?? pool['totalAum'],
          ),
          performanceFee: _toDouble(pool['performanceFee']),
          historicalGrowth: _toDouble(pool['monthlyRoi']),
          riskProfile: pool['riskScore']?.toString() ?? 'Unknown',
          trackRecordDays: _toInt(
            pool['trackRecordDays'] ?? pool['accountAge'],
          ),
          execution: pool['execution']?.toString() ?? '',
          isVerified: pool['isVerified'] == true,
        );
      }

      final name = _tryGet(() => pool.name)?.toString() ?? '';
      final rawLogin = _tryGet(() => pool.id)?.toString() ?? '';
      final login = rawLogin.replaceAll(RegExp(r'[^0-9]'), '');
      final status = _tryGet(() => pool.status)?.toString().toLowerCase() ?? '';
      final isEnabled = _tryGet(() => pool.isEnabled);
      final totalAum = _tryGet(() => pool.totalAum);
      final balance = _tryGet(() => pool.balance);
      final currentEquity = _tryGet(() => pool.currentEquity);
      final equity = _tryGet(() => pool.equity);

      return MamManagerProfileData(
        name: name,
        login: login,
        isLive: status.isNotEmpty
            ? status == 'active'
            : (isEnabled is bool ? isEnabled : true),
        accountBalance: _toDouble(balance ?? totalAum),
        currentEquity: _toDouble(currentEquity ?? equity ?? totalAum),
        performanceFee: _toDouble(_tryGet(() => pool.performanceFee)),
        historicalGrowth: _toDouble(_tryGet(() => pool.monthlyRoi)),
        riskProfile: _tryGet(() => pool.riskScore)?.toString() ?? 'Unknown',
        trackRecordDays: _toInt(
          _tryGet(() => pool.trackRecordDays) ?? _tryGet(() => pool.accountAge),
        ),
        execution: _tryGet(() => pool.execution)?.toString() ?? '',
        isVerified: _tryGet(() => pool.isVerified) == true,
      );
    } catch (error, stackTrace) {
      debugPrint('MAM manager profile parsing failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      return const MamManagerProfileData(name: '', login: '');
    }
  }

  /// Builds a profile snapshot from an owned [MamMasterAccount].
  factory MamManagerProfileData.fromMaster(MamMasterAccount master) {
    return MamManagerProfileData(
      name: master.name,
      login: master.login,
      isLive: master.status.toLowerCase() == 'active',
      accountBalance: master.balance,
      currentEquity: master.balance,
      performanceFee: master.profitShare,
      historicalGrowth: master.monthlyGain,
      riskProfile: master.risk,
      trackRecordDays: 0,
      execution: 'Unknown',
      isVerified: false,
    );
  }
}

/// Detailed investor account workspace model including copy settings & credentials.
class InvestorAccountData {
  InvestorAccountData({
    required this.accountId,
    required this.masterAccountId,
    required this.alias,
    required this.platform,
    required this.server,
    required this.balance,
    required this.totalProfit,
    required this.profitShare,
    required this.riskLevel,
    required this.leverage,
    this.isCopying = true,
    this.scalingMethod = 'BALANCE RATIO',
    this.multiplicationFactor = 1.00,
    this.orderCloning = false,
    this.cloneCount = 1,
    this.tradingPassword = '••••••••••',
    this.investorPassword = '••••••••••',
    this.authToken = 'VT-MT5-LIVE-TOKEN-994102-SECURE',
  });

  final String accountId;
  final String masterAccountId;
  String alias;
  final String platform;
  final String server;
  double balance;
  double totalProfit;
  double profitShare;
  String riskLevel;
  String leverage;
  bool isCopying;
  String scalingMethod; // 'BALANCE RATIO' or 'FIXED RATIO'
  double multiplicationFactor;
  bool orderCloning;
  int cloneCount;
  String tradingPassword;
  String investorPassword;
  String authToken;
}

// -----------------------------------------------------------------------------
// UNIFIED THEME TOKENS & DECORATIONS
// -----------------------------------------------------------------------------

/// Consolidated theme color palette for all MAM pages, workspaces, and modals.
class MamColors {
  const MamColors({
    required this.isDark,
    required this.bg,
    required this.card,
    required this.subCard,
    required this.border,
    required this.subBorder,
    required this.text,
    required this.muted,
    required this.blue,
    required this.blueLight,
    required this.blueBorder,
    required this.gold,
    required this.goldLight,
    required this.goldBorder,
    required this.green,
    required this.greenLight,
    required this.greenBorder,
    required this.red,
    required this.redLight,
    required this.redBorder,
    required this.navy,
  });

  static const Color brandBlue = Color(0xFF0B2B60);
  static const Color brandBlueDark = Color(0xFF6DA2F5);
  static const Color brandDeepBlue = Color(0xFF154C89);
  static const Color brandNavy = Color(0xFF071B39);
  static const Color brandGold = Color(0xFFF59E0B);
  static const Color brandGreen = Color(0xFF10B981);
  static const Color brandRed = Color(0xFFEF4444);
  static const Color liveBlue = Color(0xFF0B2B60);
  static const Color liveRed = Color(0xFFEF476F);

  final bool isDark;
  final Color bg;
  final Color card;
  final Color subCard;
  final Color border;
  final Color subBorder;
  final Color text;
  final Color muted;
  final Color blue;
  final Color blueLight;
  final Color blueBorder;
  final Color gold;
  final Color goldLight;
  final Color goldBorder;
  final Color green;
  final Color greenLight;
  final Color greenBorder;
  final Color red;
  final Color redLight;
  final Color redBorder;
  final Color navy;

  static bool isDarkMode(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color textOf(BuildContext context) =>
      isDarkMode(context) ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A);

  static Color mutedOf(BuildContext context) =>
      isDarkMode(context) ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

  static Color borderOf(BuildContext context) =>
      isDarkMode(context) ? const Color(0xFF263750) : const Color(0xFFE2E8F0);

  static Color cardOf(BuildContext context) =>
      isDarkMode(context) ? const Color(0xFF17243A) : Colors.white;

  static Color subCardOf(BuildContext context) =>
      isDarkMode(context) ? const Color(0xFF101D31) : const Color(0xFFF7F9FC);

  factory MamColors.of(BuildContext context) {
    final isDark = isDarkMode(context);
    return MamColors(
      isDark: isDark,
      bg: isDark ? const Color(0xFF08152D) : const Color(0xFFF4F7FB),
      card: isDark ? const Color(0xFF17243A) : Colors.white,
      subCard: isDark ? const Color(0xFF101D31) : const Color(0xFFF7F9FC),
      border: isDark ? const Color(0xFF263750) : const Color(0xFFE2E8F0),
      subBorder: isDark ? const Color(0xFF1E2E48) : const Color(0xFFEDF2F7),
      text: isDark ? const Color(0xFFF8FAFC) : const Color(0xFF0F172A),
      muted: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
      blue: isDark ? brandBlueDark : brandBlue,
      blueLight: isDark ? const Color(0xFF1E2E48) : const Color(0xFFEFF6FF),
      blueBorder: isDark
          ? brandBlueDark.withValues(alpha: 0.35)
          : const Color(0xFFBFDBFE),
      gold: brandGold,
      goldLight: isDark ? const Color(0xFF2D2619) : const Color(0xFFFEFCE8),
      goldBorder: isDark
          ? brandGold.withValues(alpha: 0.35)
          : const Color(0xFFFEF08A),
      green: brandGreen,
      greenLight: isDark ? const Color(0xFF132D28) : const Color(0xFFECFDF5),
      greenBorder: isDark
          ? brandGreen.withValues(alpha: 0.35)
          : const Color(0xFFA7F3D0),
      red: brandRed,
      redLight: isDark ? const Color(0xFF3B2028) : const Color(0xFFFEF2F2),
      redBorder: isDark
          ? brandRed.withValues(alpha: 0.35)
          : const Color(0xFFFECACA),
      navy: brandNavy,
    );
  }
}

/// Shared MAM typography tokens (Inter + Roboto Mono with tabular numerals).
abstract final class MamType {
  static TextStyle heading(
    BuildContext context, {
    double size = 18,
    FontWeight weight = FontWeight.w700,
    Color? color,
    double? letterSpacing,
  }) => GoogleFonts.inter(
    color: color ?? MamColors.textOf(context),
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing ?? -0.3,
  );

  static TextStyle body(
    BuildContext context, {
    double size = 13,
    FontWeight weight = FontWeight.w500,
    Color? color,
    double? height,
  }) => GoogleFonts.inter(
    color: color ?? MamColors.textOf(context),
    fontSize: size,
    fontWeight: weight,
    height: height,
  );

  static TextStyle label(
    BuildContext context, {
    double size = 10.5,
    FontWeight weight = FontWeight.w700,
    Color? color,
    double letterSpacing = 0.5,
  }) => GoogleFonts.inter(
    color: color ?? MamColors.mutedOf(context),
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
  );

  static TextStyle figure(
    BuildContext context, {
    double size = 15,
    FontWeight weight = FontWeight.w700,
    Color? color,
  }) => GoogleFonts.inter(
    color: color ?? MamColors.textOf(context),
    fontSize: size,
    fontWeight: weight,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  static TextStyle mono(
    BuildContext context, {
    double size = 13,
    FontWeight weight = FontWeight.w600,
    Color? color,
    double? letterSpacing,
  }) => GoogleFonts.robotoMono(
    color: color ?? MamColors.textOf(context),
    fontSize: size,
    fontWeight: weight,
    letterSpacing: letterSpacing,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// Shared card, sub-card, and input decoration helpers for consistent MAM styling.
abstract final class MamDecorations {
  static BoxDecoration card(
    BuildContext context, {
    double radius = 16,
    Color? color,
    Color? borderColor,
    Gradient? gradient,
  }) {
    final c = MamColors.of(context);
    return BoxDecoration(
      color: gradient == null ? (color ?? c.card) : null,
      gradient: gradient,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? c.border),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: c.isDark ? 0.25 : 0.04),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ],
    );
  }

  static BoxDecoration subCard(
    BuildContext context, {
    double radius = 12,
    Color? color,
    Color? borderColor,
  }) {
    final c = MamColors.of(context);
    return BoxDecoration(
      color: color ?? c.subCard,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: borderColor ?? c.subBorder),
    );
  }

  static InputDecoration input(
    BuildContext context, {
    required String hint,
    String? label,
    Widget? prefixIcon,
    Widget? suffixIcon,
    TextStyle? hintStyle,
    double radius = 13,
  }) {
    final c = MamColors.of(context);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: MamType.body(context, size: 12.5, color: c.muted),
      hintStyle:
          hintStyle ??
          MamType.body(
            context,
            size: 13,
            weight: FontWeight.w400,
            color: c.muted.withValues(alpha: 0.75),
          ),
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: c.subCard,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: c.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: c.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: c.blue, width: 1.3),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: c.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(radius),
        borderSide: BorderSide(color: c.red, width: 1.5),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// API MAPPERS, PARSERS & FORMATTERS
// -----------------------------------------------------------------------------

/// Parses dynamic values (numbers or comma/currency-formatted strings) to `double?`.
double? parseMamDouble(dynamic value) {
  if (value is num) {
    final d = value.toDouble();
    return d.isFinite ? d : null;
  }
  if (value is String) {
    final cleaned = value
        .replaceAll(',', '')
        .replaceAll(RegExp(r'[^0-9.-]'), '');
    if (cleaned.isEmpty) return null;
    final parsed = double.tryParse(cleaned);
    if (parsed == null || !parsed.isFinite) return null;
    return parsed;
  }
  return null;
}

/// Parses dynamic values into a finite `double`, defaulting to [fallback].
double mamDouble(dynamic value, {double fallback = 0.0}) =>
    parseMamDouble(value) ?? fallback;

/// Converts a dynamic value into a trimmed string.
String mamText(dynamic value) => value?.toString().trim() ?? '';

/// Normalizes booleans, numeric flags, and status strings into a `bool`.
bool mamApiBool(dynamic value, {bool fallback = false}) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final normalized = value.trim().toLowerCase();
    if (const ['true', '1', 'yes', 'enabled', 'active'].contains(normalized)) {
      return true;
    }
    if (const [
      'false',
      '0',
      'no',
      'disabled',
      'paused',
      'inactive',
    ].contains(normalized)) {
      return false;
    }
  }
  return fallback;
}

/// Returns the first non-null, non-blank value for the given [keys] in [map].
dynamic mamFirstValue(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value != null && value.toString().trim().isNotEmpty) return value;
  }
  return null;
}

/// Extracts a list of row maps from paginated or nested MAM API payloads.
List<Map<String, dynamic>> extractMamRows(Map<String, dynamic> response) {
  dynamic value = response;
  for (var depth = 0; depth < 5; depth++) {
    if (value is List) {
      return value
          .whereType<Map>()
          .map((row) => row.cast<String, dynamic>())
          .toList(growable: false);
    }
    if (value is! Map) return const [];
    final map = value.cast<String, dynamic>();
    final rows =
        map['results'] ??
        map['accounts'] ??
        map['investments'] ??
        map['documents'] ??
        map['investors'] ??
        map['positions'] ??
        map['trades'] ??
        map['mam'] ??
        map['data'];
    if (rows == null) return const [];
    value = rows;
  }
  return const [];
}

/// Unwraps nested `data`, `profile`, `result`, or `account` envelopes from an API map.
Map<String, dynamic> unwrapMamMap(Map<String, dynamic> response) {
  dynamic value = response;
  for (var depth = 0; depth < 5 && value is Map; depth++) {
    final map = value.cast<String, dynamic>();
    final nested =
        map['data'] ?? map['profile'] ?? map['result'] ?? map['account'];
    if (nested is Map) {
      value = nested;
    } else {
      return map;
    }
  }
  return value is Map ? value.cast<String, dynamic>() : <String, dynamic>{};
}

/// Normalizes default investment display names by removing redundant `#` markers.
String mamInvestmentDisplayName(String name) => name.replaceAll(
  RegExp(r'\bInvestment\s+#\s*', caseSensitive: false),
  'Investment ',
);

/// Formats a currency value with 2 decimal places (`$123.45` or `-$123.45`).
String formatMamCurrency(double val) {
  if (!val.isFinite) return r'$0.00';
  final formatted = val.abs().toStringAsFixed(2);
  return val < 0 && formatted != '0.00' ? '-\$$formatted' : '\$$formatted';
}

/// Formats a currency value compactly (`$1.25M`, `$12.5K`, `$500`).
String formatMamCompactCurrency(double val) {
  if (!val.isFinite) return r'$0';
  final absVal = val.abs();
  final sign = val < 0 ? '-' : '';
  if (absVal >= 1000000) {
    return '$sign\$${(absVal / 1000000).toStringAsFixed(2)}M';
  }
  if (absVal >= 1000) {
    return '$sign\$${(absVal / 1000).toStringAsFixed(1)}K';
  }
  return '$sign\$${absVal.toStringAsFixed(0)}';
}

/// Formats leverage strings safely as `1:...` without doubling `1:` prefixes.
String mamLeverageText(dynamic rawLeverage) {
  final text = mamText(rawLeverage);
  if (text.isEmpty || text == '—' || text == '-') return '—';
  // Strip one or more leading `1:` prefixes so `500`, `1:500`, and `1:1:500` normalize to `1:500`.
  final stripped = text.replaceFirst(RegExp(r'^(?:1\s*:\s*)+'), '');
  if (stripped.isEmpty) return '—';
  return '1:$stripped';
}

/// Formats an API exception or unknown failure into a user-friendly message.
String mamRequestError(Object error, String fallback) {
  if (error is! AuthApiException) return fallback;
  final details = error.data?['details'];
  var combined = error.message;
  if (details is Map) {
    final fields = details.entries
        .map((entry) {
          final value = entry.value is List
              ? (entry.value as List).join(', ')
              : entry.value.toString();
          return '${entry.key}: $value';
        })
        .join(' · ');
    if (fields.isNotEmpty) combined = '$combined: $fields';
  } else if (details is String &&
      details.trim().isNotEmpty &&
      details != error.message) {
    combined = '$combined: ${details.trim()}';
  }
  return AppErrorMessage.sanitize(combined, fallback: fallback);
}

/// Maps a raw master account payload into a [MamMasterAccount].
MamMasterAccount mamMasterAccountFromMap(Map<String, dynamic> account) {
  final login = mamText(
    mamFirstValue(account, const ['account_id', 'login', 'id']),
  );
  final rawRisk = mamText(account['risk_level']);
  final rawPayout = mamText(account['payout_frequency']);
  final balance = mamDouble(account['balance']);
  final isTradingEnabled = mamApiBool(
    mamFirstValue(account, const ['is_trading_enabled', 'is_enabled']),
    fallback: mamText(account['status']).toLowerCase() == 'active',
  );
  final accountName = mamText(
    mamFirstValue(account, const ['account_name', 'name']),
  );
  final allocation = mamText(
    mamFirstValue(account, const ['group_name', 'allocation_method']),
  );
  final platform = mamText(account['trading_platform']);

  return MamMasterAccount(
    name: accountName.isNotEmpty ? accountName : 'MAM Account $login',
    login: login,
    profitShare: mamDouble(
      mamFirstValue(account, const [
        'profit_sharing_percentage',
        'profit_share',
      ]),
    ),
    leverage: mamLeverageText(account['leverage']),
    balance: balance,
    status: isTradingEnabled ? 'Active' : 'Paused',
    risk: rawRisk.isEmpty
        ? ''
        : rawRisk[0].toUpperCase() + rawRisk.substring(1),
    payout: rawPayout.isEmpty
        ? ''
        : rawPayout[0].toUpperCase() + rawPayout.substring(1),
    allocationMethod: allocation.isNotEmpty ? allocation : 'MT5 Master',
    investorsCount: mamDouble(account['investors_count']).toInt(),
    totalAum: mamDouble(mamFirstValue(account, const ['total_aum', 'balance'])),
    monthlyGain: mamDouble(account['monthly_gain']),
    server: mamText(account['server']),
    tradingPlatform: platform.isNotEmpty ? platform : 'MetaTrader 5 (MT5)',
    algoTrading: mamApiBool(account['is_algo_enabled'])
        ? 'Enabled'
        : 'Disabled',
    pendingRelease: mamDouble(account['pending_release']),
    releasedPayout: mamDouble(account['released_payout']),
    pendingWallet: mamDouble(account['pending_wallet']),
    totalSettled: mamDouble(account['total_settled']),
    tradesProcessed: mamDouble(account['trades_processed']).toInt(),
  );
}

/// Maps a raw available-manager payload into an [AvailableMamPool].
AvailableMamPool availableMamPoolFromMap(Map<String, dynamic> item) {
  final id = mamText(
    mamFirstValue(item, const ['accountId', 'mam_account_id', 'id']),
  );
  final riskValue = mamText(
    mamFirstValue(item, const ['risk_level', 'riskLevel']),
  );
  final risk = riskValue.isEmpty
      ? ''
      : riskValue[0].toUpperCase() + riskValue.substring(1).toLowerCase();
  final rawLeverage = mamText(
    mamFirstValue(item, const ['leverage', 'package_leverage']),
  );
  final leverage = rawLeverage.isEmpty ? '' : mamLeverageText(rawLeverage);
  final profitShare = mamDouble(
    mamFirstValue(item, const [
      'profit_sharing_percentage',
      'profit_sharing',
      'profitShare',
    ]),
  );
  final growth = mamText(
    mamFirstValue(item, const ['growth', 'growth_percentage']),
  );

  return AvailableMamPool(
    id: id,
    name: mamText(mamFirstValue(item, const ['name', 'account_name'])),
    traderHandle: mamText(item['manager_name']),
    winRate: mamDouble(mamFirstValue(item, const ['win_rate', 'winRate'])),
    monthlyRoi: mamDouble(
      mamFirstValue(item, const ['monthly_roi', 'monthlyRoi']),
    ),
    maxDrawdown: mamDouble(
      mamFirstValue(item, const ['max_drawdown', 'maxDrawdown']),
    ),
    copiersCount: mamDouble(
      mamFirstValue(item, const ['copiers_count', 'copiersCount']),
    ).toInt(),
    totalAum: mamDouble(
      mamFirstValue(item, const ['current_equity', 'equity', 'total_aum']),
    ),
    riskScore: risk,
    performanceFee: profitShare,
    minDeposit: mamDouble(
      mamFirstValue(item, const ['min_deposit', 'minDeposit']),
    ),
    pairs: item['pairs'] is List
        ? (item['pairs'] as List).map((e) => e.toString()).toList()
        : const [],
    isVerified: mamApiBool(
      mamFirstValue(item, const ['is_verified', 'isVerified']),
    ),
    managerName: mamText(item['manager_name']),
    leverage: leverage,
    balance: mamDouble(
      mamFirstValue(item, const ['current_balance', 'balance']),
    ),
    equity: mamDouble(mamFirstValue(item, const ['current_equity', 'equity'])),
    accountAge: mamText(
      mamFirstValue(item, const ['account_age', 'accountAge']),
    ),
    totalProfit: mamDouble(item['total_profit']),
    totalDeposits: mamDouble(item['total_deposits']),
    totalWithdrawals: mamDouble(item['total_withdrawals']),
    profitSharingPercentage: profitShare,
    historicalGrowth: growth.isEmpty ? '0.00%' : growth,
    isEnabled: mamApiBool(
      mamFirstValue(item, const ['status', 'is_enabled']),
      fallback: true,
    ),
  );
}

/// Maps a raw user-investment payload into a [MamInvestorAccount].
MamInvestorAccount mamInvestorAccountFromMap(Map<String, dynamic> item) {
  final accountId = mamText(
    mamFirstValue(item, const [
      'accountId',
      'trading_account_id',
      'account_id',
      'id',
    ]),
  );
  final masterId = mamText(item['master_account_id']);
  final balance = mamDouble(
    mamFirstValue(item, const ['current_balance', 'balance']),
  );
  final profit = mamDouble(
    mamFirstValue(item, const ['profit', 'total_profit']),
  );
  final share = mamDouble(
    mamFirstValue(item, const [
      'profit_sharing_percentage',
      'profit_sharing',
      'profitShare',
    ]),
  );
  final status = mamText(item['status']).toLowerCase();
  final copying =
      status == 'copying' ||
      status == 'running' ||
      mamApiBool(item['is_enabled'], fallback: false);
  final alias = mamInvestmentDisplayName(
    mamText(mamFirstValue(item, const ['name', 'mam_account_name'])),
  );
  final copyMode = mamText(
    mamFirstValue(item, const ['copy_mode', 'copy_multiplier_mode']),
  );
  final parsedCopyFactor = mamDouble(
    mamFirstValue(item, const ['copy_factor', 'fixed_copy_multiplier']),
    fallback: 1.0,
  );
  final multiTradeCount =
      (parseMamDouble(item['multi_trade_count'])?.toInt() ?? 1).clamp(1, 5);
  final rawAllowCopy = item['investor_allow_copy'];

  return MamInvestorAccount(
    accountId: accountId,
    alias: alias.isEmpty ? 'MAM Investment $accountId' : alias,
    masterAccountId: masterId,
    balance: balance,
    totalProfit: profit,
    profitShare: share,
    isCopying: copying,
    riskLevel: mamText(mamFirstValue(item, const ['risk_level', 'riskLevel'])),
    leverage: mamText(
      mamFirstValue(item, const ['leverage', 'package_leverage']),
    ),
    copyMode: copyMode.isEmpty ? 'balance_ratio' : copyMode,
    copyFactor: parsedCopyFactor > 0 ? parsedCopyFactor : 1.0,
    dualTradeEnabled: mamApiBool(item['dual_trade_enabled']),
    multiTradeCount: multiTradeCount,
    investorAllowCopy: rawAllowCopy != null
        ? mamApiBool(rawAllowCopy, fallback: copying)
        : copying,
  );
}

/// Maps a raw user-investment payload into a [MamInvestmentSubscription].
MamInvestmentSubscription mamSubscriptionFromMap(Map<String, dynamic> item) {
  final accountId = mamText(
    mamFirstValue(item, const [
      'accountId',
      'trading_account_id',
      'account_id',
      'id',
    ]),
  );
  final masterId = mamText(item['master_account_id']);
  final equity = mamDouble(
    mamFirstValue(item, const ['current_equity', 'equity']),
  );
  final share = mamDouble(
    mamFirstValue(item, const [
      'profit_sharing_percentage',
      'profit_sharing',
      'profitShare',
    ]),
  );
  final status = mamText(item['status']).toLowerCase();
  final copying =
      status == 'copying' ||
      status == 'running' ||
      mamApiBool(item['is_enabled'], fallback: false);
  final alias = mamInvestmentDisplayName(
    mamText(mamFirstValue(item, const ['name', 'mam_account_name'])),
  );
  final createdAt = mamText(item['created_at']);
  final riskLevel = mamText(
    mamFirstValue(item, const ['risk_level', 'riskLevel']),
  );
  final allocationMethod = mamText(
    mamFirstValue(item, const ['copy_mode', 'allocation_method']),
  );

  return MamInvestmentSubscription(
    id: accountId,
    poolName: alias.isEmpty ? 'MAM Investment $accountId' : alias,
    managerLogin: masterId,
    initialCapital: mamDouble(item['amount_invested']),
    currentEquity: equity,
    unrealizedPnl: mamDouble(item['open_profit']),
    allocationMethod: allocationMethod.isEmpty ? '—' : allocationMethod,
    feePercentage: share,
    joinedDate: createdAt.isEmpty ? '—' : createdAt.split('T').first,
    isMirroringActive: copying,
    riskLevel: riskLevel.isEmpty ? '—' : riskLevel,
  );
}

// -----------------------------------------------------------------------------
// CLIPBOARD & TOAST HELPERS
// -----------------------------------------------------------------------------

/// Copies [value] to the system clipboard with haptic feedback and toast notification.
Future<void> copyMamValue(
  BuildContext context,
  String value, {
  String label = 'Copied to clipboard',
}) async {
  AppHaptics.lightImpact();
  await Clipboard.setData(ClipboardData(text: value));
  if (context.mounted) {
    showMamMessage(context, label);
  }
}

OverlayEntry? _activeMamOverlayEntry;

void _showMamOverlayBanner(
  OverlayState overlay,
  String message, {
  bool isError = false,
}) {
  if (_activeMamOverlayEntry?.mounted ?? false) {
    _activeMamOverlayEntry?.remove();
  }
  _activeMamOverlayEntry = null;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (overlayContext) => _MamOverlayToast(
      message: message,
      isError: isError,
      onDismiss: () {
        if (_activeMamOverlayEntry == entry) {
          _activeMamOverlayEntry = null;
        }
        if (entry.mounted) {
          entry.remove();
        }
      },
    ),
  );
  _activeMamOverlayEntry = entry;
  overlay.insert(entry);
}

class _MamOverlayToast extends StatefulWidget {
  const _MamOverlayToast({
    required this.message,
    required this.isError,
    required this.onDismiss,
  });

  final String message;
  final bool isError;
  final VoidCallback onDismiss;

  @override
  State<_MamOverlayToast> createState() => _MamOverlayToastState();
}

class _MamOverlayToastState extends State<_MamOverlayToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller =
        AnimationController(
            vsync: this,
            duration: Duration(milliseconds: widget.isError ? 3500 : 2500),
          )
          ..forward().whenComplete(() {
            if (mounted) widget.onDismiss();
          });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = widget.isError
        ? const Color(0xFF2E1014)
        : const Color(0xFF101F34);
    final accentColor = widget.isError
        ? const Color(0xFFF87171)
        : const Color(0xFF3B6FA8);
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 12,
      left: 16,
      right: 16,
      child: Material(
        color: Colors.transparent,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: GestureDetector(
              onTap: widget.onDismiss,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: accentColor.withValues(alpha: 0.4)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.28),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Icon(
                      widget.isError ? Icons.error_outline : Icons.info_outline,
                      color: accentColor,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.message,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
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
    );
  }
}

/// Displays a MAM feedback banner via root overlay in modal contexts, or [showAppMessage].
void showMamMessage(
  BuildContext context,
  String message, {
  bool isError = false,
}) {
  if (!context.mounted) return;
  final route = ModalRoute.of(context);
  final hasModalContext = route is PopupRoute || route?.isCurrent == false;
  if (hasModalContext) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay != null) {
      _showMamOverlayBanner(overlay, message, isError: isError);
      return;
    }
  }
  if (appScaffoldMessengerKey.currentState != null) {
    showAppMessage(
      message,
      type: isError ? AppFeedbackType.error : AppFeedbackType.info,
    );
    return;
  }
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Callback invoked to redirect to the dedicated Deposit or Withdraw page.
typedef MamFundsRedirectCallback =
    void Function(String accountId, String accountLabel);

/// Redirects to the dedicated Deposit or Withdraw page instead of a popup modal.
Future<void> openMamFundsPage(
  BuildContext context, {
  required bool withdrawal,
  required String accountId,
  required String accountLabel,
  MamFundsRedirectCallback? onRedirect,
  VoidCallback? onCompleted,
}) async {
  if (onRedirect != null) {
    onRedirect(accountId, accountLabel);
    return;
  }
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (routeContext) => Scaffold(
        appBar: AppBar(title: Text(withdrawal ? 'Withdraw' : 'Deposit')),
        body: SafeArea(
          top: false,
          child: BrokerFundsPage(
            withdrawal: withdrawal,
            accountId: accountId,
            accountLabel: accountLabel,
            onBack: () => Navigator.of(routeContext).pop(),
            onSelectPage: (_) => Navigator.of(routeContext).pop(),
            onCompleted: (_) => onCompleted?.call(),
          ),
        ),
      ),
    ),
  );
}
