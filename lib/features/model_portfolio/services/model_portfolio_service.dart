import '../../../models/portfolio.dart';
import '../../../models/portfolio_asset.dart';
import '../../../models/return_mode.dart';
import '../../../services/inflation_service.dart';
import '../models/model_portfolio_analysis.dart';

class ModelPortfolioService {
  static const List<String> _turkishMonths = [
    '',
    'Ocak',
    'Şubat',
    'Mart',
    'Nisan',
    'Mayıs',
    'Haziran',
    'Temmuz',
    'Ağustos',
    'Eylül',
    'Ekim',
    'Kasım',
    'Aralık',
  ];

  static String getMonthLabel(int year, int month) {
    final mName = (month >= 1 && month <= 12) ? _turkishMonths[month] : '$month';
    return '$mName $year';
  }

  static double nominalReturn(PortfolioAsset asset, double gross, ReturnCalculationMode mode) {
    if (mode == ReturnCalculationMode.brut || gross <= 0) return gross;
    return gross * (1 - asset.effectiveWithholdingTaxRate / 100);
  }

  static double? displayReturn(double nominal, ReturnCalculationMode mode, double? inflation) {
    if (mode != ReturnCalculationMode.reel) return nominal;
    if (inflation == null) return null;
    return InflationService.calculateRealReturnPercent(
      nominalReturnPercent: nominal,
      inflationPercent: inflation,
    );
  }

  /// Model portföyün geriye dönük getirilerini (Backtest) ve aylık analizini hesaplar
  static ModelPortfolioAnalysis analyze(Portfolio portfolio, {
    ReturnCalculationMode mode = ReturnCalculationMode.brut,
    PeriodInflationData? inflation,
  }) {
    if (portfolio.assets.isEmpty) {
      return const ModelPortfolioAnalysis(
        averageMonthlyReturn: 0.0,
      );
    }

    final assets = portfolio.assets;
    final hasExplicitTargets = assets.any((a) => a.targetAllocationPercent > 0);
    final totalPortfolioVal = portfolio.totalValue > 0
        ? portfolio.totalValue
        : portfolio.totalCost;
    final totalAllocation = portfolio.totalAllocationPercent;
    final isAllocationComplete =
        totalAllocation >= 99.0 && totalAllocation <= 100.0 + 0.001;

    if (!isAllocationComplete) {
      return ModelPortfolioAnalysis(
        averageMonthlyReturn: 0.0,
        isAllocationComplete: false,
        totalAllocationPercent: totalAllocation,
      );
    }

    // -------------------------------------------------------------
    // 1. DÖNEMSEL GETİRİLER VE VERİ SINIRI KONTROLÜ
    // -------------------------------------------------------------
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final periodConfigs = <String, int>{
      '1G': 1,
      '1H': 7,
      '1A': 30,
      '3A': 90,
      '6A': 180,
      '1Y': 365,
      '2Y': 730,
      '3Y': 1095,
      '5Y': 1825,
    };

    final Map<String, double> periodReturns = {};
    final Map<String, List<String>> periodMissingAssets = {};

    for (final entry in periodConfigs.entries) {
      final period = entry.key;
      final daysAgo = entry.value;
      final targetDate = today.subtract(Duration(days: daysAgo));

      double weightedSum = 0.0;
      double effectiveWeight = 0.0;
      final List<String> missingInPeriod = [];

      for (final asset in assets) {
        final weight = hasExplicitTargets
            ? (asset.targetAllocationPercent > 0 ? asset.targetAllocationPercent : 0.0)
            : (totalPortfolioVal > 0
                ? ((asset.currentValue > 0 ? asset.currentValue : asset.totalCost) / totalPortfolioVal) * 100
                : (100.0 / assets.length));

        final effectiveStart = _effectiveAssetStartDate(asset, today);
        // Varlığın alış/en erken verisi hedef tarihten sonra ise sınırı aşılmıştır
        if (effectiveStart != null && effectiveStart.isAfter(targetDate)) {
          missingInPeriod.add(asset.symbol.isNotEmpty ? asset.symbol : asset.name);
        }

        double assetReturn = 0.0;
        switch (period) {
          case '1G':
            assetReturn = asset.dailyChangePercent;
            break;
          case '1H':
            assetReturn = asset.weeklyChangePercent;
            break;
          case '1A':
            assetReturn = asset.monthlyChangePercent;
            break;
          case '3A':
            assetReturn = asset.threeMonthlyChangePercent;
            break;
          case '6A':
            assetReturn = asset.sixMonthlyChangePercent;
            break;
          case '1Y':
            assetReturn = asset.yearlyChangePercent;
            break;
          case '2Y':
            assetReturn = asset.twoYearlyChangePercent;
            break;
          case '3Y':
            assetReturn = asset.threeYearlyChangePercent;
            break;
          case '5Y':
            assetReturn = asset.fiveYearlyChangePercent;
            break;
        }

        weightedSum += nominalReturn(asset, assetReturn, mode) * weight;
        effectiveWeight += weight;
      }

      final ret = effectiveWeight > 0 ? (weightedSum / effectiveWeight) : 0.0;
      if (missingInPeriod.isNotEmpty) {
        // Herhangi bir varlığın bu döneme yetecek verisi yoksa bu dönem ve sonraki daha uzun dönemler gösterilmez
        break;
      }
      final adjusted = displayReturn(ret, mode, inflation?.rateForPeriod(period));
      if (adjusted != null) {
        periodReturns[period] = double.parse(adjusted.toStringAsFixed(2));
      }
    }

    // -------------------------------------------------------------
    // 2. AYLIK GETİRİ ANALİZİ VE SINIR UYARILARI
    // -------------------------------------------------------------
    // Tüm varlıkların mevcut aylarını topla
    final Set<String> allMonthKeys = {};
    for (final a in assets) {
      allMonthKeys.addAll(a.monthlyReturns.keys);
    }

    // Eğer monthlyReturns boş ise son 12 ayı oluştur
    if (allMonthKeys.isEmpty) {
      DateTime temp = DateTime(now.year, now.month);
      for (int i = 0; i < 12; i++) {
        final k = '${temp.year}-${temp.month.toString().padLeft(2, '0')}';
        allMonthKeys.add(k);
        temp = DateTime(temp.year, temp.month - 1);
      }
    }

    // Ayları yeniden eskiye sırala (örn: 2026-10, 2026-09, 2026-08...)
    final sortedMonthKeys = allMonthKeys.toList()..sort((a, b) => b.compareTo(a));

    final List<ModelMonthReturn> monthlyHistory = [];

    for (final monthKey in sortedMonthKeys) {
      final parts = monthKey.split('-');
      final year = int.tryParse(parts[0]) ?? now.year;
      final month = int.tryParse(parts.length > 1 ? parts[1] : '1') ?? 1;
      final monthStart = DateTime(year, month, 1);
      final monthLabel = getMonthLabel(year, month);

      double monthWeightedSum = 0.0;
      double monthWeight = 0.0;
      bool hasMissingAssetForMonth = false;

      for (final asset in assets) {
        final weight = hasExplicitTargets
            ? (asset.targetAllocationPercent > 0 ? asset.targetAllocationPercent : 0.0)
            : (totalPortfolioVal > 0
                ? ((asset.currentValue > 0 ? asset.currentValue : asset.totalCost) / totalPortfolioVal) * 100
                : (100.0 / assets.length));

        final hasReturnForMonth = asset.monthlyReturns.containsKey(monthKey);
        final ret = asset.monthlyReturns[monthKey] ?? 0.0;

        final effectiveStart = _effectiveAssetStartDate(asset, today);
        final isDataExceeded = (effectiveStart != null &&
                effectiveStart.isAfter(monthStart)) ||
            !hasReturnForMonth;

        if (isDataExceeded) {
          hasMissingAssetForMonth = true;
          break;
        }

        monthWeightedSum += nominalReturn(asset, ret, mode) * weight;
        monthWeight += weight;
      }

      // Herhangi bir varlığın verisi bu aya yetmiyorsa bu ay ve daha eski aylar analizden çıkarılır
      if (hasMissingAssetForMonth) {
        break;
      }

      final monthReturnVal = monthWeight > 0 ? (monthWeightedSum / monthWeight) : 0.0;
      final adjusted = displayReturn(monthReturnVal, mode, inflation?.monthlyHistory[monthKey]);
      if (adjusted == null) continue;
      monthlyHistory.add(
        ModelMonthReturn(
          monthKey: monthKey,
          monthLabel: monthLabel,
          returnPercent: double.parse(adjusted.toStringAsFixed(2)),
          year: year,
          month: month,
        ),
      );
    }

    // -------------------------------------------------------------
    // 3. İSTATİSTİKLER (Ortalama Aylık Getiri, En İyi Ay, En Kötü Ay)
    // -------------------------------------------------------------
    double avgMonthly = 0.0;
    ModelMonthReturn? bestMonth;
    ModelMonthReturn? worstMonth;

    if (monthlyHistory.isNotEmpty) {
      double totalSum = 0.0;
      for (final m in monthlyHistory) {
        totalSum += m.returnPercent;
        if (bestMonth == null || m.returnPercent > bestMonth.returnPercent) {
          bestMonth = m;
        }
        if (worstMonth == null || m.returnPercent < worstMonth.returnPercent) {
          worstMonth = m;
        }
      }
      avgMonthly = double.parse((totalSum / monthlyHistory.length).toStringAsFixed(2));
    }

    return ModelPortfolioAnalysis(
      averageMonthlyReturn: avgMonthly,
      bestMonth: bestMonth,
      worstMonth: worstMonth,
      monthlyHistory: monthlyHistory,
      periodReturns: periodReturns,
      periodMissingAssets: periodMissingAssets,
      isAllocationComplete: true,
      totalAllocationPercent: totalAllocation,
    );
  }

  static DateTime? _effectiveAssetStartDate(dynamic asset, DateTime today) {
    final DateTime? earliest = asset.earliestDate as DateTime?;
    final DateTime purchase = asset.purchaseDate as DateTime;
    final isLegacyToday = today.difference(purchase).inDays.abs() <= 2;
    if (earliest == null) {
      return isLegacyToday ? null : purchase;
    }
    if (isLegacyToday) return earliest;
    return purchase.isAfter(earliest) ? purchase : earliest;
  }
}
