import 'package:flutter/material.dart';

import '../../../theme/app_colors.dart';

class DebtPortfolioBadge extends StatelessWidget {
  final bool compact;

  const DebtPortfolioBadge({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: AppColors.lossBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.receipt_long_outlined,
            size: 11,
            color: AppColors.danger,
          ),
          const SizedBox(width: 4),
          Text(
            compact ? 'Borç' : 'Borç Takip',
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.danger,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}
