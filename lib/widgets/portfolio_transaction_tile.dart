import 'package:flutter/material.dart';
import '../models/portfolio_transaction.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class PortfolioTransactionTile extends StatelessWidget {
  final PortfolioTransaction tx;
  final bool isMobile;
  final bool isDebt;
  final bool showNetValues;
  final VoidCallback? onUndo;
  const PortfolioTransactionTile({
    super.key,
    required this.tx,
    required this.isMobile,
    this.isDebt = false,
    this.showNetValues = false,
    this.onUndo,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _buildTile(context, compact: isMobile || constraints.maxWidth < 720),
  );

  Widget _buildTile(BuildContext context, {required bool compact}) {
    final quantity = isDebt
        ? tx.quantity
              .toStringAsFixed(4)
              .replaceFirst(RegExp(r'0+$'), '')
              .replaceFirst(RegExp(r'\.$'), '')
        : tx.quantity.toStringAsFixed(
            tx.quantity.truncateToDouble() == tx.quantity ? 0 : 2,
          );
    final isSatis = tx.type == TransactionType.satis;
    final typeColor = (isDebt ? !isSatis : isSatis)
        ? AppTheme.loss
        : AppTheme.profit;

    final badgeStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      color: typeColor,
    );
    final debtLabelPainter = isDebt
        ? (TextPainter(
            text: TextSpan(
              text: 'Ödeme',
              style: DefaultTextStyle.of(context).style.merge(badgeStyle),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
          )..layout())
        : null;
    final debtBadgeWidth = debtLabelPainter?.width;
    debtLabelPainter?.dispose();
    final typeBadge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: typeColor.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: typeColor.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            isDebt
                ? (isSatis
                      ? Icons.payments_outlined
                      : Icons.receipt_long_outlined)
                : isSatis
                ? Icons.sell_rounded
                : Icons.add_shopping_cart_rounded,
            size: 13,
            color: typeColor,
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: debtBadgeWidth?.ceilToDouble(),
            child: Text(
              isDebt ? (isSatis ? 'Ödeme' : 'Borç') : tx.type.label,
              style: badgeStyle,
              textAlign: TextAlign.center,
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

    final hasStopaj = !isDebt && tx.withholdingTax > 0;
    final displayTotalAmount = (isSatis && hasStopaj && showNetValues)
        ? tx.netTotalAmount
        : tx.totalAmount;
    if (isSatis && !isDebt) {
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
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
        decoration: BoxDecoration(
          color: (displayProfit >= 0) ? AppTheme.profitBg : AppTheme.lossBg,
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

    if (compact) {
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
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(fit: BoxFit.scaleDown, child: kzPill),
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
                  child: onUndo != null
                      ? IconButton(
                          icon: const Icon(Icons.undo_rounded, size: 18),
                          tooltip: 'Geri Al',
                          color: AppTheme.warning,
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: onUndo,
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
                Expanded(child: buildTxMetricCol('Adet', quantity)),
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
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      tx.symbol,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                    ),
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
            quantity,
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
            child: onUndo != null
                ? IconButton(
                    icon: const Icon(Icons.undo_rounded, size: 20),
                    tooltip: 'İşlemi Geri Al',
                    color: AppTheme.warning,
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: onUndo,
                  )
                : const SizedBox(),
          ),
        ],
      ),
    );
  }
}
