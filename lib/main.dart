import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:background_downloader/background_downloader.dart';
import 'package:flutter_svg/svg.dart';
import 'package:share_plus/share_plus.dart';

import 'app_notifications.dart';
import 'push_messaging.dart';
export 'app_haptics.dart';
export 'app_notifications.dart';
import 'biometric_sign_in.dart';

import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import 'package:lucide_flutter/lucide_flutter.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:video_player/video_player.dart';

import 'pages/funds_action_dialog.dart';
export 'pages/funds_action_dialog.dart';
import 'pages/mam/mam_page.dart';
import 'pages/pamm_page.dart';
import 'pages/partnership_page.dart';
import 'pages/privacy_policy_page.dart';
import 'pages/profile_page.dart';
import 'pages/quotes_page.dart';
import 'pages/market_chart_page.dart';
import 'pages/security_center_page.dart';
import 'pages/trade_pattern_analysis_page.dart';
import 'services/display_refresh_rate_service.dart';
import 'services/auth_api.dart';
import 'services/app_usage_telemetry.dart';
import 'services/flutter_app_websocket_service.dart';
import 'services/market_favorites.dart';
import 'utils/financial_value_parser.dart';
import 'widgets/app_skeletonizer.dart';
import 'widgets/instrument_flag_badge.dart';

part 'widgets/app_header.dart';
part 'generated/app_route_search_index.g.dart';
part 'pages/broker_screens.dart';
part 'pages/trade_report_page.dart';
part 'pages/accounts_page.dart';
part 'pages/internal_transfer_page.dart';
part 'pages/demo_accounts_page.dart';
part 'pages/more_page.dart';
part 'pages/download_center_page.dart';
part 'pages/settings_page.dart';
part 'pages/support_legal_pages.dart';
part 'pages/login_page.dart';

bool _isPartialPaymentFlag(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = value?.toString().trim().toLowerCase() ?? '';
  return text == 'true' || text == '1' || text == 'yes';
}

double? parsePartialReceivedAmount(Map<String, dynamic> tx) {
  const keys = <String>[
    'received_amount',
    'receivedAmount',
    'paid_amount',
    'paidAmount',
    'partially_paid_amount',
    'partiallyPaidAmount',
    'settled_amount',
    'settledAmount',
    'actual_amount',
    'actualAmount',
    'credited_amount',
    'creditedAmount',
  ];
  for (final key in keys) {
    final raw = tx[key];
    if (raw == null) continue;
    final parsed = raw is num
        ? raw.toDouble()
        : double.tryParse(raw.toString().trim().replaceAll(',', ''));
    if (parsed != null && parsed.isFinite) {
      return parsed;
    }
  }
  final comment =
      tx['adminComment'] ?? tx['admin_comment'] ?? tx['comment'] ?? '';
  final receivedMatch = RegExp(
    r'\b(?:received|credited)\b[^0-9]*([0-9][0-9,]*(?:\.[0-9]+)?)',
    caseSensitive: false,
  ).firstMatch(comment.toString());
  final receivedText = receivedMatch?.group(1);
  if (receivedText != null) {
    final parsed = double.tryParse(receivedText.replaceAll(',', ''));
    if (parsed != null && parsed.isFinite) return parsed.abs();
  }
  return null;
}

const _sidebar = Color(0xFF10264B);
const _panel = Colors.white;
const _border = Color(0xFFE2E8F1);
const _muted = Color(0xFF71809A);
const _blue = Color(0xFF174A8B);
const _gold = Color(0xFFD8A82E);

/// Single source of truth for application-searchable navigation destinations.
/// When a page/action is added to the app, register it here once; the global
/// search UI derives its results from this registry instead of owning a second
/// independent catalogue.
class AppNavigationRegistry {
  static const List<AppSearchAction> _curatedDestinations = [
    AppSearchAction(
      title: 'Dashboard',
      subtitle: 'Account overview, balance and performance',
      keywords: 'home overview balance equity profit loss pnl',
      icon: Icons.dashboard_outlined,
      page: 'Dashboard',
    ),
    AppSearchAction(
      title: 'More',
      subtitle: 'Open additional application features and settings',
      keywords: 'menu more features tools services',
      icon: Icons.grid_view_outlined,
      page: 'More',
    ),
    AppSearchAction(
      title: 'Transactions',
      subtitle: 'Funding activity, deposits and withdrawals',
      keywords: 'activity history transaction deposits withdrawal money',
      icon: Icons.receipt_long_outlined,
      page: 'Transactions',
    ),
    AppSearchAction(
      title: 'Trading Accounts',
      subtitle: 'Manage your live MT5 accounts',
      keywords: 'live account mt5 login balance equity',
      icon: Icons.account_balance_wallet_outlined,
      page: 'Trading Accounts',
    ),
    AppSearchAction(
      title: 'Demo Accounts',
      subtitle: 'Manage practice and simulated accounts',
      keywords: 'demo practice simulated paper account',
      icon: Icons.science_outlined,
      page: 'Demo Accounts',
    ),
    AppSearchAction(
      title: 'Deposit',
      subtitle: 'Add funds to a trading account',
      keywords: 'add money funding payment deposit',
      icon: Icons.south_west,
      page: 'Deposit',
    ),
    AppSearchAction(
      title: 'Withdraw',
      subtitle: 'Request a withdrawal',
      keywords: 'cash out payout withdraw money bank',
      icon: Icons.north_east,
      page: 'Withdraw',
    ),
    AppSearchAction(
      title: 'Internal Transfer',
      subtitle: 'Move funds between your own accounts',
      keywords: 'transfer move funds between account wallet',
      icon: Icons.swap_horiz,
      page: 'Internal Transfer',
    ),
    AppSearchAction(
      title: 'Trade Report',
      subtitle: 'Review trading history and performance reports',
      keywords: 'report statement profit loss trades performance',
      icon: Icons.analytics_outlined,
      page: 'Trade Report',
    ),
    AppSearchAction(
      title: 'Trade Pattern Analysis',
      subtitle: 'Review trading patterns and behaviour',
      keywords: 'analysis pattern trading behaviour analytics',
      icon: Icons.query_stats,
      page: 'Trade Pattern Analysis',
    ),
    AppSearchAction(
      title: 'Support Tickets',
      subtitle: 'View and manage your support requests',
      keywords: 'help support ticket request replies contact',
      icon: Icons.confirmation_number_outlined,
      page: 'Tickets',
    ),
    AppSearchAction(
      title: 'Profile',
      subtitle: 'Personal information and client profile',
      keywords: 'user details personal information email client id',
      icon: Icons.person_outline,
      page: 'Profile',
    ),
    AppSearchAction(
      title: 'Verification Documents',
      subtitle: 'Identity verification and proof of residence documents',
      keywords: 'profile account verification verify identity kyc know your customer document documents id proof residence address passport aadhaar driving licence upload status',
      icon: Icons.verified_user_outlined,
      page: 'Profile Verification',
    ),
    AppSearchAction(
      title: 'Security Center',
      subtitle: 'Password, biometrics and trusted devices',
      keywords: 'password biometric fingerprint trusted device security login',
      icon: Icons.security_outlined,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Settings',
      subtitle: 'Application preferences and configuration',
      keywords: 'preferences app settings configuration',
      icon: Icons.settings_outlined,
      page: 'Settings',
    ),
    AppSearchAction(
      title: 'Theme Mode',
      subtitle: 'Change light, dark or system appearance',
      keywords: 'dark light theme appearance mode',
      icon: Icons.palette_outlined,
      page: 'Theme Mode',
    ),
    AppSearchAction(
      title: 'Download Center',
      subtitle: 'Trading platforms and downloadable files',
      keywords: 'platform mt5 install windows mac download center',
      icon: Icons.download_outlined,
      page: 'Platform',
    ),
    AppSearchAction(
      title: 'Partnership',
      subtitle: 'Partner and introducing broker information',
      keywords: 'ib affiliate partner referral commission',
      icon: Icons.people_alt_outlined,
      page: 'Partnership',
    ),
    AppSearchAction(
      title: 'MAM / Social Trading',
      subtitle: 'Managed accounts, investors and social trading',
      keywords: 'mam pamm investor manager copy social trading portfolio',
      icon: Icons.groups_outlined,
      page: 'MAM',
    ),
    AppSearchAction(
      title: 'PAMM Account',
      subtitle: 'Explore PAMM investment accounts',
      keywords: 'pamm pool investment portfolio manager',
      icon: Icons.account_tree_outlined,
      page: 'PAMM Account',
    ),
    AppSearchAction(
      title: 'Open Live Account',
      subtitle: 'Start a new live trading account application',
      keywords: 'create open live account registration',
      icon: Icons.person_add_alt_1,
      page: 'Open Account',
    ),
    AppSearchAction(
      title: 'Create Demo Account',
      subtitle: 'Open a new practice account',
      keywords: 'new demo account create practice',
      page: 'Create Demo Account',
      icon: Icons.add_circle_outline,
    ),
    AppSearchAction(
      title: 'Privacy Policy',
      subtitle: 'Read the application privacy policy',
      keywords: 'privacy data protection policy legal',
      icon: Icons.privacy_tip_outlined,
      page: 'Privacy Policy',
    ),
    AppSearchAction(
      title: 'Create Support Ticket',
      subtitle: 'Open a new support request',
      keywords: 'contact help submit issue ticket new request create raise open inquiry',
      icon: Icons.confirmation_number_outlined,
      action: 'create_ticket',
    ),
    AppSearchAction(
      title: 'Customer Support',
      subtitle: 'Support tickets, email and help options',
      keywords: 'contact support email help desk',
      icon: LucideIcons.headset,
      action: 'support',
    ),
    AppSearchAction(
      title: 'Notifications',
      subtitle: 'View app alerts and updates',
      keywords: 'alerts messages notification center',
      icon: LucideIcons.bell,
      action: 'notifications',
    ),
    AppSearchAction(
      title: 'Personal Details',
      subtitle: 'Edit your personal and contact information',
      keywords:
          'profile personal name email phone date of birth dob contact details',
      icon: Icons.person_outline,
      page: 'Profile Personal',
    ),
    AppSearchAction(
      title: 'Payment Methods',
      subtitle: 'View bank and crypto payout settings',
      keywords: 'payment payments payout method bank crypto wallet withdrawal',
      icon: Icons.account_balance_outlined,
      page: 'Profile Payments',
    ),
    AppSearchAction(
      title: 'Identity Verification',
      subtitle: 'Submit identity proof for account verification',
      keywords: 'kyc identity verify verification id proof aadhaar pan passport driving licence document upload',
      icon: Icons.verified_user_outlined,
      page: 'Profile Verification',
    ),
    AppSearchAction(
      title: 'Address Verification',
      subtitle: 'Submit proof of residence or address',
      keywords: 'residence address proof utility bill bank statement verification verify document',
      icon: Icons.home_outlined,
      page: 'Profile Verification',
    ),
    AppSearchAction(
      title: 'Bank Account Details',
      subtitle: 'Review bank payout details',
      keywords: 'bank account name account number ifsc branch fiat payout',
      icon: Icons.account_balance_outlined,
      page: 'Profile Payments',
    ),
    AppSearchAction(
      title: 'Crypto Wallet',
      subtitle: 'Review your digital asset payout wallet',
      keywords: 'crypto cryptocurrency wallet address digital asset blockchain payout',
      icon: Icons.account_balance_wallet_outlined,
      page: 'Profile Payments',
    ),
    AppSearchAction(
      title: 'Change Login Password',
      subtitle: 'Update your account sign-in password',
      keywords: 'change reset update login sign in password credential',
      icon: Icons.lock_outline,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Biometric Sign-in',
      subtitle: 'Configure fingerprint or Face ID sign-in',
      keywords: 'biometric fingerprint face id faceid touch id authentication login unlock',
      icon: Icons.fingerprint,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Device Management',
      subtitle: 'Review trusted devices and revoke access',
      keywords:
          'trusted device devices remove revoke sign in installation security',
      icon: Icons.devices_outlined,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Trusted Devices',
      subtitle: 'View devices linked to your account',
      keywords: 'trusted device devices active device session phone computer',
      icon: Icons.devices_outlined,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Account Management',
      subtitle: 'Manage account status and closure requests',
      keywords:
          'account management deactivate delete close suspend account status',
      icon: Icons.manage_accounts_outlined,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Active Sessions',
      subtitle: 'Review and revoke account sessions',
      keywords: 'active session sessions login history logged in revoke sign out logout',
      icon: Icons.history,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Email OTP',
      subtitle: 'Configure one-time sign-in codes sent by email',
      keywords:
          'mail email otp one time passcode two factor 2fa verification code',
      icon: Icons.mark_email_read_outlined,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Captcha Protection',
      subtitle: 'Configure additional sign-in verification',
      keywords: 'captcha robot human challenge login protection security',
      icon: Icons.verified_user_outlined,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Deactivate Account',
      subtitle: 'Temporarily suspend account access',
      keywords: 'deactivate disable suspend temporary account access',
      icon: Icons.pause_circle_outline,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Delete Account',
      subtitle: 'Review permanent account closure options',
      keywords: 'delete close permanently remove account closure',
      icon: Icons.delete_outline,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Revoke Devices',
      subtitle: 'Remove trusted device access',
      keywords: 'revoke remove unlink trusted device all devices',
      icon: Icons.remove_circle_outline,
      page: 'Security Center',
    ),
    AppSearchAction(
      title: 'Light Mode',
      subtitle: 'Use the light application theme',
      keywords: 'light theme appearance brightness white mode',
      icon: Icons.light_mode_outlined,
      page: 'Theme Mode',
    ),
    AppSearchAction(
      title: 'Dark Mode',
      subtitle: 'Use the dark application theme',
      keywords: 'dark theme appearance brightness night mode',
      icon: Icons.dark_mode_outlined,
      page: 'Theme Mode',
    ),
    AppSearchAction(
      title: 'MT5 Platform Downloads',
      subtitle: 'Download MetaTrader 5 for supported devices',
      keywords: 'mt5 metatrader meta trader windows mac android ios platform installer setup',
      icon: Icons.download_outlined,
      page: 'Platform',
    ),
    AppSearchAction(
      title: 'IB Referrals & Commissions',
      subtitle: 'Review partnership referrals and commissions',
      keywords: 'introducing broker ib referral referrals commission affiliate partner',
      icon: Icons.people_alt_outlined,
      page: 'Partnership',
    ),
    AppSearchAction(
      title: 'MAM Manager',
      subtitle: 'Open managed account manager tools',
      keywords:
          'mam money manager managed account allocation manager portfolio',
      icon: Icons.groups_outlined,
      page: 'MAM Manager',
    ),
    AppSearchAction(
      title: 'MAM Investor',
      subtitle: 'Open investor and allocation tools',
      keywords: 'mam investor invest allocation copy trading portfolio',
      icon: Icons.groups_outlined,
      page: 'MAM Investor',
    ),
    AppSearchAction(
      title: 'Available MAM Accounts',
      subtitle: 'Browse available managed account portfolios',
      keywords: 'mam available manager portfolios discover browse invest',
      icon: Icons.search_outlined,
      page: 'Available MAM',
    ),
    AppSearchAction(
      title: 'PAMM Investments',
      subtitle: 'Open PAMM account and investment options',
      keywords: 'pamm pooled managed investment funds portfolio',
      icon: Icons.account_tree_outlined,
      page: 'PAMM Account',
    ),
    AppSearchAction(
      title: 'Trading History',
      subtitle: 'Review closed trades and account activity',
      keywords: 'closed trades history statement deal order execution',
      icon: Icons.receipt_long_outlined,
      page: 'Trade Report',
    ),
    AppSearchAction(
      title: 'Trading Performance',
      subtitle: 'Analyze profit, loss and trading behaviour',
      keywords:
          'performance pnl profit loss win rate analytics statistics pattern',
      icon: Icons.analytics_outlined,
      page: 'Trade Pattern Analysis',
    ),
    AppSearchAction(
      title: 'Open Live Trading Account',
      subtitle: 'Apply for a new live trading account',
      keywords: 'new open create real live account application',
      icon: Icons.person_add_alt_1,
      page: 'Open Account',
    ),
    AppSearchAction(
      title: 'Open Practice Account',
      subtitle: 'Create a demo trading account',
      keywords: 'demo practice simulated paper account new',
      icon: Icons.science_outlined,
      page: 'Create Demo Account',
    ),
    AppSearchAction(
      title: 'Account Overview',
      subtitle: 'View combined balances and account performance',
      keywords:
          'overview total balance equity floating pnl profit loss dashboard',
      icon: Icons.dashboard_outlined,
      page: 'Dashboard',
    ),
    AppSearchAction(
      title: 'Quotes',
      subtitle: 'Live MT5 market prices and watchlist',
      keywords: 'quotes market watch forex crypto metals indices buy sell live prices',
      icon: Icons.candlestick_chart_outlined,
      page: 'Quotes',
    ),
    AppSearchAction(
      title: 'Deposit History',
      subtitle: 'Review funding and deposit transactions',
      keywords: 'deposit history funding add funds payment transaction',
      icon: Icons.south_west,
      page: 'Transactions',
    ),
    AppSearchAction(
      title: 'Withdrawal History',
      subtitle: 'Review withdrawal and payout transactions',
      keywords: 'withdrawal withdraw cash out payout history transaction',
      icon: Icons.north_east,
      page: 'Transactions',
    ),
    AppSearchAction(
      title: 'Internal Account Transfer',
      subtitle: 'Transfer funds between your trading accounts',
      keywords: 'internal transfer move funds between account accounts',
      icon: Icons.swap_horiz,
      page: 'Internal Transfer',
    ),
    AppSearchAction(
      title: 'App Preferences',
      subtitle: 'Configure application settings',
      keywords: 'settings preferences configuration application app',
      icon: Icons.settings_outlined,
      page: 'Settings',
    ),
    AppSearchAction(
      title: 'App Notifications',
      subtitle: 'View alerts, notices and updates',
      keywords: 'notification notifications alert alerts push message update',
      icon: Icons.notifications_outlined,
      action: 'notifications',
    ),
    AppSearchAction(
      title: 'Support Center',
      subtitle: 'Find support options and submit requests',
      keywords: 'support help contact service desk ticket email assistance',
      icon: Icons.support_agent,
      action: 'support',
    ),
  ];

  /// Search is assembled from curated feature actions plus page routes
  /// generated from AppShell's secondary-route switch.
  static final List<AppSearchAction> destinations = _buildDestinations();

  static List<AppSearchAction> _buildDestinations() {
    final registeredPages = _curatedDestinations
        .where((item) => item.page != null)
        .map((item) => item.page!)
        .toSet();
    final generated = generatedAppRouteNames
        .where((page) => !registeredPages.contains(page))
        .map(
          (page) => AppSearchAction(
            title: page,
            subtitle: 'Open $page',
            keywords: _routeKeywords(page),
            icon: Icons.apps_outlined,
            page: page,
          ),
        );
    return List<AppSearchAction>.unmodifiable([
      ..._curatedDestinations,
      ...generated,
    ]);
  }

  static String _routeKeywords(String page) {
    final normalized = page
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    final terms = normalized.split(RegExp(r'\s+')).toSet();
    if (terms.contains('account')) terms.add('accounts');
    if (terms.contains('accounts')) terms.add('account');
    if (terms.contains('ticket')) terms.addAll(['tickets', 'support', 'help']);
    if (terms.contains('trade')) terms.addAll(['trading', 'trades']);
    if (terms.contains('pamm') || terms.contains('mam')) {
      terms.addAll(['investment', 'managed']);
    }
    if (terms.contains('profile')) terms.addAll(['personal', 'details']);
    return terms.join(' ');
  }

  static final Set<String> pageNames = <String>{
    for (final destination in destinations)
      if (destination.page != null) destination.page!,
    ...generatedAppRouteNames,
    'Dashboard',
    'Transactions',
    'Trading Accounts',
    'Demo Accounts',
    'More',
  };

  /// Search destinations by relevance. Every token must match, while
  /// exact titles and title matches rank ahead of aliases and keywords.
  static List<AppSearchAction> searchActions(String query) {
    final normalizedQuery = _normalizeSearchText(query);
    if (normalizedQuery.isEmpty) {
      return List<AppSearchAction>.unmodifiable(destinations);
    }

    final queryTerms = normalizedQuery
        .split(' ')
        .where((term) => term.isNotEmpty)
        .toList();
    final scored = <({AppSearchAction action, int score, int order})>[];
    for (var i = 0; i < destinations.length; i++) {
      final item = destinations[i];
      final title = _normalizeSearchText(item.title);
      final subtitle = _normalizeSearchText(item.subtitle);
      final keywords = _normalizeSearchText(item.keywords);
      final titleWords = title
          .split(' ')
          .where((word) => word.isNotEmpty)
          .toSet();
      final subtitleWords = subtitle
          .split(' ')
          .where((word) => word.isNotEmpty)
          .toSet();
      final keywordWords = keywords
          .split(' ')
          .where((word) => word.isNotEmpty)
          .toSet();
      final allWords = {...titleWords, ...subtitleWords, ...keywordWords};

      // Match whole tokens or token prefixes, never arbitrary substrings.
      // This prevents short queries such as "pan" matching unrelated words.
      if (!queryTerms.every(
        (term) => allWords.any(
          (word) => word == term || (term.length >= 2 && word.startsWith(term)),
        ),
      )) {
        continue;
      }

      var score = 0;
      if (title == normalizedQuery) score += 1200;
      if (title.startsWith(normalizedQuery)) score += 700;
      final titlePhrase = titleWords.join(' ');
      if (titlePhrase == normalizedQuery) score += 500;
      for (final term in queryTerms) {
        if (titleWords.contains(term)) {
          score += 180;
        } else if (titleWords.any((word) => word.startsWith(term))) {
          score += 120;
        } else if (keywordWords.contains(term)) {
          score += 55;
        } else if (keywordWords.any((word) => word.startsWith(term))) {
          score += 35;
        } else if (subtitleWords.contains(term)) {
          score += 30;
        } else if (subtitleWords.any((word) => word.startsWith(term))) {
          score += 20;
        }
      }
      scored.add((action: item, score: score, order: i));
    }

    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byTitle = a.action.title.compareTo(b.action.title);
      return byTitle != 0 ? byTitle : a.order.compareTo(b.order);
    });

    // Multiple labels can describe the same destination. Keep the strongest
    // matching label so search does not show several rows opening one page.
    final seenDestinations = <String>{};
    final unique = <AppSearchAction>[];
    for (final result in scored) {
      final action = result.action;
      final destinationKey = action.page != null
          ? 'page:${action.page}'
          : 'action:${action.action ?? action.title}';
      if (seenDestinations.add(destinationKey)) unique.add(action);
    }
    return List<AppSearchAction>.unmodifiable(unique);
  }

  static String _normalizeSearchText(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ');

  static bool containsPage(String page) => pageNames.contains(page);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFirebaseBackgroundMessageHandler();
  unawaited(DisplayRefreshRateService.adaptToHighestRefreshRate());
  // Initialize native transfer tracking before the UI starts. A platform
  // initialization failure must not prevent users from opening the CRM; the
  // Download Center will surface a clear error if a transfer cannot start.
  try {
    await FileDownloader().start(autoCleanDatabase: true);
    FileDownloader().configureNotification(
      running: const TaskNotification(
        'VTIndex download',
        '{filename} · {progress}',
      ),
      complete: const TaskNotification(
        'Download complete',
        '{filename} is ready',
      ),
      error: const TaskNotification(
        'Download failed',
        'Could not download {filename}',
      ),
      paused: const TaskNotification('Download paused', '{filename}'),
      progressBar: true,
      tapOpensFile: false,
    );
    // Reconnect persisted native transfers after configuration so resumed
    // task updates use the same notification policy as newly started tasks.
    final restoredTransfers = await FileDownloader().transfers
        .rehydrateFromDatabase();
    for (final transfer in restoredTransfers) {
      final status = transfer.statusNotifier.value;
      if (status == TaskStatus.enqueued ||
          status == TaskStatus.running ||
          status == TaskStatus.paused ||
          status == TaskStatus.waitingToRetry) {
        _DownloadLifecycleObserver.attach(transfer, transfer.task.filename);
      }
    }
  } catch (error, stackTrace) {
    debugPrint('VTIndex download manager initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
  await AppNotificationCenter.instance.initialize();
  final preferences = await SharedPreferences.getInstance();
  final stored = preferences.getString('vtindex_theme_mode');
  final initialThemeMode = switch (stored) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
  runApp(MyApp(initialThemeMode: initialThemeMode));
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.initialThemeMode});

  final ThemeMode? initialThemeMode;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late ThemeMode _themeMode;
  late final ThemeData _lightTheme;
  late final ThemeData _darkTheme;

  @override
  void initState() {
    super.initState();
    _themeMode = widget.initialThemeMode ?? ThemeMode.system;
    _lightTheme = _buildTheme(Brightness.light);
    _darkTheme = _buildTheme(Brightness.dark);
    if (widget.initialThemeMode == null) {
      _loadThemeMode();
    }
  }

  Future<void> _loadThemeMode() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString('vtindex_theme_mode');
    final mode = switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    if (mounted && _themeMode != mode) {
      setState(() => _themeMode = mode);
    }
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    setState(() => _themeMode = mode);
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('vtindex_theme_mode', switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    });
  }

  static ThemeData _buildTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    const gold = _gold;
    const brandBlue = _blue;
    final surface = dark ? const Color(0xFF17243A) : Colors.white;
    final pageBackground = dark
        ? const Color(0xFF0B1424)
        : const Color(0xFFF4F7FC);
    final textColor = dark ? const Color(0xFFF2F5FA) : _sidebar;
    final primary = dark ? const Color(0xFF6DA2F5) : brandBlue;
    final scheme =
        ColorScheme.fromSeed(
          seedColor: brandBlue,
          brightness: brightness,
          primary: primary,
          secondary: gold,
          surface: surface,
        ).copyWith(
          primary: primary,
          onPrimary: Colors.white,
          secondary: gold,
          onSecondary: _sidebar,
          surface: surface,
          onSurface: textColor,
          onSurfaceVariant: dark
              ? const Color(0xFFB9C8DF)
              : const Color(0xFF536987),
          outline: dark ? const Color(0xFF536987) : const Color(0xFFCBD5E1),
          outlineVariant: dark
              ? const Color(0xFF2A3A53)
              : const Color(0xFFE2E8F0),
          error: const Color(0xFFDC2626),
          onError: Colors.white,
        );

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(13),
    );
    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: dark ? const Color(0xFF536987) : const Color(0xFFCBD5E1),
      ),
    );

    return ThemeData(
      brightness: brightness,
      colorScheme: scheme,
      primaryColor: brandBlue,
      scaffoldBackgroundColor: pageBackground,
      cardColor: surface,
      dividerColor: dark ? const Color(0xFF2A3A53) : const Color(0xFFE2E8F0),
      canvasColor: surface,
      fontFamily: GoogleFonts.poppins().fontFamily,
      fontFamilyFallback: const ['sans-serif', 'Roboto'],
      splashFactory: InkRipple.splashFactory,
      splashColor: gold.withValues(alpha: .18),
      highlightColor: primary.withValues(alpha: .06),
      hoverColor: primary.withValues(alpha: .05),
      focusColor: gold.withValues(alpha: .12),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: primary,
        selectionColor: primary.withValues(alpha: .25),
        selectionHandleColor: gold,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(color: scheme.onSurfaceVariant),
        hintStyle: TextStyle(
          color: scheme.onSurfaceVariant.withValues(alpha: .75),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: scheme.error, width: 1.6),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: brandBlue,
          foregroundColor: Colors.white,
          disabledBackgroundColor: scheme.onSurface.withValues(alpha: .12),
          disabledForegroundColor: scheme.onSurface.withValues(alpha: .38),
          animationDuration: const Duration(milliseconds: 160),
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: buttonShape,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: brandBlue,
          foregroundColor: Colors.white,
          animationDuration: const Duration(milliseconds: 160),
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: buttonShape,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: BorderSide(color: primary.withValues(alpha: .65)),
          animationDuration: const Duration(milliseconds: 160),
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: buttonShape,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          animationDuration: const Duration(milliseconds: 160),
          minimumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.padded,
          shape: buttonShape,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: gold.withValues(alpha: dark ? .2 : .16),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: primary);
          }
          return IconThemeData(color: scheme.onSurfaceVariant);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          return TextStyle(
            color: states.contains(WidgetState.selected)
                ? primary
                : scheme.onSurfaceVariant,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
            fontSize: 12,
          );
        }),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: primary,
        unselectedLabelColor: scheme.onSurfaceVariant,
        indicatorColor: primary,
        dividerColor: scheme.outlineVariant,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: dark ? const Color(0xFF263750) : _sidebar,
        contentTextStyle: const TextStyle(color: Colors.white),
        actionTextColor: gold,
        behavior: SnackBarBehavior.floating,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: primary,
        linearTrackColor: primary.withValues(alpha: .15),
        circularTrackColor: primary.withValues(alpha: .15),
      ),
      iconTheme: IconThemeData(color: scheme.onSurfaceVariant),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        textColor: textColor,
        selectedColor: primary,
        selectedTileColor: gold.withValues(alpha: .12),
      ),
      useMaterial3: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'VTIndex',
      scaffoldMessengerKey: appScaffoldMessengerKey,
      navigatorKey: appNavigatorKey,
      debugShowCheckedModeBanner: false,
      theme: _lightTheme,
      darkTheme: _darkTheme,
      themeMode: _themeMode,
      home: _AppEntry(themeMode: _themeMode, onThemeModeChanged: _setThemeMode),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.themeMode = ThemeMode.system,
    this.onThemeModeChanged,
  });
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppEntry extends StatefulWidget {
  const _AppEntry({this.themeMode = ThemeMode.system, this.onThemeModeChanged});
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode>? onThemeModeChanged;

  @override
  State<_AppEntry> createState() => _AppEntryState();
}

class _AppEntryState extends State<_AppEntry> {
  bool _splashFinished = false;
  bool _sessionCheckComplete = false;
  bool _hasRestoredSession = false;
  bool _openingDashboard = false;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreExistingSession());
  }

  Future<void> _restoreExistingSession() async {
    try {
      // Biometric preference takes precedence over persisted JWT restoration.
      // When enabled, always route through LoginPage so its native biometric
      // prompt authorizes each fresh app launch before opening the dashboard.
      final biometricEnabled = await BiometricSignIn.instance.isEnabled();
      if (biometricEnabled) {
        _hasRestoredSession = false;
      } else {
        await AuthApi.instance.restoreSession();
        if (AuthApi.instance.hasToken &&
            await AuthApi.instance.isAuthenticated()) {
          _hasRestoredSession = true;
        }
      }
    } catch (_) {
      // A failed session check falls back to the login screen.
    }
    if (!mounted) return;
    setState(() => _sessionCheckComplete = true);
    if (_splashFinished && _hasRestoredSession) _openDashboard();
  }

  void _openDashboard() {
    if (!mounted || _openingDashboard) return;
    _openingDashboard = true;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => AppShell(
          themeMode: widget.themeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_splashFinished) {
      return _LogoAnimationSplash(
        onFinished: () {
          if (!mounted) return;
          setState(() => _splashFinished = true);
          if (_sessionCheckComplete && _hasRestoredSession) {
            _openDashboard();
          }
        },
      );
    }
    if (!_sessionCheckComplete || _hasRestoredSession || _openingDashboard) {
      return const Scaffold(
        backgroundColor: Color(0xFF0B1424),
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFFFFC533)),
        ),
      );
    }
    return LoginPage(onLogin: _openDashboard);
  }
}

class _LogoAnimationSplash extends StatefulWidget {
  const _LogoAnimationSplash({required this.onFinished});

  final VoidCallback onFinished;

  @override
  State<_LogoAnimationSplash> createState() => _LogoAnimationSplashState();
}

class _LogoAnimationSplashState extends State<_LogoAnimationSplash> {
  late final VideoPlayerController _controller;
  Timer? _fallbackTimer;
  bool _ready = false;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _controller = VideoPlayerController.asset(
      'assets/splash/Logo_animation.mp4',
    );
    _controller.addListener(_handlePlayback);
    _fallbackTimer = Timer(const Duration(seconds: 7), _finish);
    _initializeVideo();
  }

  Future<void> _initializeVideo() async {
    try {
      await _controller.initialize();
      if (!mounted || _finished) return;
      await _controller.setVolume(0);
      if (!mounted || _finished) return;
      await _controller.play();
      if (mounted && !_finished) setState(() => _ready = true);
    } catch (_) {
      _finish();
    }
  }

  void _handlePlayback() {
    final value = _controller.value;
    if (value.hasError) {
      _finish();
    } else if (value.isInitialized &&
        value.duration > Duration.zero &&
        value.position >= value.duration &&
        !value.isPlaying) {
      _finish();
    }
  }

  void _finish() {
    if (!mounted || _finished) return;
    _finished = true;
    _fallbackTimer?.cancel();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    widget.onFinished();
  }

  @override
  void dispose() {
    _fallbackTimer?.cancel();
    _controller.removeListener(_handlePlayback);
    _controller.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.white,
    body: SizedBox.expand(
      child: _ready
          ? FittedBox(
              fit: BoxFit.fill,
              child: SizedBox(
                width: _controller.value.size.width,
                height: _controller.value.size.height,
                child: VideoPlayer(_controller),
              ),
            )
          : const SizedBox.expand(),
    ),
  );
}

class _SectionPage extends StatelessWidget {
  const _SectionPage({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: _panel,
          border: Border.all(color: _border),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.construction_outlined, color: _gold, size: 30),
            const SizedBox(height: 12),
            Text(
              title,
              style: const TextStyle(
                color: _sidebar,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 7),
            const Text(
              'This section is ready to be connected to your account services.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

BrokerAccount _mapBrokerAccountFromApi(Map<String, dynamic> item) {
  double accountNum(dynamic value) => parseFinancialNumber(value) ?? 0;
  String accountMoney(dynamic value, String currency) {
    final prefix = currency.toUpperCase() == 'USD' ? r'$' : '';
    return '$prefix${accountNum(value).toStringAsFixed(2)}';
  }

  final login =
      (item['account_id'] ??
              item['login'] ??
              item['mt5_login'] ??
              item['account'] ??
              item['id'] ??
              '')
          .toString();
  final rawAccountType =
      (item['account_type'] ?? item['accountType'] ?? item['type'] ?? '')
          .toString()
          .trim();
  final accountType = rawAccountType.isNotEmpty ? rawAccountType : 'Standard';
  final groupMap = item['group'] is Map
      ? (item['group'] as Map).cast<String, dynamic>()
      : const <String, dynamic>{};
  final groupAlias =
      (item['group_alias'] ??
              item['group_alias_name'] ??
              item['trading_group_alias'] ??
              item['group_display_name'] ??
              groupMap['alias'] ??
              groupMap['group_alias'] ??
              '')
          .toString()
          .trim();
  final group =
      (item['group_name'] ?? groupMap['name'] ?? item['group_alias'] ?? '')
          .toString();
  final isDemo =
      item['is_demo'] == true ||
      rawAccountType.toLowerCase() == 'demo' ||
      group.toLowerCase().contains('demo');
  final currency = (item['currency'] ?? 'USD').toString();
  final balance = accountNum(item['balance']);
  final credit = accountNum(item['credit']);
  final profitRaw =
      item['profit'] ??
      item['floating_pnl'] ??
      item['floatingPnl'] ??
      item['floating_profit'] ??
      item['unrealized_pnl'] ??
      item['pnl'];
  final profit = parseFinancialNumber(profitRaw);
  final suppliedEquity = parseFinancialNumber(item['equity']);
  final calculatedEquity = balance + credit + (profit ?? 0);
  // Some account-list responses include equity=0 while balance is valid.
  // In that case show the account's balance + credit + floating P/L instead
  // of presenting a stale zero as the live equity.
  final equity =
      suppliedEquity == null || (suppliedEquity == 0 && calculatedEquity != 0)
      ? calculatedEquity
      : suppliedEquity;
  final server = item['server'] ?? item['server_name'] ?? item['serverName'];
  final leverage = (item['leverage'] ?? 100).toString();
  return BrokerAccount(
    (item['account_name'] ??
            item['name'] ??
            (isDemo ? 'Demo Account' : 'Trading Account'))
        .toString(),
    login,
    leverage.startsWith('1:') ? leverage : '1:$leverage',
    accountMoney(balance, currency),
    accountMoney(equity, currency),
    isDemo ? 'Demo MT5' : 'Live MT5',
    server: server?.toString().isNotEmpty == true ? server.toString() : null,
    currency: currency,
    floatingPnl: item['is_active'] == false || item['is_enabled'] == false
        ? null
        : profit ?? (equity - balance - credit),
    margin: accountNum(
      item['margin'] ?? item['used_margin'] ?? item['usedMargin'],
    ),
    freeMargin: item['free_margin'] != null
        ? accountNum(item['free_margin'])
        : item['freeMargin'] != null
        ? accountNum(item['freeMargin'])
        : equity -
              accountNum(
                item['margin'] ?? item['used_margin'] ?? item['usedMargin'],
              ),
    marginLevel: accountNum(item['margin_level'] ?? item['marginLevel']),
    credit: credit,
    groupName: group,
    groupAlias: groupAlias,
    accountType: accountType,
    isMt5Connected:
        item['is_mt5_connected'] == true || item['mt5_connected'] == true,
    isPrimary: item['is_primary'] == true,
  );
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  final MarketChartSymbolPickerController _chartSymbolPickerController = MarketChartSymbolPickerController();
  ThemeMode? _currentThemeMode;
  ThemeMode get _effectiveThemeMode => _currentThemeMode ?? widget.themeMode;
  String _selectedPage = 'Dashboard';
  String _chartInitialSymbol = '';
  String _chartHeaderSymbol = '';
  String _chartInitialAccountLogin = '';
  int _activityRefreshToken = 0;
  final Set<int> _visitedPrimaryTabs = <int>{0};
  StreamSubscription<int>? _unauthorizedSubscription;
  bool _isLoggingOut = false;
  bool _mandatoryUpdatePromptOpen = false;
  bool _versionManagementBackLocked = false;
  final List<String> _navigationHistory = <String>[];
  final GlobalKey<MamPageState> _mamKey = GlobalKey<MamPageState>();
  BrokerAccount? _selectedAccount;
  String _accountDetailsReturnPage = 'Trading Accounts';
  bool _balanceVisible = true;
  final Map<String, List<ActivityFundTransaction>> _appFundTransactions = {};
  final ScrollController _dashboardScrollController = ScrollController(
    keepScrollOffset: false,
  );
  final ScrollController _transactionsScrollController = ScrollController(
    keepScrollOffset: false,
  );
  final ScrollController _accountsScrollController = ScrollController(
    keepScrollOffset: false,
  );
  final ScrollController _moreScrollController = ScrollController(
    keepScrollOffset: false,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    FocusManager.instance.addListener(_handleFocusChange);
    PushMessagingService.instance.pendingActionUrl.addListener(
      _handlePushAction,
    );
    _unauthorizedSubscription = AuthApi.instance.onUnauthorizedSession.listen(
      _handleUnauthorizedSession,
    );
    _currentThemeMode = widget.themeMode;
    unawaited(AppUsageTelemetry.instance.initialize());
    unawaited(AppUsageTelemetry.instance.startSession());
    AppUsageTelemetry.instance.trackScreen(_selectedPage);
    AppNotificationCenter.instance.portfolioPositionsNotifier.addListener(
      _applyLivePortfolioPnl,
    );
    unawaited(PushMessagingService.instance.initializeAndRegister());
    unawaited(_loadTradingAccounts());
    if (!kDebugMode) {
      unawaited(_checkMandatoryAppUpdateOnLogin());
    }
    // Portfolio monitoring is required by the active Dashboard. Notifications
    // are fetched lazily when the notification center is opened.
  }

  Future<void> _checkMandatoryAppUpdateOnLogin() async {
    if (kDebugMode || !io.Platform.isAndroid || _mandatoryUpdatePromptOpen) {
      return;
    }
    try {
      final installedInfo = await PackageInfo.fromPlatform();
      final installedBuild = int.tryParse(installedInfo.buildNumber) ?? -1;
      final metadata = await _fetchAppUpdateMetadata();
      if (metadata == null || !metadata.available || !mounted) return;

      final majorChanged = isMajorAppVersionChanged(
        installedInfo.version,
        metadata.version,
      );
      final isNewer = isAppReleaseNewer(
        installedVersion: installedInfo.version,
        installedBuild: installedBuild,
        candidateVersion: metadata.version,
        candidateBuild: metadata.versionCode,
      );
      if (!majorChanged || !isNewer) return;

      String? cachedPath;
      String? cachedVersion;
      int? cachedBuild;
      final cached = await _loadCachedApkUpdate(
        installedVersion: installedInfo.version,
        installedBuild: installedBuild,
      );
      if (cached != null) {
        final serverNewerThanCached = isAppReleaseNewer(
          installedVersion: cached.version,
          installedBuild: cached.build,
          candidateVersion: metadata.version,
          candidateBuild: metadata.versionCode,
        );
        if (!serverNewerThanCached) {
          cachedPath = cached.path;
          cachedVersion = cached.version;
          cachedBuild = cached.build;
        }
      }

      if (!mounted || _mandatoryUpdatePromptOpen) return;
      _mandatoryUpdatePromptOpen = true;
      await showModalBottomSheet<void>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _MandatoryUpdateBottomSheet(
          installedVersion: installedInfo.version,
          installedBuild: installedBuild,
          installedPackageName: installedInfo.packageName,
          release: metadata,
          initialApkPath: cachedPath,
          initialApkVersion: cachedVersion,
          initialApkBuild: cachedBuild,
        ),
      );
    } catch (error) {
      debugPrint('[MandatoryUpdate] Post-login check failed: $error');
    } finally {
      _mandatoryUpdatePromptOpen = false;
    }
  }

  void _handlePushAction() {
    final action = PushMessagingService.instance.pendingActionUrl.value;
    if (action == null || action.isEmpty || !mounted) return;
    PushMessagingService.instance.pendingActionUrl.value = null;
    final value = action.toLowerCase();
    if (value.contains('security')) {
      _selectPage('Security Center');
    } else if (value.contains('withdraw')) {
      _selectPage('Withdraw');
    } else if (value.contains('deposit')) {
      _selectPage('Deposit');
    } else if (value.contains('transfer')) {
      _selectPage('Internal Transfer');
    } else if (value.contains('transaction') || value.contains('history')) {
      _selectPage('Transactions');
    } else if (value.contains('account') ||
        value.contains('trade') ||
        value.contains('position')) {
      _selectPage('Trading Accounts');
    } else {
      _selectPage('Dashboard');
    }
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.themeMode != widget.themeMode) {
      _currentThemeMode = widget.themeMode;
    }
  }

  void _changeThemeMode(ThemeMode mode) {
    if (_effectiveThemeMode != mode) {
      setState(() => _currentThemeMode = mode);
    }
    widget.onThemeModeChanged?.call(mode);
  }

  void _addAccount(BrokerAccount account) {
    if (!mounted) return;
    setState(() => _accounts.insert(0, account));
  }

  int _secondaryPageNavId = 0;
  double _lastScreenWidth = 0;
  double _maxWindowHeight = 0;

  @override
  void dispose() {
    AppNotificationCenter.instance.portfolioPositionsNotifier.removeListener(
      _applyLivePortfolioPnl,
    );
    _unauthorizedSubscription?.cancel();
    unawaited(AppUsageTelemetry.instance.dispose());
    unawaited(AppNotificationCenter.instance.stopPositionMonitoring());
    WidgetsBinding.instance.removeObserver(this);
    FocusManager.instance.removeListener(_handleFocusChange);
    PushMessagingService.instance.pendingActionUrl.removeListener(
      _handlePushAction,
    );
    _dashboardScrollController.dispose();
    _transactionsScrollController.dispose();
    _accountsScrollController.dispose();
    _moreScrollController.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      unawaited(AppUsageTelemetry.instance.startSession());
      // Re-read the account list after returning to the app so Primary changes
      // made by Admin/Manager are reflected on the client device.
      unawaited(_loadTradingAccounts(refresh: true));
      // Notification data is fetched when the user opens the notification center.
      unawaited(AppNotificationCenter.instance.resumePositionMonitoring());
    } else if (state == AppLifecycleState.paused) {
      AppUsageTelemetry.instance.endSession();
      // `inactive` is transient (system UI, permission prompts, notification
      // shade). Keep the WebSocket alive until the app is actually backgrounded.
      unawaited(AppNotificationCenter.instance.pausePositionMonitoring());
    }
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    if (mounted) {
      setState(() {});
    }
  }

  bool _isWindowShrunkForKeyboard(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (_lastScreenWidth != size.width) {
      _lastScreenWidth = size.width;
      _maxWindowHeight = size.height;
      return false;
    }
    if (size.height > _maxWindowHeight) {
      _maxWindowHeight = size.height;
    }
    return _maxWindowHeight > 0 && (_maxWindowHeight - size.height) > 120;
  }

  bool _isKeyboardOpen(BuildContext context) {
    if (BrokerBottomNavigation.isKeyboardOrInputActive(context)) {
      return true;
    }
    if (_isWindowShrunkForKeyboard(context)) {
      return true;
    }
    return false;
  }

  void _resetScrollFor(String page) {
    void performJump() {
      switch (page) {
        case 'Dashboard':
          if (_dashboardScrollController.hasClients) {
            _dashboardScrollController.jumpTo(0.0);
          }
        case 'Transactions':
          if (_transactionsScrollController.hasClients) {
            _transactionsScrollController.jumpTo(0.0);
          }
        case 'Trading Accounts':
          if (_accountsScrollController.hasClients) {
            _accountsScrollController.jumpTo(0.0);
          }
        case 'More':
          if (_moreScrollController.hasClients) {
            _moreScrollController.jumpTo(0.0);
          }
      }
    }

    performJump();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) performJump();
    });
  }

  final List<BrokerAccount> _accounts = <BrokerAccount>[];
  Future<void>? _accountsLoadFuture;
  bool _accountsLoading = false;
  String? _settingPrimaryAccountLogin;
  String? _accountsError;

  double _accountNumber(dynamic value) {
    return parseFinancialNumber(value) ?? 0;
  }

  void _applyLivePortfolioPnl() {
    final center = AppNotificationCenter.instance;
    if (!center.hasPortfolioSnapshot || !mounted) return;
    final monitoredAccountIds = center.monitoredPortfolioAccountIds;
    if (monitoredAccountIds.isEmpty) return;

    final pnlByAccount = <String, double>{};
    for (final row in center.portfolioPositionsNotifier.value) {
      final login = (row['_accountId'] ?? '').toString();
      if (login.isEmpty) continue;
      pnlByAccount[login] =
          (pnlByAccount[login] ?? 0) +
          _accountNumber(row['profit'] ?? row['pnl'] ?? row['floating_pnl']);
    }

    BrokerAccount updateAccount(BrokerAccount account) {
      if (!monitoredAccountIds.contains(account.login)) return account;
      final pnl = pnlByAccount[account.login] ?? 0.0;
      final balance = _accountNumber(account.balance);
      final equity = balance + account.credit + pnl;
      return account.copyWith(
        floatingPnl: pnl,
        equity: _accountMoney(equity, account.currency),
        freeMargin: equity - account.margin,
      );
    }

    setState(() {
      for (var i = 0; i < _accounts.length; i++) {
        _accounts[i] = updateAccount(_accounts[i]);
      }
      for (var i = 0; i < _demoAccounts.length; i++) {
        _demoAccounts[i] = updateAccount(_demoAccounts[i]);
      }
      final selectedLogin = _selectedAccount?.login;
      if (selectedLogin != null) {
        for (final account in <BrokerAccount>[..._accounts, ..._demoAccounts]) {
          if (account.login == selectedLogin) {
            _selectedAccount = account;
            break;
          }
        }
      }
    });
  }

  Future<void> _setPrimaryTradingAccount(BrokerAccount account) async {
    if (account.isPrimary || _settingPrimaryAccountLogin != null) return;

    setState(() => _settingPrimaryAccountLogin = account.login);
    try {
      final response = await AuthApi.instance.setMyPrimaryTradingAccount(
        account.login,
      );
      if (response['success'] != true) {
        throw StateError(
          (response['error'] ??
                  response['message'] ??
                  'The primary account could not be updated.')
              .toString(),
        );
      }

      // Trust the write endpoint's explicit confirmation. A subsequent list
      // refresh is useful, but it must not convert a successful write into a
      // misleading "set primary failed" message when the list API is offline.
      final confirmedAccountId = (response['account_id'] ?? account.login)
          .toString();
      if (confirmedAccountId != account.login ||
          response['is_primary'] != true) {
        throw StateError(
          'The server did not confirm the selected primary account.',
        );
      }

      if (!mounted) return;
      setState(() {
        for (var i = 0; i < _accounts.length; i++) {
          _accounts[i] = _accounts[i].copyWith(
            isPrimary: _accounts[i].login == account.login,
          );
        }
        for (var i = 0; i < _demoAccounts.length; i++) {
          _demoAccounts[i] = _demoAccounts[i].copyWith(isPrimary: false);
        }
        if (_selectedAccount != null) {
          final selectedLogin = _selectedAccount!.login;
          for (final updated in <BrokerAccount>[
            ..._accounts,
            ..._demoAccounts,
          ]) {
            if (updated.login == selectedLogin) {
              _selectedAccount = updated;
              break;
            }
          }
        }
      });
      showAppMessage(
        'Account #${account.login} is now your primary account.',
        type: AppFeedbackType.success,
      );

      try {
        await _loadTradingAccounts(refresh: true);
      } catch (_) {
        // Primary was already confirmed by the write API; retain optimistic state.
      }
    } on AuthApiException catch (error) {
      if (mounted) showAppMessage(error.message);
    } catch (error) {
      if (mounted) {
        showAppMessage(
          'Unable to set primary account: ${error.toString().replaceFirst('StateError: ', '')}',
        );
      }
    } finally {
      if (mounted) setState(() => _settingPrimaryAccountLogin = null);
    }
  }

  String _accountMoney(dynamic value, String currency) {
    final prefix = currency.toUpperCase() == 'USD' ? r'$' : '';
    return '$prefix${_accountNumber(value).toStringAsFixed(2)}';
  }

  BrokerAccount _mapApiAccount(Map<String, dynamic> item) =>
      _mapBrokerAccountFromApi(item);

  Future<void> _loadTradingAccounts({bool refresh = false}) {
    final ongoing = _accountsLoadFuture;
    if (ongoing != null) return ongoing;
    final request = _performLoadTradingAccounts(refresh: refresh);
    _accountsLoadFuture = request;
    return request.whenComplete(() {
      if (identical(_accountsLoadFuture, request)) {
        _accountsLoadFuture = null;
      }
    });
  }

  Future<void> _performLoadTradingAccounts({bool refresh = false}) async {
    setState(() {
      _accountsLoading = true;
      _accountsError = null;
    });
    try {
      await AuthApi.instance.restoreSession();
      if (!AuthApi.instance.hasToken) {
        throw const AuthApiException(
          'Your session has expired. Sign in again to load trading accounts.',
          statusCode: 401,
        );
      }
      final accountResponse = await AuthApi.instance.getUserTradingAccounts(
        fresh: refresh,
      );
      final rawAccounts = accountResponse['accounts'];
      final records = rawAccounts is List
          ? rawAccounts
                .whereType<Map>()
                .map((row) => row.cast<String, dynamic>())
                .toList(growable: false)
          : const <Map<String, dynamic>>[];
      final mapped = records
          .map(_mapApiAccount)
          .where((account) => account.login.isNotEmpty)
          .toList(growable: false);
      final liveAccounts = mapped
          .where((account) => account.type == 'Live MT5')
          .toList(growable: false);
      final demoAccounts = mapped
          .where((account) => account.type.startsWith('Demo MT5'))
          .toList(growable: false);
      if (!mounted) return;
      final selectedLogin = _selectedAccount?.login;
      BrokerAccount? refreshedSelectedAccount;
      if (selectedLogin != null) {
        for (final account in mapped) {
          if (account.login == selectedLogin) {
            refreshedSelectedAccount = account;
            break;
          }
        }
      }
      final selectedAccountWasRemoved =
          _selectedAccount != null && refreshedSelectedAccount == null;
      setState(() {
        _accounts
          ..clear()
          ..addAll(liveAccounts);
        _demoAccounts
          ..clear()
          ..addAll(demoAccounts);
        if (selectedAccountWasRemoved) {
          _selectedAccount = liveAccounts.isNotEmpty
              ? liveAccounts.first
              : null;
          if (_selectedPage == 'Account Details') {
            _selectedPage = 'Trading Accounts';
            _navigationHistory.clear();
            _secondaryPageNavId++;
          }
        } else if (refreshedSelectedAccount != null) {
          _selectedAccount = refreshedSelectedAccount;
        }
        _accountsLoading = false;
      });
      _applyLivePortfolioPnl();
    } on AuthApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _accountsLoading = false;
        _accountsError = error.statusCode == 401 || error.statusCode == 403
            ? 'Your session is no longer valid. Please sign in again.'
            : error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _accountsLoading = false;
        _accountsError = 'Unable to load trading accounts. Check your connection and try again.';
      });
    }
  }

  final List<BrokerAccount> _demoAccounts = <BrokerAccount>[];

  void _addDemoAccount(BrokerAccount account) {
    if (!mounted) return;
    setState(() => _demoAccounts.insert(0, account));
    showAppMessage('Demo account ${account.login} created successfully.');
  }

  String _getDefaultParentPage(String page) {
    return switch (page) {
      'Profile' ||
      'Security Center' ||
      'Settings' ||
      'MAM' ||
      'MAM Account' ||
      'MAM Manager' ||
      'MAM Investor' ||
      'Available MAM' ||
      'MAM Available' ||
      'Social Trading' ||
      'PAMM Account' ||
      'Platform' ||
      'Tickets' ||
      'Partnership' ||
      'Internal Transfer' => 'More',
      'Theme Mode' || 'Privacy Policy' || 'Version Management' => 'Settings',
      'Account Details' => _accountDetailsReturnPage,
      'Demo Accounts' => 'Trading Accounts',
      'Deposit' || 'Withdraw' => 'Dashboard',
      'Trade Report' => 'Transactions',
      _ => 'Dashboard',
    };
  }

  void _handleBack() {
    if (_selectedPage == 'Version Management' && _versionManagementBackLocked) {
      return;
    }
    if (_mamKey.currentState?.popSubView() == true) {
      return;
    }

    if (_navigationHistory.isNotEmpty) {
      final prev = _navigationHistory.removeLast();
      _secondaryPageNavId++;
      _resetScrollFor(prev);
      setState(() {
        _selectedPage = prev;
      });
      return;
    }
    final fallback = _getDefaultParentPage(_selectedPage);
    if (fallback != _selectedPage) {
      _secondaryPageNavId++;
      _resetScrollFor(fallback);
      setState(() {
        _selectedPage = fallback;
      });
      return;
    }
    if (_selectedPage != 'Dashboard') {
      _secondaryPageNavId++;
      _resetScrollFor('Dashboard');
      setState(() {
        _selectedPage = 'Dashboard';
      });
    }
  }

  Future<void> _openDashboardTradeReport() async {
    if (_accounts.isEmpty) {
      await _loadTradingAccounts(refresh: true);
    }
    if (!mounted) return;

    final accounts = List<BrokerAccount>.unmodifiable(_accounts);
    final selectedLogin =
        accounts.any((account) => account.login == _selectedAccount?.login)
        ? _selectedAccount!.login
        : (accounts.isNotEmpty ? accounts.first.login : null);

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TradeReportPage(
          accounts: accounts,
          selectedAccountLogin: selectedLogin,
          onAccountChanged: (login) {
            final index = _accounts.indexWhere(
              (account) => account.login == login,
            );
            if (index < 0 || !mounted) return;
            setState(() {
              _selectedAccount = _accounts[index];
            });
          },
          onBack: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
  }

  void _openAccount(BrokerAccount account) {
    _navigationHistory.add(_selectedPage);
    _secondaryPageNavId++;
    setState(() {
      _selectedAccount = account;
      _accountDetailsReturnPage = 'Trading Accounts';
      _selectedPage = 'Account Details';
    });
  }

  void _openDemoAccount(BrokerAccount account) {
    _navigationHistory.add(_selectedPage);
    _secondaryPageNavId++;
    setState(() {
      _selectedAccount = account;
      _accountDetailsReturnPage = 'Demo Accounts';
      _selectedPage = 'Account Details';
    });
  }

  void _openTradingAccount(BrokerAccount account) {
    final isDemo =
        account.type.toLowerCase().contains('demo') ||
        account.accountType.toLowerCase() == 'demo';
    if (isDemo) {
      _openDemoAccount(account);
    } else {
      _openAccount(account);
    }
  }

  void _selectPage(String rawPage) {
    final page = rawPage == 'activity' ? 'Transactions' : rawPage;
    if (_selectedPage == 'Version Management' &&
        _versionManagementBackLocked &&
        page != 'Version Management') {
      return;
    }
    if (page == 'Market Chart') {
      final accountLogin = _selectedAccount?.login ??
          (_accounts.isNotEmpty ? _accounts.first.login : '');
      final lastSymbol =
          _chartSymbolPickerController.symbolNotifier.value.trim().isNotEmpty
          ? _chartSymbolPickerController.symbolNotifier.value.trim()
          : _chartInitialSymbol.trim();
      final resolvedSymbol = lastSymbol.isNotEmpty
          ? lastSymbol
          : _resolveDefaultChartSymbol(accountLogin);
      _openMarketChart(
        symbol: resolvedSymbol,
        accountLogin: accountLogin,
      );
      return;
    }
    final primaryTab = switch (page) {
      'Dashboard' => 0,
      'Transactions' => 1,
      'Trading Accounts' => 2,
      'More' => 3,
      _ => null,
    };
    if (primaryTab != null) _visitedPrimaryTabs.add(primaryTab);
    if (page == _selectedPage) {
      _resetScrollFor(page);
      if (page == 'Transactions') {
        setState(() => _activityRefreshToken++);
      } else if (page == 'Trading Accounts' || page == 'Demo Accounts') {
        unawaited(_loadTradingAccounts(refresh: true));
      }
      return;
    }

    if (page == 'Open Account') {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        isDismissible: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black54,
        builder: (_) => _OpenLiveAccountSheet(onCreated: _addAccount),
      );
      return;
    }
    if (page == 'Create Demo Account' || page == 'Open Demo Account') {
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        isDismissible: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        barrierColor: Colors.black54,
        builder: (_) => _CreateDemoAccountSheet(onCreated: _addDemoAccount),
      );
      return;
    }
    if (page == 'Logout') {
      unawaited(_logoutAndReturnToEntry());
      return;
    }
    if (page == 'Security Center') {
      showSecurityPasswordModal(
        context,
        onVerified: () {
          if (!mounted) return;
          if (_selectedPage == 'Security Center') {
            _resetScrollFor('Security Center');
            return;
          }
          _navigationHistory.add(_selectedPage);
          _secondaryPageNavId++;
          _resetScrollFor('Security Center');
          setState(() => _selectedPage = 'Security Center');
        },
      );
      return;
    }

    switch (page) {
      case 'Dashboard' || 'Transactions' || 'Trading Accounts' || 'More':
        _navigationHistory.clear();
      default:
        _navigationHistory.add(_selectedPage);
    }
    _secondaryPageNavId++;
    _resetScrollFor(page);
    setState(() {
      if (page == 'Quotes') {
        _quotesInitialLogin = null;
        _quotesInitialCategory = null;
      }
      if (page == 'Deposit' || page == 'Withdraw') {
        _fundsInitialAccountId = null;
        _fundsInitialAccountLabel = null;
      }
      _selectedPage = page;
      if (page == 'Transactions') _activityRefreshToken++;
    });
    AppUsageTelemetry.instance.trackScreen(page);
    if (page == 'Trading Accounts' || page == 'Demo Accounts') {
      unawaited(_loadTradingAccounts(refresh: true));
    }
  }

  void _handleUnauthorizedSession(int statusCode) {
    if (!mounted || _isLoggingOut) return;
    showAppMessage(
      'Your session has expired. Please sign in again.',
      type: AppFeedbackType.warning,
    );
    unawaited(_logoutAndReturnToEntry());
  }

  Future<void> _logoutAndReturnToEntry() async {
    if (_isLoggingOut) return;
    _isLoggingOut = true;
    unawaited(AppNotificationCenter.instance.stopPositionMonitoring());
    AppNotificationCenter.instance.resetToDefault();
    try {
      // Stop foreground FCM callbacks and drain in-flight token registration
      // before the authenticated endpoint unregisters this installation.
      await PushMessagingService.instance.dispose();
    } catch (_) {}
    try {
      await AuthApi.instance.logout();
    } catch (_) {
      // Local credentials are cleared by AuthApi even when the request fails.
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => _AppEntry(
          themeMode: _effectiveThemeMode,
          onThemeModeChanged: widget.onThemeModeChanged,
        ),
      ),
      (route) => false,
    );
  }

  String? _quotesInitialLogin;
  String? _quotesInitialCategory;
  String? _fundsInitialAccountId;
  String? _fundsInitialAccountLabel;

  void _openFundsForAccount({
    required bool withdrawal,
    String? accountId,
    String? accountLabel,
  }) {
    final page = withdrawal ? 'Withdraw' : 'Deposit';
    _navigationHistory.add(_selectedPage);
    _secondaryPageNavId++;
    _resetScrollFor(page);
    final trimmedId = accountId?.trim();
    final trimmedLabel = accountLabel?.trim();
    setState(() {
      _fundsInitialAccountId = (trimmedId == null || trimmedId.isEmpty)
          ? null
          : trimmedId;
      _fundsInitialAccountLabel = (trimmedLabel == null || trimmedLabel.isEmpty)
          ? null
          : trimmedLabel;
      _selectedPage = page;
    });
  }

  Widget _buildMamPage({required int initialTab, bool enableQuotes = false}) {
    return MamPage(
      key: _mamKey,
      initialTab: initialTab,
      onBack: _handleBack,
      onOpenQuotes: enableQuotes
          ? (login) => _openQuotesForLogin(login, category: 'MAM')
          : null,
      onOpenDeposit: (accountId, accountLabel) => _openFundsForAccount(
        withdrawal: false,
        accountId: accountId,
        accountLabel: accountLabel,
      ),
      onOpenWithdraw: (accountId, accountLabel) => _openFundsForAccount(
        withdrawal: true,
        accountId: accountId,
        accountLabel: accountLabel,
      ),
    );
  }

  String _resolveDefaultChartSymbol(String accountLogin) {
    final cached = FlutterAppWebSocketService.instance.cachedSymbolsList(
      accountId: accountLogin,
    );
    final rawSymbols = cached?['symbols'];
    if (rawSymbols is List) {
      String? prefixMatch;
      for (final item in rawSymbols) {
        final name = (item is Map
                ? (item['symbol'] ?? item['name'] ?? '')
                : item)
            .toString()
            .trim();
        if (name.isEmpty) continue;
        final upper = name.toUpperCase();
        if (upper == 'EURUSD') return name;
        if (prefixMatch == null && upper.startsWith('EURUSD')) {
          prefixMatch = name;
        }
      }
      if (prefixMatch != null) return prefixMatch;
    }
    return 'EURUSD';
  }

  void _openMarketChart({required String symbol, required String accountLogin}) {
    _navigationHistory.add(_selectedPage);
    _secondaryPageNavId++;
    setState(() {
      _chartInitialSymbol = symbol;
      _chartHeaderSymbol = symbol;
      _chartSymbolPickerController.symbolChanged(symbol);
      _chartInitialAccountLogin = accountLogin;
      _selectedPage = 'Market Chart';
    });
  }

  void _openQuotesForLogin(String login, {String? category}) {
    _navigationHistory.add(_selectedPage);
    _secondaryPageNavId++;
    _resetScrollFor('Quotes');
    setState(() {
      _quotesInitialLogin = login.trim();
      _quotesInitialCategory = category;
      _selectedPage = 'Quotes';
    });
  }

  void _openQuotesForAccount(BrokerAccount account) {
    final isDemo =
        account.type.toLowerCase().contains('demo') ||
        account.accountType.toLowerCase() == 'demo' ||
        account.groupName.toLowerCase().contains('demo');
    if (isDemo) return;
    _openQuotesForLogin(account.login, category: 'Trading');
  }

  int get _primaryTabIndex => switch (_selectedPage) {
    'Dashboard' => 0,
    'Transactions' => 1,
    'Trading Accounts' => 2,
    'More' => 3,
    _ => -1,
  };

  Widget _buildSecondaryPage(String page) {
    return PageStorage(
      key: ValueKey('$page-$_secondaryPageNavId'),
      bucket: PageStorageBucket(),
      child: KeyedSubtree(
        key: ValueKey('$page-$_secondaryPageNavId'),
        child: switch (page) {
          'Deposit' => BrokerFundsPage(
            withdrawal: false,
            accountId: _fundsInitialAccountId,
            accountLabel: _fundsInitialAccountLabel,
            onBack: _handleBack,
            onSelectPage: _selectPage,
          ),
          'Withdraw' => BrokerFundsPage(
            withdrawal: true,
            accountId: _fundsInitialAccountId,
            accountLabel: _fundsInitialAccountLabel,
            onBack: _handleBack,
            onSelectPage: _selectPage,
          ),
          'Partnership' => BrokerPartnershipPage(
            onBack: _handleBack,
            onSelectPage: _selectPage,
          ),
          'PAMM Account' => PammPage(
            onBack: _handleBack,
            onSelectPage: _selectPage,
            onOpenQuotes: (login) =>
                _openQuotesForLogin(login, category: 'PAMM'),
          ),
          'Internal Transfer' => BrokerInternalTransferPage(
            accounts: _accounts,
            onBack: _handleBack,
            onSelectPage: _selectPage,
            onTransferCompleted: (fromLogin, toLogin, amount) {
              if (!mounted) return;
              setState(() {
                final fromIdx = _accounts.indexWhere(
                  (a) => a.login == fromLogin,
                );
                final toIdx = _accounts.indexWhere((a) => a.login == toLogin);
                if (fromIdx != -1) {
                  final fromAcc = _accounts[fromIdx];
                  final cur =
                      double.tryParse(
                        fromAcc.balance.replaceAll(RegExp(r'[^\d.]'), ''),
                      ) ??
                      0.0;
                  final newBal = (cur - amount).clamp(0.0, double.infinity);
                  final balStr = '\$${newBal.toStringAsFixed(2)}';
                  _accounts[fromIdx] = BrokerAccount(
                    fromAcc.name,
                    fromAcc.login,
                    fromAcc.leverage,
                    balStr,
                    balStr,
                    fromAcc.type,
                    server: fromAcc.server,
                    currency: fromAcc.currency,
                    floatingPnl: fromAcc.floatingPnl,
                    equityHistory: fromAcc.equityHistory,
                    openPositions: fromAcc.openPositions,
                    recentTrades: fromAcc.recentTrades,
                  );
                }
                if (toIdx != -1) {
                  final toAcc = _accounts[toIdx];
                  final cur =
                      double.tryParse(
                        toAcc.balance.replaceAll(RegExp(r'[^\d.]'), ''),
                      ) ??
                      0.0;
                  final newBal = cur + amount;
                  final balStr = '\$${newBal.toStringAsFixed(2)}';
                  _accounts[toIdx] = BrokerAccount(
                    toAcc.name,
                    toAcc.login,
                    toAcc.leverage,
                    balStr,
                    balStr,
                    toAcc.type,
                    server: toAcc.server,
                    currency: toAcc.currency,
                    floatingPnl: toAcc.floatingPnl,
                    equityHistory: toAcc.equityHistory,
                    openPositions: toAcc.openPositions,
                    recentTrades: toAcc.recentTrades,
                  );
                }

                // Record transfer in activity funds tab
                final now = DateTime.now();
                final timeStr =
                    'Today, ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
                final txId = 'trx-${now.millisecondsSinceEpoch % 1000000}';

                _appFundTransactions
                    .putIfAbsent(fromLogin, () => [])
                    .insert(
                      0,
                      ActivityFundTransaction(
                        id: '$txId-out',
                        isDeposit: false,
                        method: 'Internal Transfer',
                        amount: amount,
                        date: timeStr,
                        status: 'Completed',
                        sourceLogin: fromLogin,
                        destinationLogin: toLogin,
                        isTransfer: true,
                      ),
                    );

                _appFundTransactions
                    .putIfAbsent(toLogin, () => [])
                    .insert(
                      0,
                      ActivityFundTransaction(
                        id: '$txId-in',
                        isDeposit: true,
                        method: 'Internal Transfer',
                        amount: amount,
                        date: timeStr,
                        status: 'Completed',
                        sourceLogin: fromLogin,
                        destinationLogin: toLogin,
                        isTransfer: true,
                      ),
                    );
              });
            },
          ),
          'Demo Accounts' => BrokerDemoAccountsPage(
            accounts: [..._accounts, ..._demoAccounts],
            onAccountCreated: _addDemoAccount,
            onLiveAccountCreated: _addAccount,
            onRefresh: () => _loadTradingAccounts(refresh: true),
            onOpenLiveAccounts: () => _selectPage('Trading Accounts'),
            onAccountSelected: _openTradingAccount,
          ),
          'Account Details' when _selectedAccount != null =>
            BrokerAccountDetailsPage(
              account: _selectedAccount!,
              onBack: _handleBack,
              onSelectPage: _selectPage,
              onSetPrimary:
                  _selectedAccount!.type.toLowerCase().contains('demo') ||
                      _selectedAccount!.accountType.toLowerCase() == 'demo'
                  ? null
                  : () => _setPrimaryTradingAccount(_selectedAccount!),
              isSettingPrimary:
                  _settingPrimaryAccountLogin == _selectedAccount!.login,
            ),
          'Profile' ||
          'Profile Verification' ||
          'Profile Personal' ||
          'Profile Payments' => BrokerProfilePage(
            initialTabIndex: switch (page) {
              'Profile Personal' => 1,
              'Profile Verification' => 2,
              'Profile Payments' => 3,
              _ => 0,
            },
            onBack: _handleBack,
            onSelectPage: _selectPage,
          ),
          'Platform' => const BrokerDownloadCenterPage(),
          'Settings' => BrokerSettingsPage(
            themeMode: _effectiveThemeMode,
            onThemeModeChanged: _changeThemeMode,
            onSelectPage: _selectPage,
          ),
          'Theme Mode' => BrokerThemeModePage(
            themeMode: _effectiveThemeMode,
            onThemeModeChanged: _changeThemeMode,
          ),
          'Version Management' => BrokerVersionManagementPage(
            onBack: _handleBack,
            onBackLockChanged: (locked) {
              if (!mounted || _versionManagementBackLocked == locked) return;
              setState(() => _versionManagementBackLocked = locked);
            },
          ),
          'Tickets' => const BrokerTicketsPage(),
          'Privacy Policy' => const BrokerPrivacyPolicyPage(),
          'MAM' ||
          'MAM Account' => _buildMamPage(initialTab: 0, enableQuotes: true),
          'MAM Manager' => _buildMamPage(initialTab: 0, enableQuotes: true),
          'MAM Investor' => _buildMamPage(initialTab: 1),
          'Available MAM' || 'MAM Available' => _buildMamPage(initialTab: 2),
          'Social Trading' => _buildMamPage(initialTab: 0),
          'Security Center' => SecurityCenterPage(
            onBack: _handleBack,
            onSelectPage: _selectPage,
            onLogout: _logoutAndReturnToEntry,
          ),
          'Trade Report' => TradeReportPage(
            accounts: _accounts,
            selectedAccountLogin: _selectedAccount?.login,
            onAccountChanged: (login) {
              final index = _accounts.indexWhere((a) => a.login == login);
              if (index < 0 || !mounted) return;
              setState(() {
                _selectedAccount = _accounts[index];
              });
            },
            onBack: _handleBack,
          ),
          'Trade Pattern Analysis' => TradePatternAnalysisPage(
            accounts: _accounts,
            initialAccountLogin: _selectedAccount?.login ?? '3503',
            onBack: _handleBack,
            onSelectPage: _selectPage,
          ),
          'Market Chart' => MarketChartPage(
            symbol: _chartInitialSymbol,
            accountLogin: _chartInitialAccountLogin,
            isInvestorAccount: _accounts.any((account) =>
                account.login == _chartInitialAccountLogin &&
                (_brokerAccountCategory(account) == 'MAM Investor' ||
                    _brokerAccountCategory(account) == 'PAMM Investor')),
            onBack: _handleBack,
            symbolPickerController: _chartSymbolPickerController,
          ),
          'Quotes' => QuotesPage(
            initialAccounts: [
              ..._accounts.map(
                (a) => QuotesAccountSource(
                  login: a.login,
                  label: a.name,
                  category: 'Trading',
                  groupName: a.groupName,
                  groupAlias: a.groupAlias,
                ),
              ),
            ],
            initialSelectedLogin: _quotesInitialLogin,
            initialSelectedCategory: _quotesInitialCategory,
            onRefreshAccounts: () => _loadTradingAccounts(refresh: true),
            onOpenChart: _openMarketChart,
            onOpenTrade:
                ({
                  required String symbol,
                  required double sellPrice,
                  required double buyPrice,
                  required String sellDisplay,
                  required String buyDisplay,
                  required int digits,
                  required String accountLogin,
                }) {
                  _showQuickTradeDialog(
                    context,
                    symbol: symbol,
                    sellPrice: sellPrice,
                    buyPrice: buyPrice,
                    sellDisplay: sellDisplay,
                    buyDisplay: buyDisplay,
                    digits: digits,
                    accountLogin: accountLogin,
                  );
                },
            onOpenPendingTrade:
                ({
                  required String symbol,
                  required double sellPrice,
                  required double buyPrice,
                  required String sellDisplay,
                  required String buyDisplay,
                  required int digits,
                  required String accountLogin,
                }) {
                  AppHaptics.mediumImpact();
                  _showPendingTradeDialog(
                    context,
                    symbol: symbol,
                    accountLogin: accountLogin,
                    sellPrice: sellPrice,
                    buyPrice: buyPrice,
                    digits: digits,
                  );
                },
          ),
          _ => _SectionPage(title: page),
        },
      ),
    );
  }

  Widget _buildPrimaryTabLayer({
    required int index,
    required int activeIndex,
    required Widget Function() builder,
  }) {
    final active = activeIndex == index;
    // Keep a tab alive after its first visit, but do not mount inactive tabs
    // on app startup. Their initState API requests then run only on demand.
    final child = _visitedPrimaryTabs.contains(index)
        ? builder()
        : const SizedBox.shrink();
    return Offstage(
      offstage: !active,
      child: TickerMode(
        enabled: active,
        child: IgnorePointer(
          ignoring: !active,
          child: ExcludeSemantics(
            excluding: !active,
            child: AnimatedOpacity(
              opacity: active ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOut,
              child: child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardStartupState() {
    final theme = Theme.of(context);
    if (_accountsLoading) {
      final horizontalPadding = MediaQuery.sizeOf(context).width >= 700
          ? 24.0
          : 16.0;
      Widget block(double height, {double? width}) => Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(18),
        ),
      );
      return Container(
        color: theme.scaffoldBackgroundColor,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1080),
            child: AppSkeletonizer(
              enabled: true,
              child: SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  12,
                  horizontalPadding,
                  104 + MediaQuery.paddingOf(context).bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    block(136),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(child: block(176)),
                        const SizedBox(width: 14),
                        Expanded(child: block(176)),
                      ],
                    ),
                    const SizedBox(height: 22),
                    block(18, width: 150),
                    const SizedBox(height: 10),
                    block(76),
                    const SizedBox(height: 22),
                    block(18, width: 120),
                    const SizedBox(height: 10),
                    block(150),
                    const SizedBox(height: 22),
                    block(18, width: 130),
                    const SizedBox(height: 10),
                    block(280),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 32,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              _accountsError ?? 'Unable to load your trading accounts.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => unawaited(_loadTradingAccounts(refresh: true)),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryIndex = _primaryTabIndex;
    final isKeyboardOpen = _isKeyboardOpen(context);
    return PopScope(
      key: const Key('app_shell_pop_scope'),
      canPop:
          _selectedPage == 'Dashboard' &&
          _navigationHistory.isEmpty &&
          !(_mamKey.currentState?.hasActiveSubView ?? false),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: Scaffold(
        appBar: _AppHeader(
          titleListenable: _selectedPage == 'Market Chart'
              ? _chartSymbolPickerController.symbolNotifier
              : null,
          title: _selectedPage == 'Platform'
              ? 'Download Center'
              : _selectedPage == 'Market Chart'
                  ? (_chartHeaderSymbol.isNotEmpty
                      ? _chartHeaderSymbol
                      : _chartInitialSymbol)
                  : _selectedPage,
          onBack: switch (_selectedPage) {
            'Dashboard' ||
            'Transactions' ||
            'Trading Accounts' ||
            'More' => null,
            'Version Management' when _versionManagementBackLocked => null,
            _ => _handleBack,
          },
          onSelectPage: _selectPage,
          onChartSymbolTap: _selectedPage == 'Market Chart' ? _chartSymbolPickerController.open : null,
          accounts: List<BrokerAccount>.unmodifiable(_accounts),
          selectedAccountLogin: _selectedAccount?.login,
          onRefreshAccounts: () =>
              unawaited(_loadTradingAccounts(refresh: true)),
        ),
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SafeArea(
            top: false,
            bottom: false,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: LayoutBuilder(
                      builder: (context, constraints) => Center(
                        child: SizedBox(
                          width: constraints.maxWidth.clamp(0.0, 1280.0),
                          height: constraints.maxHeight,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Offstage(
                                offstage: primaryIndex == -1,
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    _buildPrimaryTabLayer(
                                      index: 0,
                                      activeIndex: primaryIndex,
                                      builder: () => _accountsLoading ||
                                              _accountsError != null
                                          ? _buildDashboardStartupState()
                                          : BrokerDashboardPage(
                                              accounts: List<BrokerAccount>.unmodifiable(
                                                _accounts,
                                              ),
                                              onRefreshAccounts: () =>
                                                  _loadTradingAccounts(refresh: true),
                                              balanceVisible: _balanceVisible,
                                              onToggleBalance: () => setState(
                                                () => _balanceVisible =
                                                    !_balanceVisible,
                                              ),
                                              onSelectPage: _selectPage,
                                              onOpenReport: _openDashboardTradeReport,
                                              onOpenMarketChart: _openMarketChart,
                                              scrollController:
                                                  _dashboardScrollController,
                                            ),
                                    ),
                                    _buildPrimaryTabLayer(
                                      index: 1,
                                      activeIndex: primaryIndex,
                                      builder: () => BrokerTransactionsPage(
                                        isActive: primaryIndex == 1,
                                        refreshToken: _activityRefreshToken,
                                        accounts: [
                                          ..._accounts,
                                          ..._demoAccounts,
                                        ],
                                        externalFundTransactions:
                                            _appFundTransactions,
                                        scrollController:
                                            _transactionsScrollController,
                                      ),
                                    ),
                                    _buildPrimaryTabLayer(
                                      index: 2,
                                      activeIndex: primaryIndex,
                                      builder: () => BrokerAccountsPage(
                                        onSelectPage: _selectPage,
                                        accounts: [
                                          ..._accounts,
                                          ..._demoAccounts,
                                        ],
                                        onAccountCreated: _addAccount,
                                        onDemoAccountCreated: _addDemoAccount,
                                        onAccountSelected: _openTradingAccount,
                                        scrollController:
                                            _accountsScrollController,
                                        isLoading: _accountsLoading,
                                        loadError: _accountsError,
                                        onRetry: () =>
                                            _loadTradingAccounts(refresh: true),
                                        onRefresh: () =>
                                            _loadTradingAccounts(refresh: true),
                                        onOpenQuotes: _openQuotesForAccount,
                                        onSetPrimary: _setPrimaryTradingAccount,
                                        settingPrimaryLogin:
                                            _settingPrimaryAccountLogin,
                                      ),
                                    ),
                                    _buildPrimaryTabLayer(
                                      index: 3,
                                      activeIndex: primaryIndex,
                                      builder: () => BrokerMorePage(
                                        onSelectPage: _selectPage,
                                        scrollController: _moreScrollController,
                                        isActive: primaryIndex == 3,
                                        hasLiveAccounts: _accountsLoading
                                            ? null
                                            : _accounts.isNotEmpty,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (primaryIndex == -1)
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 280),
                                  reverseDuration: const Duration(
                                    milliseconds: 200,
                                  ),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  transitionBuilder: (child, animation) {
                                    return FadeTransition(
                                      opacity: animation,
                                      child: child,
                                    );
                                  },
                                  child: _buildSecondaryPage(_selectedPage),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (!isKeyboardOpen &&
                    !const {
                      'Settings',
                      'Theme Mode',
                      'Privacy Policy',
                      'Version Management',
                      'Market Chart',
                    }.contains(_selectedPage))
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: RepaintBoundary(
                      child: BrokerBottomNavigation(
                        selectedPage: _selectedPage,
                        onSelect: _selectPage,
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
