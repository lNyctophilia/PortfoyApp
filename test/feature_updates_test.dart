import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:portfoy_app/dialogs/widgets/transaction_sort_bar.dart';
import 'package:portfoy_app/features/model_portfolio/models/model_portfolio_analysis.dart';
import 'package:portfoy_app/features/model_portfolio/services/model_portfolio_service.dart';
import 'package:portfoy_app/features/model_portfolio/widgets/model_monthly_history_view.dart';
import 'package:portfoy_app/models/asset_category.dart';
import 'package:portfoy_app/models/portfolio.dart';
import 'package:portfoy_app/models/portfolio_asset.dart';
import 'package:portfoy_app/models/portfolio_transaction.dart';
import 'package:portfoy_app/services/market_data_service.dart';
import 'package:portfoy_app/services/portfolio_export_service.dart';
import 'package:portfoy_app/theme/app_theme.dart';

void main() {
  group('PortfolioExportService', () {
    final now = DateTime(2026, 12, 4);
    final livePortfolio = Portfolio(
      id: 'p_live',
      name: 'Borsa',
      createdAt: now,
      assets: [
        PortfolioAsset(
          id: 'a1',
          name: 'Türk Hava Yolları',
          symbol: 'THYAO',
          category: AssetCategory.hisse,
          purchaseDate: DateTime(2025, 1, 10),
          purchasePrice: 250,
          quantity: 10,
          currentPrice: 300,
        ),
      ],
    );
    final debtPortfolio = Portfolio(
      id: 'p_debt',
      name: 'Borçlar',
      isDebt: true,
      createdAt: now,
      assets: [
        PortfolioAsset(
          id: 'd1',
          name: 'Kredi Kartı',
          symbol: 'USD',
          category: AssetCategory.doviz,
          purchaseDate: DateTime(2025, 2, 5),
          purchasePrice: 34,
          quantity: 100,
          currentPrice: 35,
        ),
      ],
    );
    final modelPortfolio = Portfolio(
      id: 'p_model',
      name: 'Modelim',
      isModel: true,
      createdAt: now,
      assets: [
        PortfolioAsset(
          id: 'm1',
          name: 'TCD',
          symbol: 'TCD',
          category: AssetCategory.fon,
          purchaseDate: DateTime(2024, 1, 1),
          purchasePrice: 10,
          quantity: 1,
          currentPrice: 15,
          targetAllocationPercent: 100,
        ),
      ],
    );

    test('includes only live and debt portfolios, excludes model', () {
      final filtered = PortfolioExportService.filterExportablePortfolios([
        livePortfolio,
        debtPortfolio,
        modelPortfolio,
      ]);
      expect(filtered.length, 2);
      expect(filtered.map((p) => p.id), ['p_live', 'p_debt']);
    });

    test('markdown omits dates and includes assets and quantities', () {
      final md = PortfolioExportService.generateMarkdown([
        livePortfolio,
        debtPortfolio,
        modelPortfolio,
      ]);
      expect(md, contains('Borsa'));
      expect(md, contains('THYAO'));
      expect(md, contains('Borçlar'));
      expect(md, contains('Kredi Kartı'));
      expect(md, isNot(contains('Modelim')));
      expect(md, isNot(contains('10.01.2025')));
    });

    test('excel and pdf generate non-empty binary outputs', () async {
      final xlsx = PortfolioExportService.generateExcel([livePortfolio, debtPortfolio]);
      expect(xlsx.isNotEmpty, isTrue);

      final pdf = await PortfolioExportService.generatePdf([livePortfolio, debtPortfolio]);
      expect(pdf.length, greaterThan(100));
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    });
  });

  group('TransactionSortCriterion.addedOrder', () {
    test('preserves insertion order descending and reverses ascending', () {
      final txNewest = PortfolioTransaction(
        id: 'tx_3',
        portfolioId: 'p1',
        type: TransactionType.alis,
        symbol: 'AAA',
        name: 'A',
        category: AssetCategory.hisse,
        date: DateTime(2026, 1, 1),
        quantity: 1,
        price: 10,
      );
      final txMiddle = PortfolioTransaction(
        id: 'tx_2',
        portfolioId: 'p1',
        type: TransactionType.alis,
        symbol: 'BBB',
        name: 'B',
        category: AssetCategory.hisse,
        date: DateTime(2026, 3, 1),
        quantity: 1,
        price: 10,
      );
      final txOldest = PortfolioTransaction(
        id: 'tx_1',
        portfolioId: 'p1',
        type: TransactionType.alis,
        symbol: 'CCC',
        name: 'C',
        category: AssetCategory.hisse,
        date: DateTime(2026, 2, 1),
        quantity: 1,
        price: 10,
      );

      final list = [txNewest, txMiddle, txOldest];
      final desc = sortPortfolioTransactions(
        list,
        TransactionSortCriterion.addedOrder,
        false,
      );
      expect(desc.map((t) => t.id), ['tx_3', 'tx_2', 'tx_1']);

      final asc = sortPortfolioTransactions(
        list,
        TransactionSortCriterion.addedOrder,
        true,
      );
      expect(asc.map((t) => t.id), ['tx_1', 'tx_2', 'tx_3']);
    });
  });

  group('MarketDataService & ModelPortfolioService non-zero earliest date', () {
    test('skips zero-price entries for earliestDate and earliestPrice', () {
      final history = <DateTime, double>{
        DateTime(2023, 1, 1): 0.0,
        DateTime(2023, 1, 2): 0.0,
        DateTime(2023, 1, 3): 12.5,
        DateTime(2023, 1, 4): 13.0,
      };
      expect(MarketDataService.findEarliestValidDate(history), DateTime(2023, 1, 3));
      expect(MarketDataService.findEarliestValidPrice(history), 12.5);
    });

    test('caps model portfolio periods based on asset earliestDate', () {
      final now = DateTime.now();
      final oneYearAgo = DateTime(now.year - 1, now.month, now.day).add(const Duration(days: 5));
      final model = Portfolio(
        id: 'm1',
        name: 'Model',
        isModel: true,
        createdAt: now,
        assets: [
          PortfolioAsset(
            id: 'a1',
            name: 'Fon',
            symbol: 'TCD',
            category: AssetCategory.fon,
            purchaseDate: oneYearAgo,
            purchasePrice: 10,
            quantity: 1,
            currentPrice: 15,
            targetAllocationPercent: 100,
            earliestDate: oneYearAgo,
            dailyChangePercent: 1,
            weeklyChangePercent: 2,
            monthlyChangePercent: 3,
            threeMonthlyChangePercent: 5,
            sixMonthlyChangePercent: 10,
            yearlyChangePercent: 20,
            twoYearlyChangePercent: 40,
          ),
        ],
      );
      final analysis = ModelPortfolioService.analyze(model);
      expect(analysis.periodReturns.containsKey('6A'), isTrue);
      expect(analysis.periodReturns.containsKey('1Y'), isFalse);
      expect(analysis.periodReturns.containsKey('2Y'), isFalse);
    });
  });

  group('ModelMonthlyHistoryView', () {
    testWidgets('shows gray dash when worst month is non-negative', (tester) async {
      final posMonth = ModelMonthReturn(
        monthKey: '2026-03',
        year: 2026,
        month: 3,
        monthLabel: 'Mart 2026',
        returnPercent: 2.5,
      );
      final analysis = ModelPortfolioAnalysis(
        averageMonthlyReturn: 2.5,
        bestMonth: posMonth,
        worstMonth: posMonth,
        monthlyHistory: [posMonth],
        periodReturns: const {},
        periodMissingAssets: const {},
        isAllocationComplete: true,
        totalAllocationPercent: 100,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ModelMonthlyHistoryView(analysis: analysis),
            ),
          ),
        ),
      );

      expect(find.text('En Kötü Ay'), findsOneWidget);
      expect(tester.widget<Text>(find.text('-')).style?.color, AppTheme.textMuted);
      expect(find.text('(Mart 2026)'), findsOneWidget); // Only on En İyi Ay
    });
  });
}
