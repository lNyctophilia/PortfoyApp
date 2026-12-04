import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portfoy_app/dialogs/add_transaction_dialog.dart';
import 'package:portfoy_app/features/model_portfolio/dialogs/add_edit_model_asset_dialog.dart';
import 'package:portfoy_app/models/asset_category.dart';
import 'package:portfoy_app/models/portfolio.dart';
import 'package:portfoy_app/models/portfolio_asset.dart';
import 'package:portfoy_app/widgets/asset_symbol_autocomplete.dart';

PortfolioAsset asset(String symbol, double allocation) => PortfolioAsset(
  id: symbol,
  name: '$symbol varlığı',
  symbol: symbol,
  category: AssetCategory.fon,
  purchaseDate: DateTime(2026),
  purchasePrice: 1,
  currentPrice: 1,
  quantity: allocation,
  targetAllocationPercent: allocation,
);

Portfolio portfolio(double allocation) => Portfolio(
  id: 'model',
  name: 'Model',
  createdAt: DateTime(2026),
  isModel: true,
  assets: [asset('AAA', allocation)],
);

void main() {
  test('full target and legacy allocations disable adding model assets', () {
    expect(portfolio(99).hasRemainingModelAllocation, isTrue);
    expect(portfolio(100).hasRemainingModelAllocation, isFalse);
    final legacy = Portfolio(
      id: 'legacy',
      name: 'Legacy',
      createdAt: DateTime(2026),
      isModel: true,
      assets: [asset('AAA', 100).copyWith(targetAllocationPercent: 0)],
    );
    expect(legacy.hasRemainingModelAllocation, isFalse);
  });

  testWidgets(
    'model share cannot exceed remaining allocation and chips cap it',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddTransactionDialog(
              portfolio: portfolio(80),
              onSave: (_, _) {},
            ),
          ),
        ),
      );
      final share = find.widgetWithText(TextFormField, 'Yüzdelik Pay (%)');
      await tester.enterText(share, '21');
      final field = tester.widget<TextFormField>(share);
      expect(field.validator!('21'), 'Toplam pay %100’ü aşamaz');
      expect(field.validator!('20'), isNull);
      await tester.tap(find.text('%50'));
      await tester.pump();
      expect(field.controller!.text, '20');
      await tester.tap(find.text('%10'));
      await tester.pump();
      expect(field.controller!.text, '10');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('full allocation rejects a new share', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddTransactionDialog(
            portfolio: portfolio(100),
            onSave: (_, _) {},
          ),
        ),
      ),
    );
    final field = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Yüzdelik Pay (%)'),
    );
    expect(field.validator!('1'), 'Toplam pay %100’ü aşamaz');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('legacy model editor excludes edited asset from total', (
    tester,
  ) async {
    final model = portfolio(80);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AddEditModelAssetDialog(
            portfolio: model,
            asset: model.assets.single,
            onSave: (_) {},
          ),
        ),
      ),
    );
    final field = tester.widget<TextFormField>(
      find.widgetWithText(TextFormField, 'Portföy Payı / Ağırlık (%)'),
    );
    expect(field.validator!('100'), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('inline asset name stays aligned when validation error appears', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'AAA');
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: Form(
                key: form,
                child: AssetSymbolAutocomplete(
                  controller: controller,
                  category: AssetCategory.doviz,
                  assetName: 'Uzun varlık adı',
                  onSelected: (_) {},
                  validator: (_) => 'Geçersiz varlık',
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final before = tester.getCenter(find.text('Uzun varlık adı'));
    final inputBefore = tester.getTopLeft(find.byType(TextFormField));
    form.currentState!.validate();
    await tester.pumpAndSettle();
    final after = tester.getCenter(find.text('Uzun varlık adı'));
    final inputAfter = tester.getTopLeft(find.byType(TextFormField));
    expect(after.dy - inputAfter.dy, closeTo(before.dy - inputBefore.dy, 0.1));
    expect(find.text('Geçersiz varlık'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Uzun varlık adı'));
    await tester.pump();
    expect(find.text('Uzun varlık adı'), findsNothing);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
