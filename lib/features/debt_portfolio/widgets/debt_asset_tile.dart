import 'package:flutter/material.dart';
import '../../../widgets/asset_detail_button.dart';

import '../../../models/portfolio_asset.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/formatters.dart';
import '../../../widgets/asset_logo.dart';

class DebtAssetTile extends StatelessWidget {
  final PortfolioAsset asset;
  final VoidCallback onDetails;
  final VoidCallback onPay;
  final VoidCallback onDelete;

  const DebtAssetTile({
    super.key,
    required this.asset,
    required this.onDetails,
    required this.onPay,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final debtValue = asset.currentPrice * asset.quantity;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 520;
          final identity = Row(
            children: [
              AssetLogo(
                iconUrl: asset.iconUrl,
                symbol: asset.symbol,
                name: asset.name,
                category: asset.category,
                size: 44,
                iconSize: 22,
                borderRadius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          asset.symbol,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: asset.category.color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            asset.category.displayName,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: asset.category.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      asset.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );

          final value = Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                'Güncel TL Borcu',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
              Text(
                '-${Formatters.currency(debtValue)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.danger,
                ),
              ),
            ],
          );

          final facts = Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              _Fact(label: 'Alınan Adet', value: _quantity(asset.quantity)),
              _Fact(
                label: 'Alış Tarihli Ort. Fiyat',
                value: Formatters.formatCurrencyPrice(asset.purchasePrice),
              ),
              _Fact(
                label: 'Güncel Birim Fiyat',
                value: Formatters.formatCurrencyPrice(asset.currentPrice),
              ),
            ],
          );

          final details = AssetDetailButton(
            label: 'Borç Detayı',
            onPressed: onDetails,
          );
          final actions = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: onPay,
                child: const Text(
                  'Öde',
                  style: TextStyle(color: AppColors.success),
                ),
              ),
              IconButton(
                onPressed: onDelete,
                tooltip: 'Sil',
                visualDensity: VisualDensity.compact,
                icon: const Icon(
                  Icons.delete_outline,
                  color: AppColors.danger,
                  size: 18,
                ),
              ),
            ],
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                Row(
                  children: [
                    Expanded(child: identity),
                    actions,
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    details,
                    Flexible(
                      child: FittedBox(fit: BoxFit.scaleDown, child: value),
                    ),
                  ],
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          identity,
                          Padding(
                            padding: const EdgeInsets.only(left: 56, top: 6),
                            child: details,
                          ),
                        ],
                      ),
                    ),
                    value,
                    const SizedBox(width: 14),
                    actions,
                  ],
                ),
              const Padding(
                padding: EdgeInsets.only(top: 12, bottom: 8),
                child: Divider(color: AppTheme.borderSubtle, height: 1),
              ),
              facts,
            ],
          );
        },
      ),
    );
  }

  static String _quantity(double value) => value == value.roundToDouble()
      ? '${value.toInt()} Adet'
      : '${value.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')} Adet';
}

class _Fact extends StatelessWidget {
  final String label;
  final String value;

  const _Fact({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      text: '$label: ',
      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
      children: [
        TextSpan(
          text: value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    ),
  );
}
