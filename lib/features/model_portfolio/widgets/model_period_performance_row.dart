import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../../theme/app_colors.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/formatters.dart';
import '../models/model_portfolio_analysis.dart';

class ModelPeriodPerformanceRow extends StatelessWidget {
  final ModelPortfolioAnalysis analysis;
  final bool compact;

  const ModelPeriodPerformanceRow({
    super.key,
    required this.analysis,
    this.compact = false,
  });

  static const List<String> periods = [
    '1G',
    '1H',
    '1A',
    '3A',
    '6A',
    '1Y',
    '2Y',
    '3Y',
    '5Y',
  ];

  @override
  Widget build(BuildContext context) {
    final visiblePeriods = periods
        .where((p) => analysis.periodReturns.containsKey(p))
        .toList();

    if (!analysis.isAllocationComplete || visiblePeriods.isEmpty) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: 10,
          vertical: compact ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: AppTheme.surfaceElevated.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.borderSubtle),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.info_outline_rounded,
              size: 13,
              color: AppTheme.textMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                !analysis.isAllocationComplete
                    ? 'Veri yok — hedef dağılım en az %99 olmalı'
                    : 'Dönemsel getiri verisi bulunamadı',
                style: const TextStyle(
                  color: AppTheme.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalWidth = constraints.maxWidth;
        // Kutucuklar için minimum genişlik ihtiyacı
        final neededWidth = visiblePeriods.length * 62.0;

        if (totalWidth >= neededWidth) {
          return Row(
            children: visiblePeriods.map((p) {
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: _buildTile(p, compact: compact),
                ),
              );
            }).toList(),
          );
        }

        return _ScrollableModelPeriodStrip(
          analysis: analysis,
          visiblePeriods: visiblePeriods,
          compact: compact,
        );
      },
    );
  }

  Widget _buildTile(String period, {required bool compact}) {
    final val = analysis.periodReturns[period] ?? 0.0;
    final isProfit = val >= 0;
    final color = isProfit ? AppColors.success : AppColors.danger;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 4 : 6,
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: AppTheme.surfaceElevated,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            period,
            style: const TextStyle(
              color: AppTheme.textMuted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              Formatters.percent(val),
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ScrollableModelPeriodStrip extends StatefulWidget {
  final ModelPortfolioAnalysis analysis;
  final List<String> visiblePeriods;
  final bool compact;

  const _ScrollableModelPeriodStrip({
    required this.analysis,
    required this.visiblePeriods,
    required this.compact,
  });

  @override
  State<_ScrollableModelPeriodStrip> createState() =>
      _ScrollableModelPeriodStripState();
}

class _ScrollableModelPeriodStripState
    extends State<_ScrollableModelPeriodStrip> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerSignal: (pointerSignal) {
        if (pointerSignal is PointerScrollEvent && _controller.hasClients) {
          final newOffset = (_controller.offset + pointerSignal.scrollDelta.dy)
              .clamp(0.0, _controller.position.maxScrollExtent);
          _controller.jumpTo(newOffset);
        }
      },
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: widget.visiblePeriods.map((p) {
            final val = widget.analysis.periodReturns[p] ?? 0.0;
            final isProfit = val >= 0;
            final color = isProfit ? AppColors.success : AppColors.danger;

            return Container(
              constraints: const BoxConstraints(minWidth: 58),
              margin: const EdgeInsets.only(right: 6),
              padding: EdgeInsets.symmetric(
                horizontal: widget.compact ? 6 : 8,
                vertical: widget.compact ? 4 : 6,
              ),
              decoration: BoxDecoration(
                color: AppTheme.surfaceElevated,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.borderSubtle),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    p,
                    style: const TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    Formatters.percent(val),
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
