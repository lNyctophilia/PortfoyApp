import 'package:flutter/material.dart';

import '../../../core/navigation/adaptive_navigation.dart';
import '../../../dialogs/widgets/transaction_sort_bar.dart';
import '../../../models/portfolio.dart';
import '../../../models/portfolio_transaction.dart';
import '../../../providers/portfolio_provider.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/category_distribution_bar.dart';
import 'debt_asset_tile.dart';

class DebtDetailView extends StatefulWidget {
  final Portfolio portfolio;
  final PortfolioProvider provider;
  final bool isMobile;

  const DebtDetailView({
    super.key,
    required this.portfolio,
    required this.provider,
    required this.isMobile,
  });

  @override
  State<DebtDetailView> createState() => _DebtDetailViewState();
}

class _DebtDetailViewState extends State<DebtDetailView> {
  int _tab = 0;
  String _query = '';
  TransactionSortCriterion _sort = TransactionSortCriterion.date;
  bool _ascending = false;

  @override
  Widget build(BuildContext context) {
    final portfolio = widget.portfolio;
    final assets = portfolio.assets.where((asset) {
      final query = _query.toLowerCase();
      return query.isEmpty ||
          asset.symbol.toLowerCase().contains(query) ||
          asset.name.toLowerCase().contains(query);
    }).toList();
    final totalPaid = portfolio.transactions
        .where((tx) => tx.type == TransactionType.satis)
        .fold<double>(0, (sum, tx) => sum + tx.totalAmount);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 28,
                runSpacing: 16,
                children: [
                  _Metric(
                    label: 'Toplam Güncel Borç',
                    value: '-${Formatters.currency(portfolio.totalValue)}',
                    color: AppColors.danger,
                  ),
                  _Metric(
                    label: 'Borç Kalemi',
                    value: '${portfolio.assets.length}',
                  ),
                  _Metric(
                    label: 'Toplam Ödenen',
                    value: Formatters.currency(totalPaid),
                    color: AppColors.success,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Borç Dağılımı',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              CategoryDistributionBar(portfolio: portfolio, showAmounts: true),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (widget.isMobile) ...[
          _tabs(portfolio),
          const SizedBox(height: 10),
          _transactionButton(portfolio, stretch: true),
        ] else
          Row(
            children: [
              Expanded(child: _tabs(portfolio)),
              const SizedBox(width: 12),
              _transactionButton(portfolio),
            ],
          ),
        const SizedBox(height: 14),
        if (_tab == 0) ...[
          TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Varlık / borç ara...',
            ),
          ),
          const SizedBox(height: 12),
          if (assets.isEmpty)
            const _EmptyState(text: 'Henüz borç kaydı bulunmuyor.')
          else
            for (final asset in assets)
              DebtAssetTile(
                asset: asset,
                onDetails: () => AdaptiveNavigation.openAssetStatus(
                  context,
                  portfolio: portfolio,
                  asset: asset,
                ),
                onPay: () => AdaptiveNavigation.openAddTransaction(
                  context,
                  portfolio: portfolio,
                  initialAsset: asset,
                  initialType: TransactionType.satis,
                ),
                onDelete: () =>
                    widget.provider.deleteAsset(portfolio.id, asset.id),
              ),
        ] else
          _history(portfolio),
      ],
    );
  }

  Widget _tabs(Portfolio portfolio) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: AppTheme.surfaceLight,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: AppTheme.borderSubtle),
    ),
    child: Row(
      children: [
        Expanded(
          child: _tabButton(
            0,
            'Borçlar (${portfolio.assets.length})',
            Icons.account_balance_wallet_outlined,
          ),
        ),
        const SizedBox(width: 4),
        Expanded(child: _tabButton(1, 'İşlem Geçmişi', Icons.history_rounded)),
      ],
    ),
  );

  Widget _tabButton(int index, String label, IconData icon) {
    final selected = _tab == index;
    return InkWell(
      onTap: () => setState(() => _tab = index),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.danger.withValues(alpha: 0.14) : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? AppColors.danger : AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? AppColors.danger : AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _transactionButton(Portfolio portfolio, {bool stretch = false}) =>
      SizedBox(
        width: stretch ? double.infinity : null,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.danger.withValues(alpha: 0.14),
            foregroundColor: AppColors.danger,
            side: const BorderSide(color: AppColors.danger),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          onPressed: () => AdaptiveNavigation.openAddTransaction(
            context,
            portfolio: portfolio,
          ),
          icon: const Icon(Icons.swap_horiz_rounded, size: 18),
          label: const Text(
            'Borç Ekle / Öde',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );

  Widget _history(Portfolio portfolio) {
    if (portfolio.transactions.isEmpty) {
      return const _EmptyState(text: 'Henüz işlem kaydı bulunmuyor.');
    }
    final transactions = sortPortfolioTransactions(
      portfolio.transactions,
      _sort,
      _ascending,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TransactionSortBar(
            selectedCriterion: _sort,
            isAscending: _ascending,
            onCriterionChanged: (value) => setState(() => _sort = value),
            onToggleDirection: () => setState(() => _ascending = !_ascending),
            isMobile: widget.isMobile,
            isDebtMode: true,
          ),
        ),
        const SizedBox(height: 8),
        for (final tx in transactions)
          _DebtTransactionTile(
            transaction: tx,
            onUndo: tx.id == _latestTransactionId(portfolio.transactions, tx)
                ? () => widget.provider.deleteTransaction(portfolio.id, tx.id)
                : null,
          ),
      ],
    );
  }

  String? _latestTransactionId(
    List<PortfolioTransaction> transactions,
    PortfolioTransaction target,
  ) {
    for (final tx in transactions) {
      final sameAsset = target.assetId != null && tx.assetId == target.assetId;
      final sameNamedDebt =
          tx.symbol.toUpperCase() == target.symbol.toUpperCase() &&
          tx.name.toLowerCase() == target.name.toLowerCase();
      if (sameAsset || sameNamedDebt) return tx.id;
    }
    return null;
  }
}

class _Metric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _Metric({
    required this.label,
    required this.value,
    this.color = AppColors.textPrimary,
  });
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
      ),
      const SizedBox(height: 4),
      Text(
        value,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    ],
  );
}

class _DebtTransactionTile extends StatelessWidget {
  final PortfolioTransaction transaction;
  final VoidCallback? onUndo;
  const _DebtTransactionTile({required this.transaction, this.onUndo});
  @override
  Widget build(BuildContext context) {
    final isAdd = transaction.type == TransactionType.alis;
    final color = isAdd ? AppColors.danger : AppColors.success;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  isAdd ? 'Borç Ekleme' : 'Ödeme',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${transaction.symbol} • ${transaction.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (onUndo != null)
                IconButton(
                  onPressed: onUndo,
                  tooltip: 'Geri Al',
                  icon: const Icon(
                    Icons.undo_rounded,
                    size: 18,
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              _HistoryFact(
                label: 'Tarih',
                value: Formatters.date(transaction.date),
              ),
              _HistoryFact(
                label: 'İşlem Tarihindeki Fiyat',
                value: Formatters.formatCurrencyPrice(transaction.price),
              ),
              _HistoryFact(
                label: 'Adet',
                value: transaction.quantity
                    .toStringAsFixed(4)
                    .replaceFirst(RegExp(r'0+$'), '')
                    .replaceFirst(RegExp(r'\.$'), ''),
              ),
              _HistoryFact(
                label: 'İşlem Tutarı',
                value: Formatters.currency(transaction.totalAmount),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistoryFact extends StatelessWidget {
  final String label;
  final String value;
  const _HistoryFact({required this.label, required this.value});
  @override
  Widget build(BuildContext context) => Text(
    '$label: $value',
    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
  );
}

class _EmptyState extends StatelessWidget {
  final String text;
  const _EmptyState({required this.text});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Center(
      child: Text(text, style: const TextStyle(color: AppColors.textSecondary)),
    ),
  );
}
