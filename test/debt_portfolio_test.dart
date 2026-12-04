import 'package:portfoy_app/dialogs/add_transaction_dialog.dart';
import 'package:portfoy_app/dialogs/portfolio_detail_dialog.dart';
import 'package:portfoy_app/dialogs/widgets/transaction_sort_bar.dart';
import 'package:portfoy_app/widgets/asset_symbol_autocomplete.dart';
import 'package:provider/provider.dart';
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

  test(
    'visible debt reduces wallet value but leaves profit unchanged',
    () async {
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
    },
  );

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
  testWidgets('existing TRY debt suggestions omit quantity and payment saves', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final item = asset('card', 'Kart', 370000, 1);
    final portfolio = Portfolio(
      id: 'd',
      name: 'Borçlarım',
      createdAt: DateTime(2026),
      assets: [item],
      isDebt: true,
    );
    PortfolioTransaction? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddTransactionDialog(
            portfolio: portfolio,
            onSave: (transaction, _) => saved = transaction,
          ),
        ),
      ),
    );
    await tester.enterText(
      find.descendant(
        of: find.byType(AssetSymbolAutocomplete),
        matching: find.byType(TextFormField),
      ),
      'Türk Lirası',
    );
    final suggestion = find.byIcon(Icons.north_west_rounded);
    for (var i = 0; i < 30 && suggestion.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(suggestion, findsWidgets);
    expect(find.textContaining('Mevcut:'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddTransactionDialog(
            portfolio: portfolio,
            initialType: TransactionType.satis,
            onSave: (transaction, _) => saved = transaction,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Borç Seç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kart'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Adet'), '100');
    final save = find.text('Ödemeyi Kaydet');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump();
    expect(saved?.type, TransactionType.satis);
    expect(saved?.quantity, 100);
    expect(saved?.assetId, item.id);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });
  for (final width in [360.0, 720.0, 1100.0]) {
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
      expect(find.text('Borç'), findsOneWidget);
      await tester.tap(find.text('Ödeme Geçmişi'));
      await tester.pumpAndSettle();
      expect(find.text('Ödeme'), findsOneWidget);
      expect(find.text('0.1234'), findsOneWidget);
      expect(find.text('Kâr / Zarar'), findsNothing);
      expect(tester.takeException(), isNull);

      final provider = PortfolioProvider();
      await tester.pump();
      provider.rawPortfolios.add(portfolio);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: provider,
          child: MaterialApp(
            home: PortfolioDetailDialog(
              portfolioId: portfolio.id,
              isFullScreen: width < 720,
            ),
          ),
        ),
      );
      expect(find.text('Borç Takip'), findsNothing);
      final search = find.byType(TextField);
      final action = find.widgetWithText(ElevatedButton, 'Borç Al / Öde');
      final history = find.text('İşlem Geçmişi');
      expect(find.byType(TransactionSortBar), findsNothing);
      final fieldRect = tester.getRect(search);
      final actionRect = tester.getRect(action);
      expect(actionRect.right, closeTo(fieldRect.right, 1));
      if (width < 720) {
        expect(actionRect.left, closeTo(fieldRect.left, 1));
        expect(actionRect.top, greaterThan(tester.getBottomLeft(history).dy));
      } else {
        expect(actionRect.left, greaterThan(tester.getTopRight(history).dx));
      }
      await tester.tap(history);
      await tester.pump();
      expect(search, findsNothing);
      final sort = find.byType(TransactionSortBar);
      expect(sort, findsOneWidget);
      if (width < 720) {
        expect(tester.getTopLeft(sort).dy, greaterThan(actionRect.bottom));
      } else {
        expect(
          tester.getTopLeft(sort).dx,
          greaterThan(tester.getTopRight(history).dx),
        );
        expect(tester.getTopRight(sort).dx, lessThan(actionRect.left));
        for (final title in ['Fiyat', 'Adet', 'Tutar']) {
          final cells = find.text(title);
          expect(
            tester.getTopRight(cells.first).dx,
            tester.getTopRight(cells.last).dx,
          );
        }
      }
      final undo = find.byIcon(Icons.undo_rounded);
      Size badgeSize(String label) => tester.getSize(
        find
            .ancestor(of: find.text(label), matching: find.byType(Container))
            .first,
      );
      expect(badgeSize('Borç'), badgeSize('Ödeme'));
      expect(undo, findsOneWidget);
      await tester.ensureVisible(undo);
      await tester.tap(undo);
      await tester.pumpAndSettle();
      final confirmUndo = find.widgetWithText(ElevatedButton, 'Geri Al');
      expect(confirmUndo.hitTestable(), findsOneWidget);
      expect(provider.rawPortfolios.first.transactions, hasLength(2));
      await tester.tap(find.text('İptal'));
      await tester.pumpAndSettle();
      expect(provider.rawPortfolios.first.transactions, hasLength(2));
      await tester.tap(undo);
      await tester.pumpAndSettle();
      await tester.tap(confirmUndo);
      await tester.pumpAndSettle();
      expect(provider.rawPortfolios.first.transactions, hasLength(1));
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
