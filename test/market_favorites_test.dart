import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:crm_app/services/market_favorites.dart';

void main() {
  test('isDefaultFavoriteSymbol matches symbols starting with default pairs', () {
    expect(isDefaultFavoriteSymbol('EURUSD'), isTrue);
    expect(isDefaultFavoriteSymbol('eurusd.r'), isTrue);
    expect(isDefaultFavoriteSymbol('GBPUSDm'), isTrue);
    expect(isDefaultFavoriteSymbol('USDJPY.vip'), isTrue);
    expect(isDefaultFavoriteSymbol('AUDUSD'), isTrue);
    expect(isDefaultFavoriteSymbol('USDCHF'), isTrue);
    expect(isDefaultFavoriteSymbol('USDCAD'), isTrue);
    expect(isDefaultFavoriteSymbol('NZDUSD'), isTrue);
    expect(isDefaultFavoriteSymbol('USDCNH'), isTrue);
    expect(isDefaultFavoriteSymbol('XAUUSD'), isFalse);
    expect(isDefaultFavoriteSymbol('BTCUSD'), isFalse);
  });

  test('seedDefaultMarketFavoritesIfNeeded seeds once when unset and respects user edits', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});

    final seeded = await seedDefaultMarketFavoritesIfNeeded(<String>[
      'EURUSD.r',
      'GBPUSD.r',
      'XAUUSD.r',
      'usdcnh',
    ]);
    expect(seeded, equals(<String>{'EURUSD.R', 'GBPUSD.R', 'USDCNH'}));

    // Once saved, even if user clears all favorites, defaults are not re-seeded.
    await saveMarketFavorites(<String>{});
    final afterClear = await seedDefaultMarketFavoritesIfNeeded(<String>[
      'EURUSD.r',
      'USDJPY.r',
    ]);
    expect(afterClear, isNull);
    expect(await loadMarketFavorites(), isEmpty);
  });
}
