import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:portfoy_app/models/asset_category.dart';
import 'package:portfoy_app/models/portfolio.dart';
import 'package:portfoy_app/models/portfolio_asset.dart';
import 'package:portfoy_app/models/portfolio_transaction.dart';
import 'package:portfoy_app/models/return_mode.dart';
import 'package:portfoy_app/providers/portfolio_provider.dart';
import 'package:portfoy_app/services/storage_service.dart';

// Keep these calculation checks independent of the inflation network/cache.
class _CalculationProvider extends PortfolioProvider {
  @override
  Future<void> refreshInflationData() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<_CalculationProvider> createProvider() async {
    final provider = _CalculationProvider();
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    addTearDown(provider.dispose);
    return provider;
  }

  Portfolio portfolio(String id, {bool debt = false}) => Portfolio(
    id: id,
    name: id,
    createdAt: DateTime(2026, 1, 1),
    isDebt: debt,
    assets: [
      PortfolioAsset(
        id: '$id-asset',
        name: id,
        symbol: debt ? 'TRY' : 'FUND',
        category: debt ? AssetCategory.doviz : AssetCategory.fon,
        purchaseDate: DateTime(2026, 1, 1),
        purchasePrice: debt ? 1 : 10,
        quantity: debt ? 300 : 100,
        currentPrice: debt ? 1 : 20,
        withholdingTaxRate: 20,
      ),
    ],
  );

  test(
    'custom GPN debt names survive adding transactions and reload',
    () async {
      final provider = await createProvider();
      await provider.addPortfolio(name: 'Borç', isDebt: true);
      final id = provider.rawPortfolios.single.id;
      await provider.addTransaction(
        id,
        PortfolioTransaction(
          id: 'debt-buy',
          portfolioId: id,
          assetId: 'debt-fund',
          symbol: 'GPN',
          name: 'Ahmet fon borcu',
          category: AssetCategory.fon,
          type: TransactionType.alis,
          date: DateTime(2026, 1, 1),
          price: 10,
          quantity: 100,
        ),
      );
      expect(
        provider.rawPortfolios.single.assets.single.name,
        'Ahmet fon borcu',
      );
      expect(
        provider.rawPortfolios.single.transactions.single.name,
        'Ahmet fon borcu',
      );
      // Explicit persistence/reload invokes the startup name-repair path too.
      await StorageService().savePortfolios(provider.rawPortfolios);
      final reloaded = await createProvider();
      expect(
        reloaded.rawPortfolios.single.assets.single.name,
        'Ahmet fon borcu',
      );
      expect(
        reloaded.rawPortfolios.single.transactions.single.name,
        'Ahmet fon borcu',
      );
    },
  );

  test(
    'debt affects wallet only in every mode; real amount remains net',
    () async {
      final provider = await createProvider();
      final investment = portfolio('investment');
      final debt = portfolio('debt', debt: true);
      provider.rawPortfolios.addAll([
        investment,
        portfolio('model').copyWith(isModel: true),
        portfolio('hidden').copyWith(isVisible: false),
      ]);
      provider.assetInflationRates['investment-asset'] = 50;

      for (final mode in ReturnCalculationMode.values) {
        await provider.setReturnMode(mode);
        final expectedAmount = mode == ReturnCalculationMode.brut ? 1000 : 800;
        final expectedPercent = switch (mode) {
          ReturnCalculationMode.brut => 100.0,
          ReturnCalculationMode.net => 80.0,
          ReturnCalculationMode.reel => 20.0,
        };
        final expectedValue = mode == ReturnCalculationMode.brut ? 2000 : 1800;

        for (final debtVisible in [true, false]) {
          provider.rawPortfolios.add(debt.copyWith(isVisible: debtVisible));
          expect(provider.displayGrandTotalProfit, expectedAmount);
          expect(
            provider.displayGrandTotalProfitPercent,
            closeTo(expectedPercent, 1e-9),
          );
          expect(
            provider.displayGrandTotalValue,
            expectedValue - (debtVisible ? 300 : 0),
          );
          provider.rawPortfolios.removeLast();
        }
      }
      expect(provider.grandTotalRealProfit, 300);
      expect(provider.grandTotalRealCost, 1500);
    },
  );

  test(
    'empty and debt-only portfolios have zero profit in every mode',
    () async {
      final provider = await createProvider();
      for (final mode in ReturnCalculationMode.values) {
        await provider.setReturnMode(mode);
        expect(provider.displayGrandTotalProfit, 0);
        expect(provider.displayGrandTotalProfitPercent, 0);
        provider.rawPortfolios.add(portfolio('debt', debt: true));
        expect(provider.displayGrandTotalValue, -300);
        expect(provider.displayGrandTotalProfit, 0);
        expect(provider.displayGrandTotalProfitPercent, 0);
        provider.rawPortfolios.clear();
      }
    },
  );
}
