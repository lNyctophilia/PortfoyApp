import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:portfoy_app/models/asset_category.dart';
import 'package:portfoy_app/models/return_mode.dart';
import 'package:portfoy_app/services/inflation_service.dart';
import 'package:portfoy_app/services/market_data_service.dart';
import 'package:portfoy_app/widgets/period_performance_badge.dart';
import 'package:portfoy_app/models/portfolio.dart';
import 'package:portfoy_app/models/portfolio_asset.dart';
import 'package:portfoy_app/providers/portfolio_provider.dart';
import 'package:portfoy_app/dialogs/add_edit_portfolio_dialog.dart';
import 'package:portfoy_app/dialogs/portfolio_detail_dialog.dart';
import 'package:portfoy_app/features/model_portfolio/models/model_portfolio_analysis.dart';
import 'package:portfoy_app/features/model_portfolio/services/model_portfolio_service.dart';
import 'package:portfoy_app/features/model_portfolio/widgets/model_monthly_history_view.dart';
import 'package:portfoy_app/features/model_portfolio/widgets/model_period_performance_row.dart';
import 'package:portfoy_app/features/model_portfolio/widgets/model_portfolio_badge.dart';
import 'package:portfoy_app/widgets/portfolio_card.dart';
import 'package:portfoy_app/dialogs/add_transaction_dialog.dart';
import 'package:portfoy_app/theme/app_theme.dart';
import 'package:portfoy_app/utils/formatters.dart';

class _DetailProvider extends PortfolioProvider {
  _DetailProvider(this.portfolio);

  final Portfolio portfolio;

  @override
  Portfolio? getPortfolioById(String id) =>
      id == portfolio.id ? portfolio : null;
}

void main() {
  group('Model Portfolio Unit & Service Tests', () {
    test('Model getirileri fon kazancına stopaj ve döneme ait TÜFE uygular', () {
      for (final title in ['HİSSE SENEDİ YOĞUN FON', 'Hisse Senedi Yoğun Fon']) {
        expect(MarketDataService.defaultWithholdingTaxRate(AssetCategory.fon, title), 0);
      }
      final fund = PortfolioAsset(
        id: 'fund', name: 'Fon', symbol: 'ABC', category: AssetCategory.fon,
        purchaseDate: DateTime(2020), purchasePrice: 1, quantity: 1,
        currentPrice: 1, targetAllocationPercent: 50, withholdingTaxRate: 15,
        monthlyChangePercent: 20, monthlyReturns: {'2024-02': 20, '2024-01': -10},
      );
      final stock = fund.copyWith(id: 'stock', category: AssetCategory.hisse,
          monthlyChangePercent: 10, monthlyReturns: {'2024-02': 10, '2024-01': 0});
      final portfolio = Portfolio(id: 'p', name: 'Model', createdAt: DateTime(2020),
          isModel: true, assets: [fund, stock]);
      const inflation = PeriodInflationData(daily: 0, weekly: 0, monthly: 10,
          threeMonthly: 0, sixMonthly: 0, yearly: 0, latestYear: 2024,
          latestMonth: 2, monthlyHistory: {'2024-02': 5, '2024-01': 2});
      ModelPortfolioAnalysis analyze(ReturnCalculationMode mode) =>
          ModelPortfolioService.analyze(portfolio, mode: mode, inflation: inflation);

      expect(analyze(ReturnCalculationMode.brut).periodReturns['1A'], 15);
      final net = analyze(ReturnCalculationMode.net);
      expect(net.periodReturns['1A'], 13.5);
      expect(net.monthlyHistory.last.returnPercent, -5);
      final real = analyze(ReturnCalculationMode.reel);
      expect(real.periodReturns['1A'], 3.18);
      expect(real.bestMonth!.returnPercent, 8.10);
      expect(real.worstMonth!.returnPercent, -6.86);
      expect(real.averageMonthlyReturn, 0.62);
      expect(real.periodReturns.containsKey('2Y'), isFalse);
      expect(ModelPortfolioService.analyze(portfolio, mode: ReturnCalculationMode.reel)
          .periodReturns, isEmpty);
      expect(PeriodPerformanceRow.fromModelAsset(fund, mode: ReturnCalculationMode.reel,
          periodInflation: inflation).monthlyPercent, 6.36);
    });

    test('Portfolio serialization and deserialization retains isModel flag and allocations', () {
      final asset = PortfolioAsset(
        id: 'a1',
        name: 'Türk Hava Yolları',
        symbol: 'THYAO',
        category: AssetCategory.hisse,
        purchaseDate: DateTime(2024, 1, 1),
        purchasePrice: 250.0,
        quantity: 10,
        currentPrice: 300.0,
        dailyChangePercent: 2.5,
        weeklyChangePercent: 5.0,
        monthlyChangePercent: 12.0,
        yearlyChangePercent: 65.0,
        twoYearlyChangePercent: 120.0,
        threeYearlyChangePercent: 250.0,
        fiveYearlyChangePercent: 600.0,
        earliestDate: DateTime(2022, 1, 1),
        targetAllocationPercent: 40.0,
        monthlyReturns: {'2026-10': 4.5, '2026-09': -2.0},
      );

      final p = Portfolio(
        id: 'port_model_1',
        name: 'BIST Temettü & Büyüme',
        description: 'Örnek model portföy',
        createdAt: DateTime(2026, 1, 1),
        assets: [asset],
        isModel: true,
      );

      final json = p.toJson();
      expect(json['isModel'], true);

      final decoded = Portfolio.fromJson(json);
      expect(decoded.isModel, true);
      expect(decoded.totalAllocationPercent, 40.0);
      expect(decoded.assets.first.targetAllocationPercent, 40.0);
      expect(decoded.assets.first.twoYearlyChangePercent, 120.0);
      expect(decoded.assets.first.fiveYearlyChangePercent, 600.0);
      expect(decoded.assets.first.monthlyReturns['2026-10'], 4.5);
    });

    test('Model portfolio calculates category and asset allocations from target percentages', () {
      final p = Portfolio(
        id: 'model_p',
        name: 'Dengeli Model',
        createdAt: DateTime(2026, 1, 1),
        isModel: true,
        assets: [
          PortfolioAsset(
            id: 'a1',
            name: 'THYAO',
            symbol: 'THYAO',
            category: AssetCategory.hisse,
            purchaseDate: DateTime(2025, 1, 1),
            purchasePrice: 100,
            quantity: 1,
            currentPrice: 100,
            targetAllocationPercent: 50.0,
          ),
          PortfolioAsset(
            id: 'a2',
            name: 'Gram Altın',
            symbol: 'ALTIN',
            category: AssetCategory.emtia,
            purchaseDate: DateTime(2025, 1, 1),
            purchasePrice: 100,
            quantity: 1,
            currentPrice: 100,
            targetAllocationPercent: 30.0,
          ),
          PortfolioAsset(
            id: 'a3',
            name: 'Kuveyt Türk Fonu',
            symbol: 'KUT',
            category: AssetCategory.fon,
            purchaseDate: DateTime(2025, 1, 1),
            purchasePrice: 100,
            quantity: 1,
            currentPrice: 100,
            targetAllocationPercent: 20.0,
          ),
        ],
      );

      expect(p.totalAllocationPercent, 100.0);
      final catPcts = p.categoryPercentages;
      expect(catPcts[AssetCategory.hisse], 50.0);
      expect(catPcts[AssetCategory.emtia], 30.0);
      expect(catPcts[AssetCategory.fon], 20.0);

      final allocations = p.assetAllocations;
      expect(allocations.first.symbol, 'THYAO');
      expect(allocations.first.percentage, 50.0);
    });

    test('ModelPortfolioService calculates 1G-5Y returns and tracks historical limit warning correctly', () {
      final now = DateTime.now();

      // Varlık 1: 10 ay önce halka arz olmuş (earliestDate: 10 ay önce)
      final assetRecent = PortfolioAsset(
        id: 'recent_ipo',
        name: 'Yeni Halka Arz',
        symbol: 'YENI',
        category: AssetCategory.hisse,
        purchaseDate: now.subtract(const Duration(days: 300)),
        purchasePrice: 50,
        quantity: 1,
        currentPrice: 75,
        dailyChangePercent: 2.0,
        weeklyChangePercent: 4.0,
        monthlyChangePercent: 8.0,
        yearlyChangePercent: 0.0,
        earliestDate: now.subtract(const Duration(days: 300)),
        targetAllocationPercent: 50.0,
        monthlyReturns: {
          '2026-10': 5.0,
          '2026-09': 3.0,
        },
      );

      // Varlık 2: 5 yıllık geçmişi var
      final assetOld = PortfolioAsset(
        id: 'old_stock',
        name: 'Köklü Şirket',
        symbol: 'KOKLU',
        category: AssetCategory.hisse,
        purchaseDate: now.subtract(const Duration(days: 1800)),
        purchasePrice: 10,
        quantity: 1,
        currentPrice: 100,
        dailyChangePercent: 4.0,
        weeklyChangePercent: 6.0,
        monthlyChangePercent: 10.0,
        yearlyChangePercent: 80.0,
        twoYearlyChangePercent: 150.0,
        threeYearlyChangePercent: 300.0,
        fiveYearlyChangePercent: 700.0,
        earliestDate: now.subtract(const Duration(days: 2000)),
        targetAllocationPercent: 50.0,
        monthlyReturns: {
          '2026-10': 10.0,
          '2026-09': 6.0,
          '2026-08': 4.0,
          '2026-07': -2.0,
          '2026-06': 8.0,
        },
      );

      final p = Portfolio(
        id: 'model_backtest',
        name: 'Test Model',
        createdAt: now,
        isModel: true,
        assets: [assetRecent, assetOld],
      );

      final analysis = ModelPortfolioService.analyze(p);

      // Günlük: (%2 * 0.5) + (%4 * 0.5) = %3.0
      expect(analysis.periodReturns['1G'], 3.0);
      // Haftalık: (%4 * 0.5) + (%6 * 0.5) = %5.0
      expect(analysis.periodReturns['1H'], 5.0);
      // 1 Yıl hedefinde YENI hissesinin verisi 300 günlük olduğu için 1Y ve sonrası (2Y, 3Y, 5Y) görünmemeli
      expect(analysis.periodReturns.containsKey('1Y'), isFalse);
      expect(analysis.periodReturns.containsKey('2Y'), isFalse);
      expect(analysis.periodReturns.containsKey('3Y'), isFalse);
      expect(analysis.periodReturns.containsKey('5Y'), isFalse);

      // Aylık analiz kontrolleri: yalnızca her iki varlığın da verisi olan aylar (2026-10, 2026-09) olmalı
      expect(analysis.monthlyHistory.length, 2);
      // Ekim 2026: (5*0.5 + 10*0.5) = 7.5%
      final oct = analysis.monthlyHistory.firstWhere((m) => m.monthKey == '2026-10');
      expect(oct.returnPercent, 7.5);
      expect(analysis.monthlyHistory.any((m) => m.monthKey == '2026-08'), isFalse);
      expect(analysis.monthlyHistory.any((m) => m.monthKey == '2026-07'), isFalse);
      expect(analysis.monthlyHistory.any((m) => m.monthKey == '2026-06'), isFalse);
    });

    test('ModelPortfolioService requires at least 99% allocation and allows 99-100%', () {
      final now = DateTime.now();
      final incomplete = Portfolio(
        id: 'model_incomplete',
        name: 'Eksik Model',
        createdAt: now,
        isModel: true,
        assets: [
          PortfolioAsset(
            id: 'a1',
            name: 'Varlık 1',
            symbol: 'V1',
            category: AssetCategory.hisse,
            purchaseDate: now,
            purchasePrice: 100,
            quantity: 98,
            currentPrice: 100,
            yearlyChangePercent: 20,
            targetAllocationPercent: 98.0,
            monthlyReturns: {'2026-10': 5.0},
          ),
        ],
      );
      final incompleteAnalysis = ModelPortfolioService.analyze(incomplete);
      expect(incompleteAnalysis.isAllocationComplete, isFalse);
      expect(incompleteAnalysis.periodReturns, isEmpty);
      expect(incompleteAnalysis.monthlyHistory, isEmpty);

      final nearFull = Portfolio(
        id: 'model_999',
        name: 'Üçlü Model',
        createdAt: now,
        isModel: true,
        assets: [
          for (int i = 0; i < 3; i++)
            PortfolioAsset(
              id: 'a$i',
              name: 'Varlık $i',
              symbol: 'V$i',
              category: AssetCategory.hisse,
              purchaseDate: now,
              purchasePrice: 100,
              quantity: 33.3,
              currentPrice: 100,
              yearlyChangePercent: 30,
              targetAllocationPercent: 33.3,
              earliestDate: now.subtract(const Duration(days: 400)),
              monthlyReturns: {'2026-10': 4.0},
            ),
        ],
      );
      final nearFullAnalysis = ModelPortfolioService.analyze(nearFull);
      expect(nearFullAnalysis.isAllocationComplete, isTrue);
      expect(nearFullAnalysis.periodReturns['1Y'], 30.0);
      expect(nearFullAnalysis.monthlyHistory.length, 1);

      // İstatistikler: bestMonth, worstMonth, averageMonthlyReturn
      expect(nearFullAnalysis.bestMonth != null, isTrue);
      expect(nearFullAnalysis.worstMonth != null, isTrue);
    });
  });

  group('Model Portfolio Widget Tests', () {
    for (final worstReturn in [-2.0, 0.0, 2.0]) {
      testWidgets('top summary displays worst month for $worstReturn', (
        tester,
      ) async {
        final portfolio = Portfolio(
          id: 'model',
          name: 'Model',
          isModel: true,
          createdAt: DateTime(2025),
          assets: [
            PortfolioAsset(
              id: 'a',
              name: 'Fon',
              symbol: 'KUT',
              iconUrl: 'assets/icons/kuveyt_turk.svg',
              category: AssetCategory.fon,
              purchaseDate: DateTime(2025),
              purchasePrice: 10,
              quantity: 1,
              currentPrice: 10,
              targetAllocationPercent: 100,
              earliestDate: DateTime(2025),
              monthlyReturns: {'2026-02': 5, '2026-01': worstReturn},
            ),
          ],
        );
        await tester.pumpWidget(
          ChangeNotifierProvider<PortfolioProvider>(
            create: (_) => _DetailProvider(portfolio),
            child: MaterialApp(
              home: PortfolioDetailDialog(
                portfolioId: portfolio.id,
                isFullScreen: true,
              ),
            ),
          ),
        );
        final box = find
            .ancestor(of: find.text('En Kötü Ay'), matching: find.byType(Column))
            .first;
        final values = tester
            .widgetList<Text>(
              find.descendant(of: box, matching: find.byType(Text)),
            )
            .toList();
        expect(values.map((text) => text.data), [
          'En Kötü Ay',
          if (worstReturn < 0) ...[
            Formatters.percent(worstReturn),
            ModelPortfolioService.getMonthLabel(2026, 1),
          ] else
            '-',
        ]);
        if (worstReturn >= 0) {
          expect(values.last.style?.color, AppTheme.textMuted);
        }
      });
    }

    testWidgets('AddEditPortfolioDialog offers Canlı Portföy and Model Portföy selection',
        (WidgetTester tester) async {
      bool? savedModelType;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddEditPortfolioDialog(
              onSave: (name, desc, [isModel]) {
                savedModelType = isModel;
              },
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Canlı Portföy'), findsOneWidget);
      expect(find.text('Model Portföy'), findsOneWidget);

      // Model Portföy seçeneğine tıkla
      await tester.tap(find.text('Model Portföy'));
      await tester.pump();

      // Portföy İsmi gir
      await tester.enterText(find.byType(TextFormField).first, 'Benim Modelim');
      await tester.pump();

      // Kaydet butonuna tıkla
      await tester.tap(find.text('Portföyü Oluştur'));
      await tester.pump();

      expect(savedModelType, isTrue);
    });

    testWidgets('PortfolioCard displays ModelPortfolioBadge when isModel is true',
        (WidgetTester tester) async {
      final modelPortfolio = Portfolio(
        id: 'test_model_card',
        name: 'Model Portföyüm',
        createdAt: DateTime.now(),
        isModel: true,
        assets: [
          PortfolioAsset(
            id: 'm1',
            name: 'Aselsan',
            symbol: 'ASELS',
            category: AssetCategory.hisse,
            purchaseDate: DateTime.now(),
            purchasePrice: 60,
            quantity: 1,
            currentPrice: 75,
            yearlyChangePercent: 45.0,
            targetAllocationPercent: 100.0,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ChangeNotifierProvider<PortfolioProvider>(
              create: (_) => PortfolioProvider(),
              child: PortfolioCard(
                portfolio: modelPortfolio,
                onTap: () {},
                onEdit: () {},
                onDelete: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(ModelPortfolioBadge), findsOneWidget);
      expect(find.text('Model'), findsOneWidget);
      expect(find.text('1 Yıllık Getiri'), findsOneWidget);
      expect(find.byType(ModelPeriodPerformanceRow), findsOneWidget);
    });

    testWidgets('ModelMonthlyHistoryView displays warning exclamation and tooltip for exceeded assets',
        (WidgetTester tester) async {
      final analysis = ModelPortfolioAnalysis(
        averageMonthlyReturn: 4.2,
        bestMonth: const ModelMonthReturn(
          monthKey: '2026-10',
          monthLabel: 'Ekim 2026',
          returnPercent: 12.5,
          year: 2026,
          month: 10,
        ),
        worstMonth: const ModelMonthReturn(
          monthKey: '2026-08',
          monthLabel: 'Ağustos 2026',
          returnPercent: -3.4,
          year: 2026,
          month: 8,
        ),
        monthlyHistory: const [
          ModelMonthReturn(
            monthKey: '2026-10',
            monthLabel: 'Ekim 2026',
            returnPercent: 12.5,
            year: 2026,
            month: 10,
          ),
          ModelMonthReturn(
            monthKey: '2026-09',
            monthLabel: 'Eylül 2026',
            returnPercent: 3.5,
            warnedAssetNames: ['THYAO'],
            year: 2026,
            month: 9,
          ),
          ModelMonthReturn(
            monthKey: '2026-08',
            monthLabel: 'Ağustos 2026',
            returnPercent: -3.4,
            year: 2026,
            month: 8,
          ),
        ],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ModelMonthlyHistoryView(
                analysis: analysis,
                isMobile: false,
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Ekim 2026'), findsOneWidget);
      expect(find.text('Eylül 2026'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
      expect(find.text('THYAO'), findsOneWidget);

      // Tooltip içeriği kontrolü
      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(
        tooltip.message,
        'Bu varlığın son verisi geçildi: THYAO için bu tarihten öncesi veri bulunmuyor.',
      );
    });

    testWidgets('AddTransactionDialog for model portfolio renders percentage input instead of Adet and hides Satış tab',
        (WidgetTester tester) async {
      final modelPortfolio = Portfolio(
        id: 'test_model_tx',
        name: 'Model Portföy',
        createdAt: DateTime.now(),
        isModel: true,
        assets: const [],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AddTransactionDialog(
              portfolio: modelPortfolio,
              onSave: (_, __) {},
            ),
          ),
        ),
      );
      await tester.pump();

      // "Satış" tab is NOT present
      expect(find.text('Satış'), findsNothing);
      // Title is "Varlık Ekle"
      expect(find.text('Varlık Ekle'), findsOneWidget);
      // Yüzdelik Pay (%) is present, Adet is absent, Güncel Fiyat is removed, Alış Tarihi is present
      expect(find.text('Yüzdelik Pay (%)'), findsOneWidget);
      expect(find.text('Adet'), findsNothing);
      expect(find.text('Güncel Fiyat'), findsNothing);
      expect(find.text('Alış Tarihi'), findsOneWidget);
      expect(find.text('Model Portföy Payı'), findsOneWidget);
      // Action button is "Varlığı Ekle"
      expect(find.text('Varlığı Ekle'), findsOneWidget);
    });
  });
}
