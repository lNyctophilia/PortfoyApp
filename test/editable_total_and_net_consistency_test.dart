import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:portfoy_app/dialogs/add_transaction_dialog.dart';
import 'package:portfoy_app/dialogs/asset_status_dialog.dart';
import 'package:portfoy_app/dialogs/portfolio_detail_dialog.dart';
import 'package:portfoy_app/dialogs/widgets/transaction_sort_bar.dart';
import 'package:portfoy_app/models/asset_category.dart';
import 'package:portfoy_app/models/portfolio.dart';
import 'package:portfoy_app/models/portfolio_asset.dart';
import 'package:portfoy_app/models/portfolio_transaction.dart';
import 'package:portfoy_app/models/return_mode.dart';
import 'package:portfoy_app/providers/portfolio_provider.dart';
import 'package:portfoy_app/services/market_data_service.dart';
import 'package:portfoy_app/utils/fifo_calculator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('1. GPN Legacy Cache & Crypto Icon Isolation Tests', () {
    test('Legacy unprefixed GPN Garanti cache never leaks into kripto or hisse', () {
      // Simulate legacy unprefixed cache write for GPN -> Garanti
      MarketDataService.cacheLogo(
        'GPN',
        'https://s3-symbol-logo.tradingview.com/garanti.svg',
      );

      // Fon: still resolves to Garanti logo
      final fonLogo = MarketDataService.getKnownAssetLogo(
        'GPN',
        AssetCategory.fon,
        'Garanti Portföy Para Piyasası Katılım (TL) Fonu',
      );
      expect(fonLogo, isNotNull);
      expect(fonLogo, contains('garanti'));

      // Hisse: Global Payments, never Garanti
      final hisseLogo = MarketDataService.getKnownAssetLogo(
        'GPN',
        AssetCategory.hisse,
        'Global Payments Inc.',
      );
      expect(hisseLogo, isNotNull);
      expect(hisseLogo, contains('global-payments'));
      expect(hisseLogo, isNot(contains('garanti')));

      // Kripto: never Garanti (must never return Turkish institution logo)
      final kriptoLogo = MarketDataService.getKnownAssetLogo(
        'GPN',
        AssetCategory.kripto,
        'Global Payments Inc / US Dollar',
      );
      expect(kriptoLogo, isNotNull);
      expect(kriptoLogo, isNot(contains('garanti')));
      expect(kriptoLogo, contains('/crypto/'));
    });
  });

  group('2. Net / Reel / Brüt Consistency & FIFO Net Target Math', () {
    test('PortfolioTransaction.netTotalAmount deducts withholding tax only on profitable sales', () {
      final saleTx = PortfolioTransaction(
        id: 'tx_s1',
        portfolioId: 'p1',
        type: TransactionType.satis,
        symbol: 'NNF',
        name: 'Hedef Fon',
        category: AssetCategory.fon,
        date: DateTime(2026, 2, 1),
        quantity: 100,
        price: 20, // 2000 TL gross
        costPrice: 10, // 1000 TL cost -> 1000 TL profit
        realizedProfit: 1000,
        withholdingTaxRate: 17.5, // 175 TL tax
      );
      expect(saleTx.totalAmount, 2000.0);
      expect(saleTx.withholdingTax, 175.0);
      expect(saleTx.netTotalAmount, 1825.0);

      final buyTx = PortfolioTransaction(
        id: 'tx_b1',
        portfolioId: 'p1',
        type: TransactionType.alis,
        symbol: 'NNF',
        name: 'Hedef Fon',
        category: AssetCategory.fon,
        date: DateTime(2026, 1, 1),
        quantity: 100,
        price: 10,
      );
      expect(buyTx.netTotalAmount, 1000.0);
    });

    test('sortPortfolioTransactions sorts by netTotalAmount when showNetValues is true', () {
      final txHighGrossLowNet = PortfolioTransaction(
        id: 'tx_high_gross',
        portfolioId: 'p1',
        type: TransactionType.satis,
        symbol: 'FON1',
        name: 'Fon 1',
        category: AssetCategory.fon,
        date: DateTime(2026, 2, 1),
        quantity: 100,
        price: 20, // gross: 2000, profit: 1500, tax 20% = 300 -> net: 1700
        costPrice: 5,
        realizedProfit: 1500,
        withholdingTaxRate: 20.0,
      );
      final txLowerGrossHigherNet = PortfolioTransaction(
        id: 'tx_high_net',
        portfolioId: 'p1',
        type: TransactionType.satis,
        symbol: 'FON2',
        name: 'Fon 2',
        category: AssetCategory.fon,
        date: DateTime(2026, 2, 2),
        quantity: 95,
        price: 20, // gross: 1900, profit: 0 -> net: 1900
        costPrice: 20,
        realizedProfit: 0,
        withholdingTaxRate: 20.0,
      );

      final grossSorted = sortPortfolioTransactions(
        [txHighGrossLowNet, txLowerGrossHigherNet],
        TransactionSortCriterion.amount,
        false,
        showNetValues: false,
      );
      expect(grossSorted.first.id, 'tx_high_gross');

      final netSorted = sortPortfolioTransactions(
        [txHighGrossLowNet, txLowerGrossHigherNet],
        TransactionSortCriterion.amount,
        false,
        showNetValues: true,
      );
      expect(netSorted.first.id, 'tx_high_net');
    });

    test('FifoCalculator.estimateQuantityForNetRevenue computes exact multi-lot quantity', () {
      final buy1 = PortfolioTransaction(
        id: 'b1',
        portfolioId: 'p1',
        type: TransactionType.alis,
        symbol: 'TST',
        name: 'Test Fon',
        category: AssetCategory.fon,
        date: DateTime(2026, 1, 1),
        quantity: 10,
        price: 10, // net/unit @ 20 = 20 - 0.2*(20-10) = 18 -> max net 180
      );
      final buy2 = PortfolioTransaction(
        id: 'b2',
        portfolioId: 'p1',
        type: TransactionType.alis,
        symbol: 'TST',
        name: 'Test Fon',
        category: AssetCategory.fon,
        date: DateTime(2026, 1, 10),
        quantity: 10,
        price: 15, // net/unit @ 20 = 20 - 0.2*(20-15) = 19 -> max net 190
      );
      final portfolio = Portfolio(
        id: 'p1',
        name: 'Test',
        createdAt: DateTime(2026, 1, 1),
        assets: [],
        transactions: [buy1, buy2],
      );

      final qty = FifoCalculator.estimateQuantityForNetRevenue(
        portfolio: portfolio,
        symbol: 'TST',
        targetNetRevenue: 218.0, // 180 from lot1 + 38 (2 * 19) from lot2
        salePrice: 20.0,
        withholdingTaxRate: 20.0,
      );
      expect(qty, closeTo(12.0, 1e-6));
    });

    testWidgets('PortfolioDetailDialog & AssetStatusDialog show net total in both Net and Reel modes',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final provider = PortfolioProvider();
      addTearDown(() => provider.dispose());
      await provider.addPortfolio(name: 'Fon Portföyü');
      final pId = provider.rawPortfolios.first.id;

      final buyTx = PortfolioTransaction(
        id: 'tx_buy',
        portfolioId: pId,
        type: TransactionType.alis,
        symbol: 'KUT',
        name: 'Kuveyt Türk Portföy Kıymetli Madenler Katılım Fonu',
        category: AssetCategory.fon,
        date: DateTime(2026, 1, 1),
        quantity: 150,
        price: 10,
      );
      final saleTx = PortfolioTransaction(
        id: 'tx_sell',
        portfolioId: pId,
        type: TransactionType.satis,
        symbol: 'KUT',
        name: 'Kuveyt Türk Portföy Kıymetli Madenler Katılım Fonu',
        category: AssetCategory.fon,
        date: DateTime(2026, 2, 1),
        quantity: 100,
        price: 20, // gross 2000, profit 1000, tax 17.5% = 175 -> net 1825
        costPrice: 10,
        realizedProfit: 1000,
        withholdingTaxRate: 17.5,
      );
      await provider.addTransaction(pId, buyTx);
      await provider.addTransaction(pId, saleTx);

      await provider.setReturnMode(ReturnCalculationMode.brut);
      await tester.pumpWidget(
        ChangeNotifierProvider<PortfolioProvider>.value(
          value: provider,
          child: MaterialApp(
            home: PortfolioDetailDialog(portfolioId: pId, isFullScreen: true),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.textContaining('İşlem Geçmişi'));
      await tester.pump();

      expect(find.text('₺2.000,00'), findsOneWidget);
      expect(find.text('₺1.825,00'), findsNothing);

      // Net mode -> 1.825,00 ₺
      await provider.setReturnMode(ReturnCalculationMode.net);
      await tester.pump();
      expect(find.text('₺1.825,00'), findsOneWidget);
      expect(find.text('₺2.000,00'), findsNothing);

      // Reel mode -> also 1.825,00 ₺
      await provider.setReturnMode(ReturnCalculationMode.reel);
      await tester.pump();
      expect(find.text('₺1.825,00'), findsOneWidget);
      expect(find.text('₺2.000,00'), findsNothing);

      // AssetStatusDialog -> Satış Geçmişi -> Toplam Gelir in Reel mode shows ₺1.825,00
      final portfolio = provider.getPortfolioById(pId)!;
      final asset = portfolio.assets.first;
      await tester.pumpWidget(
        MaterialApp(
          home: AssetStatusDialog(
            portfolio: portfolio,
            asset: asset,
            provider: provider,
            isFullScreen: true,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Satış Geçmişi'));
      await tester.pump();
      expect(find.text('₺1.825,00'), findsOneWidget);
      expect(find.text('₺2.000,00'), findsNothing);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });

  group('3. AddTransactionDialog Editable Total & Rounding Tests', () {
    testWidgets('Alış: entering 1200 for 500 TL stock updates Adet to 2 and Toplam to ₺1.000,00 only on submit/unfocus',
        (WidgetTester tester) async {
      final provider = PortfolioProvider();
      addTearDown(() => provider.dispose());
      await provider.addPortfolio(name: 'Test Portföy');
      final portfolio = provider.rawPortfolios.first;

      final initialAsset = PortfolioAsset(
        id: 'a1',
        symbol: 'XYZTEST',
        name: 'Test Hisse A.Ş.',
        category: AssetCategory.hisse,
        iconUrl: 'assets/icons/kuveyt_turk.svg',
        purchaseDate: DateTime(2026, 1, 1),
        purchasePrice: 500.0,
        quantity: 1.0,
        currentPrice: 500.0,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<PortfolioProvider>.value(
          value: provider,
          child: MaterialApp(
            home: AddTransactionDialog(
              portfolio: portfolio,
              initialAsset: initialAsset,
              initialType: TransactionType.alis,
              isFullScreen: true,
              onSave: (_, _) {},
            ),
          ),
        ),
      );
      await tester.pump();

      // Tap Toplam card to enter editing mode
      await tester.tap(find.byKey(const Key('alis_total_card')));
      await tester.pump();

      final totalInput = find.byKey(const Key('alis_total_input'));
      expect(totalInput, findsOneWidget);

      // Type 1200 WITHOUT pressing Enter yet -> Adet must remain '1'
      await tester.enterText(totalInput, '1200');
      await tester.pump();
      final qtyField = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Adet'),
      );
      expect(qtyField.controller!.text, '1');

      // Press Enter / Done -> Adet floors to 2 and Toplam becomes ₺1.000,00
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(qtyField.controller!.text, '2');
      expect(find.text('₺1.000,00'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('Satış: displays net total in Net/Reel mode and computes floored quantity from net target on Enter',
        (WidgetTester tester) async {
      final provider = PortfolioProvider();
      addTearDown(() => provider.dispose());
      await provider.addPortfolio(name: 'Fon Portföyü');
      final pId = provider.rawPortfolios.first.id;

      final buyTx = PortfolioTransaction(
        id: 'b1',
        portfolioId: pId,
        type: TransactionType.alis,
        symbol: 'KUT',
        name: 'Kuveyt Türk Portföy Kıymetli Madenler Katılım Fonu',
        category: AssetCategory.fon,
        iconUrl: 'assets/icons/kuveyt_turk.svg',
        date: DateTime(2026, 1, 1),
        quantity: 200,
        price: 10,
      );
      await provider.addTransaction(pId, buyTx);
      // Set currentPrice = 20 and withholdingTaxRate = 17.5 on the asset
      final p = provider.getPortfolioById(pId)!;
      final updatedAsset = p.assets.first.copyWith(
        currentPrice: 20.0,
        withholdingTaxRate: 17.5,
      );
      await provider.updateAsset(pId, updatedAsset);
      await provider.setReturnMode(ReturnCalculationMode.net);

      final livePortfolio = provider.getPortfolioById(pId)!;

      await tester.pumpWidget(
        ChangeNotifierProvider<PortfolioProvider>.value(
          value: provider,
          child: MaterialApp(
            home: AddTransactionDialog(
              portfolio: livePortfolio,
              initialType: TransactionType.satis,
              isFullScreen: true,
              onSave: (_, _) {},
            ),
          ),
        ),
      );
      await tester.pump();

      // Select KUT asset from bottom sheet picker
      await tester.tap(find.text('Portföyden satılacak varlığı seçin...'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.text('KUT').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      // 200 units @ 20 TL, cost 10 TL, 17.5% stopaj -> gross 4000, tax 350, net = 3650 TL
      // Both info card 'Toplam Fiyat' and bottom 'Toplam' show ₺3.650,00
      expect(find.text('₺3.650,00'), findsNWidgets(2));

      // Tap Satış Toplam card and enter 100 TL net target
      // Net per unit = 20 - 1.75 = 18.25 TL -> 100 / 18.25 = 5.479... -> floors to 5 units
      // 5 units net = 5 * 18.25 = 91.25 TL
      await tester.tap(find.byKey(const Key('satis_total_card')));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('satis_total_input')), '100');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();

      final qtyField = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Adet'),
      );
      expect(qtyField.controller!.text, '5');
      expect(find.text('₺91,25'), findsOneWidget);

      // Switching back to Brut mode shows gross 5 * 20 = ₺100,00 immediately
      await provider.setReturnMode(ReturnCalculationMode.brut);
      await tester.pump();
      expect(find.text('₺100,00'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });
  });
}
