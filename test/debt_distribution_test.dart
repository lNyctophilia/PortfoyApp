import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portfoy_app/dialogs/add_transaction_dialog.dart';
import 'package:portfoy_app/features/debt_portfolio/widgets/debt_card_content.dart';
import 'package:portfoy_app/models/asset_category.dart';
import 'package:portfoy_app/models/portfolio.dart';
import 'package:portfoy_app/models/portfolio_asset.dart';
import 'package:portfoy_app/models/portfolio_transaction.dart';
import 'package:portfoy_app/widgets/category_distribution_bar.dart';

PortfolioAsset debt(
  String id,
  String name,
  double value, {
  String symbol = 'TRY',
  AssetCategory category = AssetCategory.doviz,
}) => PortfolioAsset(
  id: id,
  name: name,
  symbol: symbol,
  category: category,
  purchaseDate: DateTime(2026),
  purchasePrice: 1,
  quantity: 1,
  currentPrice: value,
  withholdingTaxRate: 20,
);

Portfolio portfolio(List<PortfolioAsset> assets, {bool isDebt = true}) =>
    Portfolio(
      id: 'p',
      name: 'Borç',
      createdAt: DateTime(2026),
      assets: assets,
      isDebt: isDebt,
    );

void main() {
  testWidgets('non TRY debt form saves its optional name and symbol', (tester) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final item = debt('gold', 'Gram Altın', 3500, symbol: 'GA', category: AssetCategory.emtia);
    PortfolioTransaction? saved;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AddTransactionDialog(
      portfolio: portfolio([item]), initialAsset: item,
      onSave: (transaction, _) => saved = transaction,
    ))));
    final nameField = find.widgetWithText(TextFormField, 'Borç Adı (Opsiyonel)');
    expect(nameField, findsOneWidget);
    await tester.enterText(nameField, 'Halil Köse');
    final save = find.text('Borcu Kaydet');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump();
    expect(saved?.name, 'Halil Köse');
    expect(saved?.symbol, 'GA');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  });

  test(
    'debt allocation separates names and combines matching debt identities',
    () {
      final p = portfolio([
        debt('a', 'Halil Köse', 50),
        debt('b', ' halil köse ', 50),
        debt('c', 'Diğer', 200),
        debt('d', 'Halil Köse', 100, symbol: 'USD'),
        debt('e', 'Ödenmiş', 0),
      ]);
      final allocations = p.assetAllocations;
      expect(allocations, hasLength(3));
      expect(allocations.first.percentage, 50);
      final halil = allocations.singleWhere(
        (a) => a.symbol == 'TRY' && a.name == 'Halil Köse',
      );
      expect(halil.value, 100);
      expect(halil.percentage, 25);
      expect(allocations.map((a) => a.percentage).reduce((a, b) => a + b), 100);
    },
  );

  test(
    'debt shares use gross current debt while investments keep symbol grouping',
    () {
      final assets = [
        debt('a', 'A', 100, category: AssetCategory.fon),
        debt('b', 'B', 300, category: AssetCategory.fon),
      ];
      expect(portfolio(assets).assetAllocations.last.percentage, 25);
      expect(portfolio(assets, isDebt: false).assetAllocations, hasLength(1));
      expect(portfolio([debt('z', '', 0)]).assetAllocations, isEmpty);
    },
  );

  testWidgets(
    'debt card shows named percentages and preserves other grouping',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DebtCardContent(
              portfolio: portfolio([
                debt('a', 'Halil Köse', 100),
                debt('b', 'Diğer', 300),
              ]),
            ),
          ),
        ),
      );
      expect(find.text('%25,00 TRY (Halil Köse)'), findsOneWidget);
      expect(find.text('%75,00 TRY (Diğer)'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DebtCardContent(
              portfolio: portfolio(
                List.generate(5, (i) => debt('$i', 'Kişi $i', 100)),
              ),
            ),
          ),
        ),
      );
      expect(find.text('%40,00 +2 Diğer'), findsOneWidget);
    },
  );

  testWidgets('long debt labels and amounts fit narrow layouts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: CategoryDistributionBar(
              showAmounts: true,
              portfolio: portfolio([
                debt(
                  'a',
                  'Halil Köse uzun açıklamalı borç notu ve ödeme bilgileri',
                  100,
                ),
              ]),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Halil Köse'), findsOneWidget);
  });
}
