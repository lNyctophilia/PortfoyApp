import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/portfolio.dart';
import '../models/portfolio_asset.dart';
import '../models/portfolio_transaction.dart';
import '../providers/portfolio_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/asset_item_tile.dart';
import '../widgets/asset_logo.dart';
import '../widgets/category_distribution_bar.dart';
import '../models/return_mode.dart';
import '../widgets/period_performance_badge.dart';
import '../core/navigation/adaptive_navigation.dart';
import 'add_transaction_dialog.dart';
import 'widgets/transaction_sort_bar.dart';
import '../features/model_portfolio/services/model_portfolio_service.dart';
import '../features/model_portfolio/widgets/model_monthly_history_view.dart';
import '../features/model_portfolio/widgets/model_period_performance_row.dart';
import '../features/model_portfolio/widgets/model_portfolio_badge.dart';
import '../features/debt_portfolio/widgets/debt_detail_view.dart';

class PortfolioDetailDialog extends StatefulWidget {
  final String portfolioId;
  final bool isFullScreen;

  const PortfolioDetailDialog({
    super.key,
    required this.portfolioId,
    this.isFullScreen = false,
  });

  @override
  State<PortfolioDetailDialog> createState() => _PortfolioDetailDialogState();
}

class _PortfolioDetailDialogState extends State<PortfolioDetailDialog> {
  int _selectedTab = 0; // 0: Varlıklar, 1: İşlem Geçmişi
  String _search = '';
  TransactionSortCriterion _txSortCriterion = TransactionSortCriterion.date;
  bool _txSortAscending = false;
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PortfolioProvider>();
    final portfolio = provider.getPortfolioById(widget.portfolioId);
    if (portfolio == null) {
      if (widget.isFullScreen) {
        return Scaffold(
          backgroundColor: AppTheme.background,
          appBar: AppBar(
            title: const Text('Portföy bulunamadı'),
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Geri Dön'),
            ),
          ),
        );
      }
      return Dialog(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Portföy bulunamadı'),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Kapat'),
              ),
            ],
          ),
        ),
      );
    }
    final filteredAssets = portfolio.assets.where((a) {
      final matchesSearch =
          _search.isEmpty ||
          a.name.toLowerCase().contains(_search.toLowerCase()) ||
          a.symbol.toLowerCase().contains(_search.toLowerCase());
      return matchesSearch;
    }).toList();
    final mode = provider.returnMode;
    final inflationRates = provider.assetInflationRates;
    final displayValue = portfolio.valueForMode(mode);
    final displayProfit = portfolio.profitForMode(mode, inflationRates);
    final displayProfitPercent = portfolio.profitPercentForMode(
      mode,
      inflationRates,
    );
    final showNetValues = provider.deductWithholdingTax;
    final isProfit = displayProfit >= 0;
    final profitColor = isProfit ? AppTheme.profit : AppTheme.loss;
    final size = MediaQuery.sizeOf(context);
    final isMobile = size.width < 720;
    final dialogWidth = isMobile
        ? size.width * 0.96
        : (size.width * 0.94).clamp(650.0, 1100.0);
    final dialogHeight = isMobile
        ? size.height * 0.95
        : (size.height * 0.90).clamp(520.0, 880.0);
    if (portfolio.isDebt) {
      final content = SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: DebtDetailView(
          portfolio: portfolio,
          provider: provider,
          isMobile: isMobile,
        ),
      );
      if (widget.isFullScreen) {
        return Scaffold(
          backgroundColor: AppTheme.background,
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.of(context).pop(),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(portfolio.name, overflow: TextOverflow.ellipsis),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Text(
                    'Borç Takip',
                    style: TextStyle(
                      color: AppColors.danger,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          body: SafeArea(child: content),
        );
      }
      return Dialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: isMobile ? 8 : 20,
          vertical: isMobile ? 8 : 16,
        ),
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        portfolio.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const Text(
                      'Borç Takip',
                      style: TextStyle(
                        color: AppColors.danger,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppTheme.borderSubtle),
              Expanded(child: content),
            ],
          ),
        ),
      );
    }
    if (widget.isFullScreen) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      portfolio.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (portfolio.isModel) ...[
                    const SizedBox(width: 6),
                    const ModelPortfolioBadge(compact: true),
                  ],
                ],
              ),
              if (portfolio.description.isNotEmpty)
                Text(
                  portfolio.description,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textMuted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        body: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => provider.refreshPortfolioPrices(portfolio.id),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: _buildDetailContent(
                    context,
                    portfolio,
                    provider,
                    filteredAssets,
                    mode,
                    inflationRates,
                    displayValue,
                    displayProfit,
                    displayProfitPercent,
                    showNetValues,
                    isProfit,
                    profitColor,
                    true,
                    availableHeight: constraints.maxHeight,
                  ),
                );
              },
            ),
          ),
        ),
      );
    }

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 8 : 20,
        vertical: isMobile ? 8 : 16,
      ),
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildDesktopHeader(context, portfolio, provider, isMobile),
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  left: isMobile ? 14 : 24,
                  right: 8,
                  bottom: isMobile ? 14 : 20,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    return SingleChildScrollView(
                      padding: EdgeInsets.only(right: isMobile ? 8 : 16),
                      child: _buildDetailContent(
                        context,
                        portfolio,
                        provider,
                        filteredAssets,
                        mode,
                        inflationRates,
                        displayValue,
                        displayProfit,
                        displayProfitPercent,
                        showNetValues,
                        isProfit,
                        profitColor,
                        isMobile,
                        availableHeight: constraints.maxHeight,
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopHeader(
    BuildContext context,
    Portfolio portfolio,
    PortfolioProvider provider,
    bool isMobile,
  ) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 14 : 24,
        isMobile ? 14 : 24,
        isMobile ? 14 : 24,
        14,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: EdgeInsets.all(isMobile ? 8 : 12),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.account_balance_wallet_rounded,
              color: AppTheme.primaryLight,
              size: isMobile ? 22 : 26,
            ),
          ),
          SizedBox(width: isMobile ? 10 : 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        portfolio.name,
                        style: TextStyle(
                          fontSize: isMobile ? 18 : 22,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (portfolio.isModel) ...[
                      const SizedBox(width: 8),
                      const ModelPortfolioBadge(compact: false),
                    ],
                  ],
                ),
                if (portfolio.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    portfolio.description,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textMuted,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded, size: 22),
            onPressed: () => Navigator.of(context).pop(),
            color: AppTheme.textMuted,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailContent(
    BuildContext context,
    Portfolio portfolio,
    PortfolioProvider provider,
    List<PortfolioAsset> filteredAssets,
    ReturnCalculationMode mode,
    dynamic inflationRates,
    double displayValue,
    double displayProfit,
    double displayProfitPercent,
    bool showNetValues,
    bool isProfit,
    Color profitColor,
    bool isMobile, {
    double availableHeight = 500,
  }) {
    if (portfolio.isModel) {
      return _buildModelDetailContent(
        context,
        portfolio,
        provider,
        filteredAssets,
        isMobile,
        availableHeight: availableHeight,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ÖZET KARTLARI (DEÄER, KAZANÇ, TARİHSEL VERİLER)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Builder(
                builder: (context) {
                  final metricValueWidget = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Portföy Değeri',
                        style: TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          Formatters.currency(displayValue),
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Maliyet: ${Formatters.currency(portfolio.totalCost)}',
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  );

                  final metricProfitWidget = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Açık Kâr / Zarar',
                        style: TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              Formatters.currency(displayProfit),
                              style: TextStyle(
                                color: profitColor,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '(${Formatters.percent(displayProfitPercent)})',
                              style: TextStyle(
                                color: profitColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  final effectiveRealized =
                      (portfolio.realizedWithholdingTax > 0 && showNetValues)
                      ? portfolio.netRealizedProfit
                      : portfolio.realizedProfit;
                  final metricRealizedWidget = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Gerçekleşen Kâr / Zarar',
                        style: TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              effectiveRealized >= 0
                                  ? Icons.check_circle_outline_rounded
                                  : Icons.highlight_off_rounded,
                              color: effectiveRealized >= 0
                                  ? AppTheme.profit
                                  : AppTheme.loss,
                              size: 18,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              Formatters.currency(effectiveRealized),
                              style: TextStyle(
                                color: effectiveRealized >= 0
                                    ? AppTheme.profit
                                    : AppTheme.loss,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );

                  if (isMobile) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        metricValueWidget,
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Divider(
                            color: AppTheme.borderSubtle,
                            height: 1,
                          ),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: metricProfitWidget),
                            Container(
                              width: 1,
                              height: 44,
                              color: AppTheme.borderSubtle,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                            ),
                            Expanded(child: metricRealizedWidget),
                          ],
                        ),
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(child: metricValueWidget),
                      Container(
                        width: 1,
                        height: 44,
                        color: AppTheme.borderSubtle,
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      Expanded(child: metricProfitWidget),
                      Container(
                        width: 1,
                        height: 44,
                        color: AppTheme.borderSubtle,
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      Expanded(child: metricRealizedWidget),
                    ],
                  );
                },
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(color: AppTheme.borderSubtle, height: 1),
              ),
              // Tarihsel Dönem Performansı
              PeriodPerformanceRow.fromPortfolio(
                portfolio,
                compact: false,
                mode: provider.returnMode,
                periodInflation: provider.periodInflation,
                assetInflationRates: provider.assetInflationRates,
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(color: AppTheme.borderSubtle, height: 1),
              ),
              // Kategori Dağılım Çubuğu ve Yüzdeler
              Row(
                children: [
                  const Icon(
                    Icons.pie_chart_outline_rounded,
                    size: 16,
                    color: AppTheme.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    'Varlık Dağılımı',
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              CategoryDistributionBar(portfolio: portfolio, showAmounts: true),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // SEKME SEÇİCİ VE İŞLEM BUTONLARI
        if (isMobile) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.borderSubtle),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildTabButton(
                    index: 0,
                    icon: Icons.inventory_2_outlined,
                    label: 'Varlıklar (${portfolio.assets.length})',
                    compact: true,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildTabButton(
                    index: 1,
                    icon: Icons.history_rounded,
                    label: 'İşlem Geçmişi',
                    compact: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.profit.withValues(alpha: 0.15),
                foregroundColor: AppTheme.profit,
                side: const BorderSide(color: AppTheme.profit),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              onPressed: () {
                AdaptiveNavigation.openAddTransaction(
                  context,
                  portfolio: portfolio,
                );
              },
              icon: const Icon(Icons.swap_horiz_rounded, size: 18),
              label: const Text(
                'Alış / Satış Yap',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ] else ...[
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceLight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderSubtle),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildTabButton(
                      index: 0,
                      icon: Icons.inventory_2_outlined,
                      label: 'Varlıklar (${portfolio.assets.length})',
                    ),
                    const SizedBox(width: 4),
                    _buildTabButton(
                      index: 1,
                      icon: Icons.history_rounded,
                      label: 'İşlem Geçmişi',
                    ),
                  ],
                ),
              ),
              if (_selectedTab == 1 && portfolio.transactions.isNotEmpty) ...[
                const SizedBox(width: 14),
                TransactionSortBar(
                  selectedCriterion: _txSortCriterion,
                  isAscending: _txSortAscending,
                  onCriterionChanged: (criterion) =>
                      setState(() => _txSortCriterion = criterion),
                  onToggleDirection: () =>
                      setState(() => _txSortAscending = !_txSortAscending),
                  isMobile: false,
                ),
              ],
              const Spacer(),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.profit.withValues(alpha: 0.15),
                  foregroundColor: AppTheme.profit,
                  side: const BorderSide(color: AppTheme.profit),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onPressed: () {
                  AdaptiveNavigation.openAddTransaction(
                    context,
                    portfolio: portfolio,
                  );
                },
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text(
                  'Alış / Satış',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        // SEÇİLEN SEKMENİN İÇERİĞİ
        _selectedTab == 0
            ? _buildAssetsTab(
                portfolio,
                filteredAssets,
                provider,
                isMobile,
                availableHeight: availableHeight,
              )
            : _buildTransactionsTab(
                portfolio,
                provider,
                isMobile,
                availableHeight: availableHeight,
              ),
      ],
    );
  }

  Widget _buildTabButton({
    required int index,
    required IconData icon,
    required String label,
    bool compact = false,
  }) {
    final isSelected = _selectedTab == index;
    return InkWell(
      onTap: () => setState(() => _selectedTab = index),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 14,
          vertical: 8,
        ),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.primary.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: isSelected ? Border.all(color: AppTheme.primary) : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected
                  ? AppTheme.primaryLight
                  : AppTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? AppTheme.primaryLight
                      : AppTheme.textSecondary,
                  fontSize: compact ? 12 : 13,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAssetsTab(
    Portfolio portfolio,
    List<PortfolioAsset> filteredAssets,
    PortfolioProvider provider,
    bool isMobile, {
    double availableHeight = 500,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: SizedBox(
            height: 40,
            child: TextField(
              onChanged: (v) => setState(() => _search = v),
              decoration: InputDecoration(
                hintText: 'Varlık ara...',
                prefixIcon: const Icon(Icons.search, size: 18),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                suffixIcon: _search.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 16),
                        onPressed: () => setState(() => _search = ''),
                      )
                    : null,
              ),
            ),
          ),
        ),
        // Varlık Listesi
        if (filteredAssets.isEmpty)
          Container(
            constraints: BoxConstraints(
              minHeight: (availableHeight - 380).clamp(220.0, 800.0),
            ),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.folder_open_rounded,
                    size: 48,
                    color: AppTheme.textMuted.withValues(alpha: 0.5),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    portfolio.assets.isEmpty
                        ? 'Bu portföyde henüz varlık yok'
                        : 'Aramaya uygun varlık bulunamadı',
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 14,
                    ),
                  ),
                  if (portfolio.assets.isEmpty) ...[
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: () {
                        showDialog(
                          context: context,
                          builder: (_) => AddTransactionDialog(
                            portfolio: portfolio,
                            onSave: (tx, updateHoldings) {
                              provider.addTransaction(
                                portfolio.id,
                                tx,
                                updateHoldings: updateHoldings,
                              );
                            },
                          ),
                        );
                      },
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('İlk Alışı Yap'),
                    ),
                  ],
                ],
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredAssets.length,
            itemBuilder: (context, index) {
              final asset = filteredAssets[index];
              return AssetItemTile(
                asset: asset,
                onStatus: () {
                  AdaptiveNavigation.openAssetStatus(
                    context,
                    portfolio: portfolio,
                    asset: asset,
                  );
                },
                onDelete: () {
                  _confirmDeleteAsset(context, provider, portfolio.id, asset);
                },
              );
            },
          ),
      ],
    );
  }

  Widget _buildTransactionsTab(
    Portfolio portfolio,
    PortfolioProvider provider,
    bool isMobile, {
    double availableHeight = 500,
  }) {
    if (portfolio.transactions.isEmpty) {
      return Container(
        constraints: BoxConstraints(
          minHeight: (availableHeight - 340).clamp(220.0, 800.0),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 52,
                color: AppTheme.textMuted.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 12),
              const Text(
                'Bu portföyde henüz işlem kaydı yok',
                style: TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }
    final sortedTransactions = sortPortfolioTransactions(
      portfolio.transactions,
      _txSortCriterion,
      _txSortAscending,
      showNetValues: provider.deductWithholdingTax,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isMobile)
          TransactionSortBar(
            selectedCriterion: _txSortCriterion,
            isAscending: _txSortAscending,
            onCriterionChanged: (criterion) =>
                setState(() => _txSortCriterion = criterion),
            onToggleDirection: () =>
                setState(() => _txSortAscending = !_txSortAscending),
            isMobile: true,
          ),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: sortedTransactions.length,
          itemBuilder: (context, index) {
            final tx = sortedTransactions[index];
            final isLatestForAsset =
                portfolio.transactions
                    .firstWhere(
                      (t) => t.symbol.toUpperCase() == tx.symbol.toUpperCase(),
                    )
                    .id ==
                tx.id;
            final isSatis = tx.type == TransactionType.satis;
            final typeColor = isSatis ? AppTheme.loss : AppTheme.profit;

            final typeBadge = Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: typeColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: typeColor.withValues(alpha: 0.4)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSatis
                        ? Icons.sell_rounded
                        : Icons.add_shopping_cart_rounded,
                    size: 13,
                    color: typeColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    tx.type.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: typeColor,
                    ),
                  ),
                ],
              ),
            );

            Widget buildTxMetricCol(
              String label,
              String value, {
              double? width,
              Color? valueColor,
              CrossAxisAlignment crossAlignment = CrossAxisAlignment.start,
            }) {
              final content = Column(
                crossAxisAlignment: crossAlignment,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textMuted.withValues(alpha: 0.75),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: valueColor ?? AppTheme.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              );
              if (width != null) {
                return SizedBox(width: width, child: content);
              }
              return content;
            }

            Widget buildTxDivider() {
              return Container(
                height: 24,
                width: 1,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                color: AppTheme.borderSubtle.withValues(alpha: 0.6),
              );
            }

            double? displayProfit;
            double? displayPercent;
            Color? profitColor;
            final showNetValues = context
                .watch<PortfolioProvider>()
                .deductWithholdingTax;
            final hasStopaj = tx.withholdingTax > 0;
            final displayTotalAmount = (isSatis && hasStopaj && showNetValues)
                ? tx.netTotalAmount
                : tx.totalAmount;
            if (isSatis) {
              displayProfit = (hasStopaj && showNetValues)
                  ? tx.netRealizedProfit
                  : tx.realizedProfit;
              displayPercent = (hasStopaj && showNetValues)
                  ? tx.netProfitPercent
                  : tx.profitPercent;
              final isProfitVal = displayProfit >= 0;
              profitColor = isProfitVal ? AppTheme.profit : AppTheme.loss;
            }

            Widget? kzPill;
            if (isSatis && displayProfit != null && displayPercent != null) {
              kzPill = Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2.5,
                ),
                decoration: BoxDecoration(
                  color: (displayProfit >= 0)
                      ? AppTheme.profitBg
                      : AppTheme.lossBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${Formatters.currency(displayProfit)} (${Formatters.percent(displayPercent)})',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: profitColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }

            if (isMobile) {
              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceLight,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        typeBadge,
                        const SizedBox(width: 8),
                        if (kzPill != null) ...[
                          Flexible(
                            fit: FlexFit.loose,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    text: '${tx.symbol} ',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: '• ${Formatters.date(tx.date)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.normal,
                                          color: AppTheme.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  tx.name,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: kzPill,
                                ),
                              ),
                            ),
                          ),
                        ] else ...[
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text.rich(
                                  TextSpan(
                                    text: '${tx.symbol} ',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textPrimary,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: '• ${Formatters.date(tx.date)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.normal,
                                          color: AppTheme.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  tx.name,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(width: 4),
                        SizedBox(
                          width: 32,
                          height: 32,
                          child: isLatestForAsset
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.undo_rounded,
                                    size: 18,
                                  ),
                                  tooltip: 'Geri Al',
                                  color: AppTheme.warning,
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: () => _confirmUndoTransaction(
                                    context,
                                    provider,
                                    portfolio.id,
                                    tx,
                                  ),
                                )
                              : const SizedBox(),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: Divider(color: AppTheme.borderSubtle, height: 1),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: buildTxMetricCol(
                            'Fiyat',
                            '${Formatters.formatPrice(tx.price)} ₺',
                          ),
                        ),
                        buildTxDivider(),
                        Expanded(
                          child: buildTxMetricCol(
                            'Adet',
                            tx.quantity.toStringAsFixed(
                              tx.quantity.truncateToDouble() == tx.quantity
                                  ? 0
                                  : 2,
                            ),
                          ),
                        ),
                        buildTxDivider(),
                        Expanded(
                          child: buildTxMetricCol(
                            'Tutar',
                            Formatters.currency(displayTotalAmount),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }

            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderSubtle),
              ),
              child: Row(
                children: [
                  typeBadge,
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              tx.symbol,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '•  ${Formatters.date(tx.date)}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tx.name,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  // Sabit Sütunlar: Fiyat | Adet | Tutar
                  buildTxMetricCol(
                    'Fiyat',
                    '${Formatters.formatPrice(tx.price)} ₺',
                    width: 95,
                    crossAlignment: CrossAxisAlignment.end,
                  ),
                  buildTxDivider(),
                  buildTxMetricCol(
                    'Adet',
                    tx.quantity.toStringAsFixed(
                      tx.quantity.truncateToDouble() == tx.quantity ? 0 : 2,
                    ),
                    width: 80,
                    crossAlignment: CrossAxisAlignment.end,
                  ),
                  buildTxDivider(),
                  buildTxMetricCol(
                    'Tutar',
                    Formatters.currency(displayTotalAmount),
                    width: 105,
                    crossAlignment: CrossAxisAlignment.end,
                  ),
                  // 4. Sütun: Kâr / Zarar (Satış işlemlerinde K/Z kutucuğu, Alış işlemlerinde boşluk)
                  if (isSatis && kzPill != null) ...[
                    buildTxDivider(),
                    SizedBox(
                      width: 130,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Kâr / Zarar',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textMuted.withValues(alpha: 0.75),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: kzPill,
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    // Alış işlemlerinde tire yerine sadece boşluk (sabit slot genişliği: divider (21px) + 130px = 151px)
                    const SizedBox(width: 151),
                  ],
                  const SizedBox(width: 8),
                  // Geri Al Butonu: Sabit slot (son işlem değilse boş kalacak şekilde)
                  Container(
                    width: 40,
                    alignment: Alignment.center,
                    child: isLatestForAsset
                        ? IconButton(
                            icon: const Icon(Icons.undo_rounded, size: 20),
                            tooltip: 'İşlemi Geri Al',
                            color: AppTheme.warning,
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            onPressed: () => _confirmUndoTransaction(
                              context,
                              provider,
                              portfolio.id,
                              tx,
                            ),
                          )
                        : const SizedBox(),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  void _confirmUndoTransaction(
    BuildContext context,
    PortfolioProvider provider,
    String portfolioId,
    PortfolioTransaction transaction,
  ) {
    final isSatis = transaction.type == TransactionType.satis;
    final qtyStr = transaction.quantity.toStringAsFixed(
      transaction.quantity.truncateToDouble() == transaction.quantity ? 0 : 2,
    );
    final effectiveProfit =
        (provider.deductWithholdingTax && transaction.withholdingTax > 0)
        ? transaction.netRealizedProfit
        : transaction.realizedProfit;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('İşlemi Geri Al'),
        content: Text(
          isSatis
              ? '${transaction.symbol} satış işlemi geri alınacaktır.\n\n• Satılan $qtyStr adet portföye geri eklenecektir.\n• Elde edilen gerçekleşen kâr/zarar (${Formatters.currency(effectiveProfit)}) iptal edilecektir.'
              : '${transaction.symbol} alış işlemi geri alınacaktır.\n\n• Alınan $qtyStr adet portföyden geri düşülecektir.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('İptal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.warning,
              foregroundColor: AppTheme.background,
            ),
            onPressed: () {
              provider.deleteTransaction(
                portfolioId,
                transaction.id,
                reverseHoldings: true,
              );
              Navigator.of(ctx).pop();
            },
            child: const Text('Geri Al'),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteAsset(
    BuildContext context,
    PortfolioProvider provider,
    String portfolioId,
    PortfolioAsset asset,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Varlığı Sil'),
        content: Text(
          '${asset.symbol} - ${asset.name} varlığını silmek istediğinize emin misiniz?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('İptal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.loss),
            onPressed: () {
              provider.deleteAsset(portfolioId, asset.id);
              Navigator.of(ctx).pop();
            },
            child: const Text('Sil'),
          ),
        ],
      ),
    );
  }

  void _openAddModelAsset(
    BuildContext context,
    Portfolio portfolio,
    PortfolioProvider provider,
  ) {
    AdaptiveNavigation.openAddTransaction(
      context,
      portfolio: portfolio,
      allowSell: false,
    );
  }

  void _openEditModelAsset(
    BuildContext context,
    Portfolio portfolio,
    PortfolioAsset asset,
    PortfolioProvider provider,
  ) {
    AdaptiveNavigation.openAddTransaction(
      context,
      portfolio: portfolio,
      initialAsset: asset,
      allowSell: false,
      onSave: (tx, _) {
        final updated = asset.copyWith(
          name: tx.name,
          symbol: tx.symbol,
          category: tx.category,
          quantity: tx.quantity,
          targetAllocationPercent: tx.targetAllocationPercent ?? tx.quantity,
          purchasePrice: tx.price,
          purchaseDate: tx.date,
          currentPrice: tx.currentPrice ?? asset.currentPrice,
          iconUrl: tx.iconUrl ?? asset.iconUrl,
        );
        provider.updateAsset(portfolio.id, updated);
      },
    );
  }

  Widget _buildModelDetailContent(
    BuildContext context,
    Portfolio portfolio,
    PortfolioProvider provider,
    List<PortfolioAsset> filteredAssets,
    bool isMobile, {
    double availableHeight = 500,
  }) {
    final modelAnalysis = ModelPortfolioService.analyze(portfolio);
    final totalAlloc = portfolio.totalAllocationPercent;
    final isFullAllocation = (totalAlloc - 100.0).abs() < 0.1;
    final allocColor = isFullAllocation
        ? AppColors.success
        : (totalAlloc > 100 ? AppColors.danger : AppColors.warning);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ÖZET KART (BACKTEST & MODEL METRİKLERİ)
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Builder(
                builder: (context) {
                  final metricAvg = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Ortalama Aylık Getiri',
                        style: TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          Formatters.percent(
                            modelAnalysis.averageMonthlyReturn,
                          ),
                          style: TextStyle(
                            color: modelAnalysis.averageMonthlyReturn >= 0
                                ? AppColors.success
                                : AppColors.danger,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  );

                  final metricBestWorst = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'En İyi / En Kötü Ay',
                        style: TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            modelAnalysis.bestMonth != null
                                ? Formatters.percent(
                                    modelAnalysis.bestMonth!.returnPercent,
                                  )
                                : '-',
                            style: const TextStyle(
                              color: AppColors.success,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const Text(
                            ' / ',
                            style: TextStyle(color: AppTheme.textMuted),
                          ),
                          Text(
                            modelAnalysis.worstMonth != null
                                ? Formatters.percent(
                                    modelAnalysis.worstMonth!.returnPercent,
                                  )
                                : '-',
                            style: const TextStyle(
                              color: AppColors.danger,
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ],
                  );

                  final metricAlloc = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Hedef Dağılım',
                        style: TextStyle(
                          color: AppTheme.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '%${totalAlloc.toStringAsFixed(1).replaceAll('.0', '')}',
                            style: TextStyle(
                              color: allocColor,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: allocColor.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: allocColor.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Text(
                              isFullAllocation
                                  ? 'Tamamlandı'
                                  : (totalAlloc > 100 ? 'Aşıldı' : 'Eksik Pay'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: allocColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );

                  if (isMobile) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        metricAvg,
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Divider(
                            color: AppTheme.borderSubtle,
                            height: 1,
                          ),
                        ),
                        Row(
                          children: [
                            Expanded(child: metricBestWorst),
                            Container(
                              width: 1,
                              height: 38,
                              color: AppTheme.borderSubtle,
                              margin: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                            ),
                            Expanded(child: metricAlloc),
                          ],
                        ),
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(child: metricAvg),
                      Container(
                        width: 1,
                        height: 44,
                        color: AppTheme.borderSubtle,
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      Expanded(child: metricBestWorst),
                      Container(
                        width: 1,
                        height: 44,
                        color: AppTheme.borderSubtle,
                        margin: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      Expanded(child: metricAlloc),
                    ],
                  );
                },
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(color: AppTheme.borderSubtle, height: 1),
              ),

              // Geriye Dönük Getiriler (1G, 1H, 1A, 3A, 6A, 1Y, 2Y, 3Y, 5Y)
              ModelPeriodPerformanceRow(
                analysis: modelAnalysis,
                compact: false,
              ),

              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Divider(color: AppTheme.borderSubtle, height: 1),
              ),

              // Dağılım Çubuğu
              Row(
                children: const [
                  Icon(
                    Icons.pie_chart_outline_rounded,
                    size: 16,
                    color: AppTheme.textSecondary,
                  ),
                  SizedBox(width: 6),
                  Text(
                    'Hedef Ağırlık Dağılımı',
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              CategoryDistributionBar(portfolio: portfolio, showAmounts: false),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // SEKME SEÇİCİ VE BUTONLAR
        if (isMobile) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.borderSubtle),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildTabButton(
                    index: 0,
                    icon: Icons.pie_chart_rounded,
                    label: 'Varlıklar (${portfolio.assets.length})',
                    compact: true,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildTabButton(
                    index: 1,
                    icon: Icons.calendar_month_rounded,
                    label: 'Aylık Getiri Analizi',
                    compact: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.cityInner.withValues(alpha: 0.15),
                foregroundColor: AppColors.cityInner,
                side: const BorderSide(color: AppColors.cityInner),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              onPressed: () => _openAddModelAsset(context, portfolio, provider),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text(
                'Varlık Ekle',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ] else ...[
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceLight,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderSubtle),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildTabButton(
                      index: 0,
                      icon: Icons.pie_chart_rounded,
                      label: 'Varlıklar (${portfolio.assets.length})',
                    ),
                    const SizedBox(width: 4),
                    _buildTabButton(
                      index: 1,
                      icon: Icons.calendar_month_rounded,
                      label: 'Aylık Getiri Analizi',
                    ),
                  ],
                ),
              ),
              const Spacer(),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.cityInner.withValues(alpha: 0.15),
                  foregroundColor: AppColors.cityInner,
                  side: const BorderSide(color: AppColors.cityInner),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
                onPressed: () =>
                    _openAddModelAsset(context, portfolio, provider),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text(
                  'Varlık Ekle',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),

        _selectedTab == 0
            ? _buildModelAssetsTab(
                portfolio,
                filteredAssets,
                provider,
                isMobile,
                availableHeight: availableHeight,
              )
            : ModelMonthlyHistoryView(
                analysis: modelAnalysis,
                isMobile: isMobile,
              ),
      ],
    );
  }

  Widget _buildModelAssetsTab(
    Portfolio portfolio,
    List<PortfolioAsset> filteredAssets,
    PortfolioProvider provider,
    bool isMobile, {
    double availableHeight = 500,
  }) {
    if (filteredAssets.isEmpty) {
      return Container(
        constraints: BoxConstraints(
          minHeight: (availableHeight - 380).clamp(220.0, 800.0),
        ),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.pie_chart_outline_rounded,
                size: 48,
                color: AppTheme.textMuted.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 12),
              Text(
                portfolio.assets.isEmpty
                    ? 'Bu model portföyde henüz varlık yok'
                    : 'Aramaya uygun varlık bulunamadı',
                style: const TextStyle(color: AppTheme.textMuted, fontSize: 14),
              ),
              if (portfolio.assets.isEmpty) ...[
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  onPressed: () =>
                      _openAddModelAsset(context, portfolio, provider),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('İlk Varlığı Ekle'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: filteredAssets.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final asset = filteredAssets[index];
        return _buildModelAssetTile(
          context,
          portfolio,
          asset,
          provider,
          isMobile,
        );
      },
    );
  }

  Widget _buildModelAssetTile(
    BuildContext context,
    Portfolio portfolio,
    PortfolioAsset asset,
    PortfolioProvider provider,
    bool isMobile,
  ) {
    final totalPortfolioVal = portfolio.totalValue > 0
        ? portfolio.totalValue
        : portfolio.totalCost;
    final assetVal = asset.currentValue > 0
        ? asset.currentValue
        : asset.totalCost;
    final pct = asset.targetAllocationPercent > 0
        ? asset.targetAllocationPercent
        : (totalPortfolioVal > 0 ? (assetVal / totalPortfolioVal) * 100 : 0.0);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Column(
        children: [
          Row(
            children: [
              AssetLogo(
                iconUrl: asset.iconUrl,
                symbol: asset.symbol,
                category: asset.category,
                size: 32,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          asset.symbol,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceElevated,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: AppTheme.borderSubtle),
                          ),
                          child: Text(
                            asset.category.shortName,
                            style: const TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      asset.name,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Pay Rozeti
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.cityInner.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppColors.cityInner.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  '%${pct.toStringAsFixed(1).replaceAll('.0', '')} Pay',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.cityInner,
                  ),
                ),
              ),
              const SizedBox(width: 4),

              // Düzenle
              IconButton(
                icon: const Icon(Icons.edit_outlined, size: 16),
                color: AppTheme.textMuted,
                tooltip: 'Düzenle',
                onPressed: () =>
                    _openEditModelAsset(context, portfolio, asset, provider),
              ),

              // Sil
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                color: AppColors.danger.withValues(alpha: 0.8),
                tooltip: 'Varlığı Sil',
                onPressed: () =>
                    _confirmDeleteAsset(context, provider, portfolio.id, asset),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(color: AppTheme.borderSubtle, height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                'Fiyat: ${Formatters.currency(asset.currentPrice > 0 ? asset.currentPrice : asset.purchasePrice)}',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppTheme.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              _buildMiniReturn('1G', asset.dailyChangePercent),
              const SizedBox(width: 8),
              _buildMiniReturn('1A', asset.monthlyChangePercent),
              const SizedBox(width: 8),
              _buildMiniReturn('1Y', asset.yearlyChangePercent),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniReturn(String label, double val) {
    final isProfit = val >= 0;
    final color = isProfit ? AppColors.success : AppColors.danger;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
        ),
        Text(
          Formatters.percent(val),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ],
    );
  }
}
