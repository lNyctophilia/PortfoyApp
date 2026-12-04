import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:portfoy_app/main.dart';
import 'package:portfoy_app/models/portfolio.dart';
import 'package:portfoy_app/providers/portfolio_provider.dart';
import 'package:portfoy_app/theme/app_theme.dart';
import 'package:portfoy_app/utils/formatters.dart';

class _SummaryProvider extends PortfolioProvider {
  _SummaryProvider(this.percent, this.debt);

  final double percent;
  final double debt;

  @override
  List<Portfolio> get portfolios => [
    Portfolio(
      id: 'investment',
      name: 'Yatırım',
      createdAt: DateTime(2026),
      assets: [],
    ),
  ];

  @override
  double get grandTotalDebt => debt;

  @override
  double get grandTotalCost => 1000;

  @override
  double get displayGrandTotalValue => 2000 - debt;

  @override
  double get displayGrandTotalProfit => percent > 0 ? -300 : 300;

  @override
  double get displayGrandTotalProfitPercent => percent;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final width in [390.0, 1440.0]) {
    for (final percent in [12.5, -12.5]) {
      testWidgets(
        'wallet $width colors $percent independently and hides debt subtitle',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final provider = _SummaryProvider(percent, 300);
          addTearDown(provider.dispose);
          await tester.pumpWidget(
            ChangeNotifierProvider<PortfolioProvider>.value(
              value: provider,
              child: MaterialApp(
                theme: AppTheme.darkTheme,
                home: const PortfolioHomeScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.textContaining('Borç:'), findsNothing);
          expect(find.text(Formatters.currency(1700)), findsOneWidget);
          final percentText = tester.widget<Text>(
            find.text('(${Formatters.percent(percent)})'),
          );
          expect(
            percentText.style!.color,
            percent > 0 ? AppTheme.profit : AppTheme.loss,
          );
          final amountText = tester.widget<Text>(
            find.text(Formatters.currency(provider.displayGrandTotalProfit)),
          );
          expect(
            amountText.style!.color,
            percent > 0 ? AppTheme.loss : AppTheme.profit,
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }

  testWidgets('desktop preserves cost subtitle without debt', (tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final provider = _SummaryProvider(12.5, 0);
    addTearDown(provider.dispose);
    await tester.pumpWidget(
      ChangeNotifierProvider<PortfolioProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const PortfolioHomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Maliyet: ${Formatters.currency(1000)}'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
