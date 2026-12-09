import 'package:shared_preferences/shared_preferences.dart';

const String kMarketFavoritesStorageKey = 'dashboard_market_favorites_v1';

const List<String> kDefaultFavoriteSymbolPrefixes = <String>[
  'EURUSD',
  'GBPUSD',
  'USDJPY',
  'AUDUSD',
  'USDCHF',
  'USDCAD',
  'NZDUSD',
  'USDCNH',
];

bool isDefaultFavoriteSymbol(String symbol) {
  final normalized = symbol.trim().toUpperCase();
  if (normalized.isEmpty) return false;
  return kDefaultFavoriteSymbolPrefixes.any(normalized.startsWith);
}

Set<String> normalizeMarketFavorites(Iterable<String> symbols) {
  return symbols
      .map((s) => s.trim().toUpperCase())
      .where((s) => s.isNotEmpty)
      .toSet();
}

Future<Set<String>> loadMarketFavorites() async {
  final prefs = await SharedPreferences.getInstance();
  final stored = prefs.getStringList(kMarketFavoritesStorageKey) ?? const <String>[];
  return normalizeMarketFavorites(stored);
}

/// Seeds default favorites from [availableSymbols] when no user preference has
/// been saved yet (`getStringList` is `null`).
Future<Set<String>?> seedDefaultMarketFavoritesIfNeeded(
  Iterable<String> availableSymbols,
) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getStringList(kMarketFavoritesStorageKey) != null) {
    return null;
  }
  final matched = normalizeMarketFavorites(
    availableSymbols.where(isDefaultFavoriteSymbol),
  );
  if (matched.isEmpty) return null;
  await prefs.setStringList(
    kMarketFavoritesStorageKey,
    matched.toList()..sort(),
  );
  return matched;
}

Future<void> saveMarketFavorites(Set<String> favorites) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(
    kMarketFavoritesStorageKey,
    normalizeMarketFavorites(favorites).toList()..sort(),
  );
}
