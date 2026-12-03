import 'package:portfoy_app/dialogs/asset_status_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:portfoy_app/dialogs/add_edit_portfolio_dialog.dart';
import 'package:portfoy_app/features/debt_portfolio/widgets/debt_asset_tile.dart';
import 'package:portfoy_app/models/asset_category.dart';
import 'package:portfoy_app/models/portfolio.dart';
import 'package:portfoy_app/models/portfolio_asset.dart';
import 'package:portfoy_app/models/portfolio_transaction.dart';
import 'package:portfoy_app/providers/portfolio_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> waitForLoad(PortfolioProvider provider) async {
    while (provider.isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  PortfolioAsset asset(String id, String name, double quantity, double price) =>
      PortfolioAsset(
        id: id,
        name: name,
        symbol: 'TRY',
        category: AssetCategory.doviz,
        purchaseDate: DateTime(2026, 1, 1),
        purchasePrice: 1,
        quantity: quantity,
        currentPrice: price,
      );

  test('debt flag survives JSON and old portfolios remain standard', () {
    final debt = Portfolio(
      id: 'debt',
      name: 'Borç',
      createdAt: DateTime(2026, 1, 1),
      assets: [asset('a', 'Kredi Kartı', 100, 1)],
      isDebt: true,
    );
    expect(Portfolio.fromJson(debt.toJson()).isDebt, isTrue);
    final oldJson = debt.toJson()..remove('isDebt');
    expect(Portfolio.fromJson(oldJson).isDebt, isFalse);
    expect(Portfolio.fromJson(oldJson).isStandard, isTrue);
  });

  test('visible debt reduces wallet value but leaves profit unchanged', () async {
    final provider = PortfolioProvider();
    await waitForLoad(provider);
    final assets = Portfolio(
      id: 'assets',
      name: 'Yatırım',
      createdAt: DateTime(2026, 1, 1),
      assets: [asset('investment', 'Nakit', 1000, 2)],
    );
    final debt = Portfolio(
      id: 'debt',
      name: 'Borç',
      createdAt: DateTime(2026, 1, 1),
      assets: [asset('card', 'Kredi Kartı', 300, 1)],
      isDebt: true,
    );
    provider.rawPortfolios.addAll([assets, debt]);
    expect(provider.grandTotalDebt, 300);
    expect(provider.displayGrandTotalValue, 1700);
    expect(provider.displayGrandTotalProfit, 1000);
    provider.rawPortfolios[1] = debt.copyWith(isVisible: false);
    expect(provider.grandTotalDebt, 0);
    expect(provider.displayGrandTotalValue, 2000);
    expect(provider.displayGrandTotalProfit, 1000);
  });

  test('named TRY debts remain separate through payment and undo', () async {
    final provider = PortfolioProvider();
    await waitForLoad(provider);
    await provider.addPortfolio(name: 'Borç', isDebt: true);
    final id = provider.rawPortfolios.first.id;

    Future<void> add(
      String txId,
      String assetId,
      String name,
      TransactionType type,
      double quantity,
      DateTime date,
    ) async {
      await provider.addTransaction(
        id,
        PortfolioTransaction(
          id: txId,
          portfolioId: id,
          assetId: assetId,
          symbol: 'TRY',
          name: name,
          category: AssetCategory.doviz,
          type: type,
          price: 1,
          quantity: quantity,
          date: date,
          realizedProfit: 0,
          withholdingTaxRate: 0,
        ),
      );
    }

    await add(
      'a',
      'card',
      'Kredi Kartı',
      TransactionType.alis,
      100,
      DateTime(2026, 1, 1),
    );
    await add(
      'b',
      'friend',
      'Ahmet',
      TransactionType.alis,
      200,
      DateTime(2026, 1, 2),
    );
    await add(
      'c',
      'card',
      'Kredi Kartı',
      TransactionType.satis,
      40,
      DateTime(2026, 1, 3),
    );
    final debts = provider.getPortfolioById(id)!.assets;
    expect(debts.firstWhere((a) => a.name == 'Kredi Kartı').quantity, 60);
    expect(debts.firstWhere((a) => a.name == 'Ahmet').quantity, 200);
    await provider.deleteTransaction(id, 'c');
    expect(
      provider
          .getPortfolioById(id)!
          .assets
          .firstWhere((a) => a.name == 'Kredi Kartı')
          .quantity,
      100,
    );
  });

  testWidgets('portfolio creation offers debt tracking', (tester) async {
    bool? savedDebtType;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddEditPortfolioDialog(
            onSave:
                (String name, String description, bool isModel, bool isDebt) {
                  savedDebtType = isDebt;
                },
          ),
        ),
      ),
    );
    expect(find.text('Borç Takip'), findsOneWidget);
    await tester.tap(find.text('Borç Takip'));
    await tester.enterText(find.byType(TextFormField).first, 'Borçlarım');
    await tester.tap(find.text('Portföyü Oluştur'));
    await tester.pump();
    expect(savedDebtType, isTrue);
  });

  testWidgets(
    'debt asset tile shows quantity and current TL debt without profit',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DebtAssetTile(
              asset: asset('card', 'Kredi Kartı', 100, 1),
              onDetails: () {},
              onPay: () {},
              onDelete: () {},
            ),
          ),
        ),
      );
      expect(find.textContaining('100 Adet'), findsOneWidget);
      expect(find.text('Güncel TL Borcu'), findsOneWidget);
      expect(find.textContaining('K/Z'), findsNothing);
    },
  );
  for (final width in [360.0, 1100.0]) {
    testWidgets('debt detail shows additions and payments at width $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 800);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final item = asset('a', 'Kredi Kartı', 100, 1);
      final portfolio = Portfolio(
        id: 'd',
        name: 'Borç',
        isDebt: true,
        createdAt: DateTime(2026),
        assets: [item],
        transactions: [
          for (final type in TransactionType.values)
            PortfolioTransaction(
              id: type.name,
              portfolioId: 'd',
              assetId: item.id,
              symbol: item.symbol,
              name: item.name,
              category: item.category,
              date: DateTime(2026),
              type: type,
              price: 10,
              quantity: 0.1234,
            ),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: AssetStatusDialog(
            portfolio: portfolio,
            asset: item,
            provider: PortfolioProvider(),
            isFullScreen: width < 700,
          ),
        ),
      );
      expect(find.text('Borç Ekleme'), findsOneWidget);
      await tester.tap(find.text('Ödeme Geçmişi'));
      await tester.pumpAndSettle();
      expect(find.text('Ödeme'), findsOneWidget);
      expect(find.text('0.1234'), findsOneWidget);
      expect(find.text('Kâr / Zarar'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
