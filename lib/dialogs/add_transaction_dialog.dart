import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/asset_category.dart';
import '../models/portfolio.dart';
import '../models/portfolio_asset.dart';
import '../models/portfolio_transaction.dart';
import '../providers/portfolio_provider.dart';
import '../services/asset_catalog_service.dart';
import '../services/market_data_service.dart';
import '../services/tefas_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/fifo_calculator.dart';
import '../utils/formatters.dart';
import '../widgets/asset_logo.dart';
import '../widgets/asset_symbol_autocomplete.dart';

class AddTransactionDialog extends StatefulWidget {
  final Portfolio portfolio;
  final PortfolioAsset? initialAsset;
  final TransactionType initialType;
  final Function(PortfolioTransaction transaction, bool updateHoldings) onSave;
  final bool isFullScreen;
  final bool allowSell;

  const AddTransactionDialog({
    super.key,
    required this.portfolio,
    this.initialAsset,
    this.initialType = TransactionType.alis,
    required this.onSave,
    this.isFullScreen = false,
    this.allowSell = true,
  });

  @override
  State<AddTransactionDialog> createState() => _AddTransactionDialogState();
}

class _AddTransactionDialogState extends State<AddTransactionDialog> {
  final _formKey = GlobalKey<FormState>();

  // Alış solda, Satış sağda; varsayılan olarak Alış seçili
  TransactionType _selectedType = TransactionType.alis;

  // ALIŞ DURUMU DEĞİŞKENLERİ
  AssetCategory _alisCategory = AssetCategory.fon;
  late TextEditingController _alisSymbolController;
  late TextEditingController _alisNameController;
  late TextEditingController _debtNameController;
  late TextEditingController _alisQuantityController;
  late TextEditingController _alisAllocationController;
  late TextEditingController _alisPurchasePriceController;
  late TextEditingController _alisCurrentPriceController;
  late TextEditingController _alisTotalController;
  final FocusNode _alisTotalFocusNode = FocusNode();
  bool _isAlisTotalEditing = false;
  late TextEditingController _alisDailyChangeController;
  late TextEditingController _alisWeeklyChangeController;
  late TextEditingController _alisMonthlyChangeController;
  late TextEditingController _alisThreeMonthlyChangeController;
  late TextEditingController _alisSixMonthlyChangeController;
  late TextEditingController _alisYearlyChangeController;
  late DateTime _alisDate;
  DateTime? _alisEarliestDate;
  bool _hasManualAlisDate = false;
  String? _alisIconUrl;
  String _alisLastSymbol = '';
  bool _alisHasSelectedAsset = false;
  bool _isAlisPurchasePriceManual = false;
  bool _isLoadingAlisMarketData = false;
  Timer? _alisDebounceTimer;

  // SATIŞ DURUMU DEĞİŞKENLERİ
  PortfolioAsset? _selectedExistingAsset;
  bool _isExternalSatisMode = false;
  bool _satisHasSelectedExternalAsset = false;
  bool _isLoadingSatisMarketData = false;
  AssetCategory _satisCategory = AssetCategory.fon;
  Timer? _satisDebounceTimer;
  late TextEditingController _satisSymbolController;
  late TextEditingController _satisNameController;
  late TextEditingController _satisDebtNameController;
  late TextEditingController _satisCostController;
  late TextEditingController _satisQuantityController;
  late TextEditingController _satisPriceController;
  late TextEditingController _satisTotalController;
  final FocusNode _satisQuantityFocusNode = FocusNode();
  final FocusNode _satisTotalFocusNode = FocusNode();
  bool _isSatisTotalEditing = false;
  late DateTime _satisDate;
  DateTime? _satisEarliestDate;
  String? _satisIconUrl;
  bool _isSatisPriceManual = false;

  @override
  void initState() {
    super.initState();

    // Alış Controller'ları
    _alisSymbolController = TextEditingController();
    _alisNameController = TextEditingController();
    _debtNameController = TextEditingController();
    _alisQuantityController = TextEditingController();
    _alisAllocationController = TextEditingController();
    _alisPurchasePriceController = TextEditingController();
    _alisCurrentPriceController = TextEditingController();
    _alisTotalController = TextEditingController();
    _alisDailyChangeController = TextEditingController(text: '0.0');
    _alisWeeklyChangeController = TextEditingController(text: '0.0');
    _alisMonthlyChangeController = TextEditingController(text: '0.0');
    _alisThreeMonthlyChangeController = TextEditingController(text: '0.0');
    _alisSixMonthlyChangeController = TextEditingController(text: '0.0');
    _alisYearlyChangeController = TextEditingController(text: '0.0');
    _alisDate = DateTime.now();

    _alisQuantityController.addListener(() => setState(() {}));
    _alisAllocationController.addListener(() => setState(() {}));
    _alisPurchasePriceController.addListener(() => setState(() {}));
    _alisCurrentPriceController.addListener(() => setState(() {}));
    _alisTotalFocusNode.addListener(() {
      if (!_alisTotalFocusNode.hasFocus && _isAlisTotalEditing) {
        _applyAlisTotal();
      }
    });

    // Satış Controller'ları
    _satisSymbolController = TextEditingController();
    _satisNameController = TextEditingController();
    _satisDebtNameController = TextEditingController();
    _satisCostController = TextEditingController();
    _satisQuantityController = TextEditingController();
    _satisPriceController = TextEditingController();
    _satisTotalController = TextEditingController();
    _satisDate = DateTime.now();
    _isExternalSatisMode = widget.portfolio.assets.isEmpty;

    _satisQuantityController.addListener(() => setState(() {}));
    _satisPriceController.addListener(() => setState(() {}));
    _satisQuantityFocusNode.addListener(() {
      if (!_satisQuantityFocusNode.hasFocus) {
        _clampSatisQuantity();
      }
    });
    _satisTotalFocusNode.addListener(() {
      if (!_satisTotalFocusNode.hasFocus && _isSatisTotalEditing) {
        _applySatisTotal();
      }
    });

    final showTypeTabs = widget.allowSell && !widget.portfolio.isModel;
    _selectedType = showTypeTabs ? widget.initialType : TransactionType.alis;
    if (widget.initialAsset != null) {
      _alisCategory = widget.initialAsset!.category;
      _alisSymbolController.text = widget.initialAsset!.symbol;
      _alisNameController.text = widget.initialAsset!.name;
      if (widget.portfolio.isDebt) {
        _debtNameController.text = widget.initialAsset!.name;
      }
      _alisIconUrl = widget.initialAsset!.iconUrl;
      _alisLastSymbol = widget.initialAsset!.symbol;
      _alisHasSelectedAsset = true;
      if (widget.initialAsset!.quantity > 0) {
        _alisQuantityController.text = _formatNumber(
          widget.initialAsset!.quantity,
        );
      }
      final initAlloc = widget.initialAsset!.targetAllocationPercent > 0
          ? widget.initialAsset!.targetAllocationPercent
          : (widget.portfolio.isModel ? widget.initialAsset!.quantity : 0.0);
      if (initAlloc > 0) {
        _alisAllocationController.text = _formatNumber(initAlloc);
      }
      if (widget.initialAsset!.purchasePrice > 0) {
        _alisPurchasePriceController.text = _formatPrice(
          widget.initialAsset!.purchasePrice,
        );
        _isAlisPurchasePriceManual = true;
      }
      _alisDate = widget.initialAsset!.purchaseDate;
      _fetchAlisMarketData(
        widget.initialAsset!.symbol,
        forceHistoricalPrice: false,
      );
      if (widget.portfolio.isDebt &&
          widget.initialType == TransactionType.satis) {
        _selectedExistingAsset = widget.initialAsset;
        _satisIconUrl = widget.initialAsset!.iconUrl;
        _satisSymbolController.text = widget.initialAsset!.symbol;
        _satisNameController.text = widget.initialAsset!.name;
        _satisPriceController.text = _formatPrice(
          widget.initialAsset!.currentPrice,
        );
        _satisQuantityController.text = _formatNumber(
          widget.initialAsset!.quantity,
        );
      }
    }
    // Satış sekmesinde varsayılan olarak hiçbir varlık seçili gelmez,
    // adet ve fiyat boş kalır, tarih bugünün tarihi olur.
  }

  @override
  void dispose() {
    _alisDebounceTimer?.cancel();
    _alisSymbolController.dispose();
    _alisNameController.dispose();
    _debtNameController.dispose();
    _alisQuantityController.dispose();
    _alisAllocationController.dispose();
    _alisPurchasePriceController.dispose();
    _alisCurrentPriceController.dispose();
    _alisTotalController.dispose();
    _alisTotalFocusNode.dispose();
    _alisDailyChangeController.dispose();
    _alisWeeklyChangeController.dispose();
    _alisMonthlyChangeController.dispose();
    _alisThreeMonthlyChangeController.dispose();
    _alisSixMonthlyChangeController.dispose();
    _alisYearlyChangeController.dispose();

    _satisDebounceTimer?.cancel();
    _satisSymbolController.dispose();
    _satisNameController.dispose();
    _satisDebtNameController.dispose();
    _satisCostController.dispose();
    _satisQuantityController.dispose();
    _satisPriceController.dispose();
    _satisTotalController.dispose();
    _satisQuantityFocusNode.dispose();
    _satisTotalFocusNode.dispose();
    super.dispose();
  }

  void _clampSatisQuantity() {
    if (_isExternalSatisMode || _selectedExistingAsset == null) return;
    final val = _parseVal(_satisQuantityController.text);
    if (val > _selectedExistingAsset!.quantity) {
      final formatted = _formatNumber(_selectedExistingAsset!.quantity);
      _satisQuantityController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  bool _deductWithholdingTax(BuildContext context) {
    try {
      return context.watch<PortfolioProvider>().deductWithholdingTax;
    } on ProviderNotFoundException {
      return false;
    }
  }

  bool _readDeductWithholdingTax(BuildContext context) {
    try {
      return context.read<PortfolioProvider>().deductWithholdingTax;
    } on ProviderNotFoundException {
      return false;
    }
  }

  double _floorQuantityForCategory(double rawQty, AssetCategory category) {
    if (rawQty <= 0) return 0.0;
    if (category == AssetCategory.fon || category == AssetCategory.hisse) {
      return (rawQty + 1e-9).floorToDouble();
    }
    return ((rawQty * 10000) + 1e-9).floorToDouble() / 10000;
  }

  void _applyAlisTotal() {
    if (!_isAlisTotalEditing) return;
    final targetTotal = _parseVal(_alisTotalController.text);
    final price = _parseVal(_alisPurchasePriceController.text);
    setState(() {
      _isAlisTotalEditing = false;
      if (targetTotal > 0 && price > 0) {
        final qty = _floorQuantityForCategory(
          targetTotal / price,
          _alisCategory,
        );
        _alisQuantityController.text = _formatNumber(qty);
      }
    });
  }

  void _applySatisTotal() {
    if (!_isSatisTotalEditing) return;
    final targetTotal = _parseVal(_satisTotalController.text);
    final price = _parseVal(_satisPriceController.text);
    final asset = _selectedExistingAsset;
    final deductTax = _readDeductWithholdingTax(context);
    setState(() {
      _isSatisTotalEditing = false;
      if (_isExternalSatisMode && targetTotal > 0 && price > 0) {
        final qty = _floorQuantityForCategory(
          targetTotal / price,
          _satisCategory,
        );
        _satisQuantityController.text = _formatNumber(qty);
      } else if (asset != null && targetTotal > 0 && price > 0) {
        final double rawQty;
        if (deductTax &&
            asset.category == AssetCategory.fon &&
            asset.effectiveWithholdingTaxRate > 0) {
          rawQty = FifoCalculator.estimateQuantityForNetRevenue(
            portfolio: widget.portfolio,
            symbol: asset.symbol,
            targetNetRevenue: targetTotal,
            salePrice: price,
            withholdingTaxRate: asset.effectiveWithholdingTaxRate,
            assetFallback: asset,
          );
        } else {
          rawQty = targetTotal / price;
        }
        double qty = _floorQuantityForCategory(rawQty, asset.category);
        if (qty > asset.quantity) {
          qty = asset.quantity;
        }
        _satisQuantityController.text = _formatNumber(qty);
      }
    });
  }

  Widget _buildEditableTotalCard({
    required Color color,
    required double currentTotal,
    required bool hasData,
    required bool isEditing,
    required TextEditingController controller,
    required FocusNode focusNode,
    required VoidCallback onStartEdit,
    required VoidCallback onApply,
    Key? tapKey,
    Key? inputKey,
  }) {
    return GestureDetector(
      key: tapKey,
      behavior: HitTestBehavior.opaque,
      onTap: isEditing ? null : onStartEdit,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              'Toplam',
              style: TextStyle(
                fontSize: 12,
                color: color.withValues(alpha: 0.85),
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            if (isEditing)
              SizedBox(
                width: 200,
                child: TextField(
                  key: inputKey,
                  controller: controller,
                  focusNode: focusNode,
                  autofocus: true,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.done,
                  inputFormatters: [
                    TurkishNumberInputFormatter(maxDecimals: 2),
                  ],
                  decoration: InputDecoration(
                    isDense: true,
                    filled: false,
                    hintText: '0,00',
                    hintStyle: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: color.withValues(alpha: 0.4),
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                  ),
                  onSubmitted: (_) => onApply(),
                  onTapOutside: (_) => focusNode.unfocus(),
                ),
              )
            else
              Text(
                hasData ? Formatters.currency(currentTotal) : '0,00 ₺',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
                textAlign: TextAlign.center,
              ),
          ],
        ),
      ),
    );
  }

  String _formatPrice(double val) {
    return Formatters.formatPriceGrouped(val);
  }

  String _formatNumber(double val) {
    return Formatters.formatNumber(val);
  }

  double _parseVal(String text) {
    return Formatters.parseDouble(text);
  }

  double get _currentAllocatedExcludingSelf {
    double total = 0.0;
    for (final a in widget.portfolio.assets) {
      if (widget.initialAsset != null && a.id == widget.initialAsset!.id) {
        continue;
      }
      if (widget.initialAsset == null &&
          _alisSymbolController.text.trim().isNotEmpty &&
          a.symbol.toUpperCase() ==
              _alisSymbolController.text.trim().toUpperCase()) {
        continue;
      }
      final alloc = a.targetAllocationPercent > 0
          ? a.targetAllocationPercent
          : a.quantity;
      total += alloc;
    }
    return total;
  }

  double get _remainingAllocation {
    final rem = 100.0 - _currentAllocatedExcludingSelf;
    return rem > 0 ? rem : 0.0;
  }

  // --- ALIŞ FONKSİYONLARI ---
  void _clearAlisFetchedData() {
    _alisHasSelectedAsset = false;
    _alisIconUrl = null;
    _alisNameController.clear();
    _alisCurrentPriceController.clear();
    _alisPurchasePriceController.clear();
    _alisDailyChangeController.text = '0.0';
    _alisWeeklyChangeController.text = '0.0';
    _alisMonthlyChangeController.text = '0.0';
    _alisThreeMonthlyChangeController.text = '0.0';
    _alisSixMonthlyChangeController.text = '0.0';
    _alisYearlyChangeController.text = '0.0';
    _alisEarliestDate = null;
    _hasManualAlisDate = false;
  }

  void _onAlisSuggestionSelected(AssetSuggestion suggestion) {
    _alisDebounceTimer?.cancel();
    setState(() {
      _hasManualAlisDate = false;
      _alisSymbolController.text = suggestion.symbol;
      _alisNameController.text = suggestion.name;
      _alisIconUrl = suggestion.iconUrl;
      _alisLastSymbol = suggestion.symbol;
      _alisCategory = suggestion.category;
      _alisHasSelectedAsset = true;
      _debtNameController.clear();
    });
    _fetchAlisMarketData(suggestion.symbol, forceHistoricalPrice: true);
  }

  void _onAlisSymbolChanged(String text) {
    _alisDebounceTimer?.cancel();
    final clean = text.trim();
    if (clean.length < _alisLastSymbol.length ||
        clean.isEmpty ||
        clean.toUpperCase() != _alisLastSymbol.toUpperCase()) {
      _clearAlisFetchedData();
    }
    _alisLastSymbol = clean;
    setState(() {});
  }

  Future<void> _fetchAlisMarketData(
    String symbol, {
    bool forceHistoricalPrice = false,
  }) async {
    if (symbol.trim().isEmpty) return;
    setState(() {
      _isLoadingAlisMarketData = true;
    });

    final info = await MarketDataService.fetchAssetData(
      category: _alisCategory,
      symbol: symbol,
      purchaseDate: _alisDate,
    );

    if (!mounted) return;
    if (_alisSymbolController.text.trim().toUpperCase() !=
        symbol.trim().toUpperCase()) {
      return;
    }

    setState(() {
      _isLoadingAlisMarketData = false;
      if (info != null) {
        _alisEarliestDate = info.earliestDate;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        if (widget.portfolio.isModel &&
            widget.initialAsset == null &&
            !_hasManualAlisDate &&
            _alisEarliestDate != null) {
          _alisDate = _alisEarliestDate!;
        } else if (_alisDate.isAfter(today)) {
          _alisDate = today;
        } else if (_alisEarliestDate != null &&
            _alisDate.isBefore(_alisEarliestDate!)) {
          _alisDate = _alisEarliestDate!;
        }
        _alisLastSymbol = symbol.trim();
        _alisHasSelectedAsset = true;
        _alisIconUrl = info.iconUrl;
        _alisNameController.text = info.name;
        _alisCurrentPriceController.text = _formatPrice(info.currentPrice);
        _alisDailyChangeController.text = info.dailyChangePercent.toString();
        _alisWeeklyChangeController.text = info.weeklyChangePercent.toString();
        _alisMonthlyChangeController.text = info.monthlyChangePercent
            .toString();
        _alisThreeMonthlyChangeController.text = info.threeMonthlyChangePercent
            .toString();
        _alisSixMonthlyChangeController.text = info.sixMonthlyChangePercent
            .toString();
        _alisYearlyChangeController.text = info.yearlyChangePercent.toString();

        if (!_isAlisPurchasePriceManual &&
            info.purchaseDatePrice != null &&
            (_alisPurchasePriceController.text.isEmpty ||
                _alisPurchasePriceController.text == '0' ||
                forceHistoricalPrice)) {
          _alisPurchasePriceController.text = _formatPrice(
            info.purchaseDatePrice!,
          );
        }
      }
    });
  }

  Future<DateTime?> _showCalendarPicker({
    required BuildContext context,
    required DateTime initialDate,
    required DateTime firstDate,
    required DateTime lastDate,
    required Color primaryColor,
  }) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    DateTime normLastDate = DateTime(
      lastDate.year,
      lastDate.month,
      lastDate.day,
    );
    if (normLastDate.isAfter(today)) {
      normLastDate = today;
    }

    DateTime normFirstDate = DateTime(
      firstDate.year,
      firstDate.month,
      firstDate.day,
    );
    if (normFirstDate.isAfter(normLastDate)) {
      normFirstDate = normLastDate;
    }

    DateTime selectedDate = DateTime(
      initialDate.year,
      initialDate.month,
      initialDate.day,
    );
    if (selectedDate.isBefore(normFirstDate)) {
      selectedDate = normFirstDate;
    } else if (selectedDate.isAfter(normLastDate)) {
      selectedDate = normLastDate;
    }

    return showDialog<DateTime>(
      context: context,
      builder: (dialogContext) {
        return Theme(
          data: Theme.of(dialogContext).copyWith(
            colorScheme: ColorScheme.dark(
              primary: primaryColor,
              onPrimary: AppTheme.textPrimary,
              surface: AppTheme.surface,
              onSurface: AppTheme.textPrimary,
            ),
          ),
          child: Dialog(
            backgroundColor: AppTheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppTheme.borderSubtle),
            ),
            child: SizedBox(
              width: 330,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CalendarDatePicker(
                      initialDate: selectedDate,
                      firstDate: normFirstDate,
                      lastDate: normLastDate,
                      onDateChanged: (val) {
                        selectedDate = val;
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(dialogContext).pop(),
                          child: const Text(
                            'İptal',
                            style: TextStyle(color: AppTheme.textSecondary),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: AppTheme.textPrimary,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(selectedDate),
                          child: const Text('Tamam'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickAlisDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (_alisEarliestDate == null &&
        _alisSymbolController.text.trim().isNotEmpty) {
      final info = await MarketDataService.fetchAssetData(
        category: _alisCategory,
        symbol: _alisSymbolController.text.trim(),
        purchaseDate: _alisDate,
      );
      if (info?.earliestDate != null) {
        _alisEarliestDate = info!.earliestDate;
      }
    }

    DateTime first = _alisEarliestDate ?? DateTime(2000, 1, 1);
    if (first.isAfter(today)) first = today;

    DateTime initial = _alisDate;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(today)) initial = today;

    if (!mounted) return;
    final picked = await _showCalendarPicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: today,
      primaryColor: AppTheme.primary,
    );
    if (picked != null) {
      setState(() {
        _alisDate = picked;
        _hasManualAlisDate = true;
      });
      if (_alisSymbolController.text.trim().isNotEmpty &&
          _alisNameController.text.trim().isNotEmpty) {
        _fetchAlisMarketData(
          _alisSymbolController.text.trim(),
          forceHistoricalPrice: true,
        );
      }
    }
  }

  // --- SATIŞ FONKSİYONLARI ---
  void _enterExternalSatisMode() {
    setState(() {
      _isExternalSatisMode = true;
      _selectedExistingAsset = null;
      _satisHasSelectedExternalAsset = false;
      _satisEarliestDate = null;
      _satisIconUrl = null;
      _satisSymbolController.clear();
      _satisNameController.clear();
      _satisDebtNameController.clear();
      _satisCostController.clear();
      _satisQuantityController.clear();
      _satisPriceController.clear();
      _isSatisPriceManual = false;
    });
  }

  void _exitExternalSatisMode() {
    setState(() {
      _isExternalSatisMode = false;
      _satisHasSelectedExternalAsset = false;
      _satisEarliestDate = null;
      _satisIconUrl = null;
      _satisSymbolController.clear();
      _satisNameController.clear();
      _satisDebtNameController.clear();
      _satisCostController.clear();
      _satisQuantityController.clear();
      _satisPriceController.clear();
      _isSatisPriceManual = false;
    });
  }

  void _onSatisSuggestionSelected(AssetSuggestion suggestion) {
    setState(() {
      _satisCategory = suggestion.category;
      _satisSymbolController.text = suggestion.symbol;
      _satisNameController.text = suggestion.name;
      _satisIconUrl = suggestion.iconUrl;
      _satisHasSelectedExternalAsset = true;
      _satisEarliestDate = null;
      _isSatisPriceManual = false;
    });
    _fetchSatisMarketPriceForDate(
      symbol: suggestion.symbol,
      category: suggestion.category,
      date: _satisDate,
    );
  }

  void _onSatisSymbolChanged(String val) {
    final upper = val.trim().toUpperCase();
    _satisDebounceTimer?.cancel();
    if (upper.length < 2) {
      setState(() {
        _satisHasSelectedExternalAsset = false;
        _satisIconUrl = null;
        _satisNameController.clear();
        _satisEarliestDate = null;
      });
      return;
    }
    _satisDebounceTimer = Timer(const Duration(milliseconds: 500), () async {
      await _fetchSatisMarketPriceForDate(
        symbol: upper,
        category: _satisCategory,
        date: _satisDate,
      );
    });
  }

  void _selectExistingAsset(PortfolioAsset asset) {
    setState(() {
      _isExternalSatisMode = false;
      _selectedExistingAsset = asset;
      _satisCategory = asset.category;
      _satisEarliestDate = null;
      _satisIconUrl = asset.iconUrl;
      _satisSymbolController.text = asset.symbol;
      _satisNameController.text = asset.name;
      _satisPriceController.text = _formatPrice(asset.currentPrice);
      _satisQuantityController.text = _formatNumber(asset.quantity);
      _isSatisPriceManual = false;
    });
    _fetchSatisMarketPriceForDate(
      symbol: asset.symbol,
      category: asset.category,
      date: _satisDate,
    );
  }

  Future<void> _fetchSatisMarketPriceForDate({
    required String symbol,
    required AssetCategory category,
    required DateTime date,
  }) async {
    final clean = symbol.trim().toUpperCase();
    if (clean.length < 2) return;

    if (mounted) {
      setState(() => _isLoadingSatisMarketData = true);
    }

    DateTime queryDate = date;
    // Eğer bir TEFAS fonu satılıyorsa (BYF değilse), banka ekstre/valör tarihine göre
    // emrin verildiği ve fiyatın kesinleştiği iş gününün TEFAS fiyatını baz al.
    if (category == AssetCategory.fon) {
      final isByf =
          clean.endsWith('.IS') ||
          const {'GLDTR', 'ZGOLD', 'SPY', 'QQQ', 'VOO'}.contains(clean) ||
          (_selectedExistingAsset?.name.toLowerCase().contains(
                'borsa yatırım fonu',
              ) ??
              false) ||
          (_selectedExistingAsset?.name.toLowerCase().contains('byf') ?? false);
      if (!isByf) {
        final satisValor = await TefasService.getFundSatisValor(clean);
        queryDate = MarketDataService.getTefasSatisValorDate(
          date,
          fundName: _satisNameController.text.isNotEmpty
              ? _satisNameController.text
              : _selectedExistingAsset?.name,
          symbol: clean,
          satisValor: satisValor,
        );
      }
    }

    final info = await MarketDataService.fetchAssetData(
      category: category,
      symbol: clean,
      purchaseDate: queryDate,
    );

    if (!mounted) return;

    setState(() {
      _isLoadingSatisMarketData = false;
      if (info != null) {
        _satisEarliestDate = info.earliestDate;
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        if (_satisDate.isAfter(today)) {
          _satisDate = today;
        } else if (_satisEarliestDate != null &&
            _satisDate.isBefore(_satisEarliestDate!)) {
          _satisDate = _satisEarliestDate!;
        }

        if (_isExternalSatisMode) {
          _satisHasSelectedExternalAsset = true;
          if (_satisNameController.text.trim().isEmpty && info.name.isNotEmpty) {
            _satisNameController.text = info.name;
          }
          if (info.resolvedCategory != null) {
            _satisCategory = info.resolvedCategory!;
          }
        }
        if (info.iconUrl != null && info.iconUrl!.isNotEmpty) {
          _satisIconUrl = info.iconUrl;
        }
        final targetPrice = info.purchaseDatePrice ?? info.currentPrice;
        if (!_isSatisPriceManual && targetPrice > 0) {
          _satisPriceController.text = _formatPrice(targetPrice);
        }
      }
    });
  }

  Future<void> _pickSatisDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (_satisEarliestDate == null && _selectedExistingAsset != null) {
      final info = await MarketDataService.fetchAssetData(
        category: _selectedExistingAsset!.category,
        symbol: _selectedExistingAsset!.symbol,
        purchaseDate: _satisDate,
      );
      if (info?.earliestDate != null) {
        _satisEarliestDate = info!.earliestDate;
      }
    }

    DateTime first = _satisEarliestDate ?? DateTime(2000, 1, 1);
    if (first.isAfter(today)) first = today;

    DateTime initial = _satisDate;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(today)) initial = today;

    if (!mounted) return;
    final picked = await _showCalendarPicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: today,
      primaryColor: AppTheme.profit,
    );
    if (picked != null) {
      setState(() => _satisDate = picked);
      if (_selectedExistingAsset != null) {
        _fetchSatisMarketPriceForDate(
          symbol: _selectedExistingAsset!.symbol,
          category: _selectedExistingAsset!.category,
          date: picked,
        );
      } else if (_isExternalSatisMode &&
          _satisSymbolController.text.trim().length >= 2) {
        _fetchSatisMarketPriceForDate(
          symbol: _satisSymbolController.text.trim(),
          category: _satisCategory,
          date: picked,
        );
      }
    }
  }

  void _saveTransaction() {
    if (_selectedType == TransactionType.alis && _isAlisTotalEditing) {
      _applyAlisTotal();
    } else if (_selectedType == TransactionType.satis && _isSatisTotalEditing) {
      _applySatisTotal();
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    if (_selectedType == TransactionType.alis) {
      final isModel = widget.portfolio.isModel;
      final alloc = _parseVal(_alisAllocationController.text);
      final cPrice = _parseVal(_alisCurrentPriceController.text);
      final pPrice = isModel
          ? (cPrice > 0 ? cPrice : 1.0)
          : _parseVal(_alisPurchasePriceController.text);
      final qty = isModel ? alloc : _parseVal(_alisQuantityController.text);

      final daily = _parseVal(_alisDailyChangeController.text);
      final weekly = _parseVal(_alisWeeklyChangeController.text);
      final monthly = _parseVal(_alisMonthlyChangeController.text);
      final threeMonthly = _parseVal(_alisThreeMonthlyChangeController.text);
      final sixMonthly = _parseVal(_alisSixMonthlyChangeController.text);
      final yearly = _parseVal(_alisYearlyChangeController.text);

      final debtName = _debtNameController.text.trim();
      final transactionName = widget.portfolio.isDebt && debtName.isNotEmpty
          ? debtName
          : _alisNameController.text.trim();
      final matchingDebtAsset = widget.portfolio.isDebt
          ? widget.portfolio.assets.cast<PortfolioAsset?>().firstWhere(
              (asset) =>
                  asset!.symbol.toUpperCase() ==
                      _alisSymbolController.text.trim().toUpperCase() &&
                  asset.name.toLowerCase() == transactionName.toLowerCase(),
              orElse: () => null,
            )
          : null;
      final tx = PortfolioTransaction(
        id: 'tx_${DateTime.now().millisecondsSinceEpoch}',
        portfolioId: widget.portfolio.id,
        type: TransactionType.alis,
        symbol: _alisSymbolController.text.trim().toUpperCase(),
        name: transactionName,
        category: _alisCategory,
        date: _alisDate,
        quantity: qty,
        price: pPrice,
        costPrice: pPrice,
        realizedProfit: 0,
        assetId: matchingDebtAsset?.id,
        currentPrice: cPrice > 0 ? cPrice : pPrice,
        targetAllocationPercent: isModel ? alloc : null,
        iconUrl: _alisIconUrl,
        dailyChangePercent: daily,
        weeklyChangePercent: weekly,
        monthlyChangePercent: monthly,
        threeMonthlyChangePercent: threeMonthly,
        sixMonthlyChangePercent: sixMonthly,
        yearlyChangePercent: yearly,
        withholdingTaxRate: widget.portfolio.isDebt ? 0 : null,
      );

      // Satış veya alış fark etmeksizin otomatik portföye yansıtılır
      widget.onSave(tx, true);
      Navigator.of(context).pop();
    } else {
      if (!_isExternalSatisMode && _selectedExistingAsset == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Lütfen satılacak bir varlık seçin.'),
            backgroundColor: AppTheme.loss,
          ),
        );
        return;
      }

      if (_isExternalSatisMode && _satisSymbolController.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Lütfen varlık sembolü veya adı girin.'),
            backgroundColor: AppTheme.loss,
          ),
        );
        return;
      }

      _clampSatisQuantity();

      final qty = _parseVal(_satisQuantityController.text);
      final price = _parseVal(_satisPriceController.text);

      if (_isExternalSatisMode) {
        final symbol = _satisSymbolController.text.trim().toUpperCase();
        final debtCustomName = _satisDebtNameController.text.trim();
        final resolvedName = widget.portfolio.isDebt && debtCustomName.isNotEmpty
            ? debtCustomName
            : (_satisNameController.text.trim().isNotEmpty
                  ? _satisNameController.text.trim()
                  : symbol);
        final manualCost = _parseVal(_satisCostController.text);
        final hasKnownCost = !widget.portfolio.isDebt && manualCost > 0;
        final cost = widget.portfolio.isDebt
            ? price
            : (hasKnownCost ? manualCost : 0.0);
        final realized = widget.portfolio.isDebt
            ? 0.0
            : (hasKnownCost ? (price - cost) * qty : 0.0);

        final tx = PortfolioTransaction(
          id: 'tx_${DateTime.now().millisecondsSinceEpoch}',
          portfolioId: widget.portfolio.id,
          type: TransactionType.satis,
          symbol: symbol,
          name: resolvedName,
          category: _satisCategory,
          date: _satisDate,
          quantity: qty,
          price: price,
          costPrice: cost,
          realizedProfit: realized,
          assetId: null,
          iconUrl: _satisIconUrl,
          withholdingTaxRate: widget.portfolio.isDebt
              ? 0
              : (_satisCategory == AssetCategory.fon
                    ? MarketDataService.defaultWithholdingTaxRate(
                        AssetCategory.fon,
                        resolvedName,
                        symbol,
                      )
                    : null),
        );

        widget.onSave(tx, true);
        Navigator.of(context).pop();
        return;
      }

      // FIFO mantığıyla en eski alımlardan başlayarak satış maliyeti ve gerçekleşen kâr hesaplanır
      final fifoEst = widget.portfolio.isDebt
          ? null
          : FifoCalculator.estimateSaleCost(
              widget.portfolio,
              _selectedExistingAsset!.symbol,
              qty,
              assetFallback: _selectedExistingAsset,
            );
      final cost = widget.portfolio.isDebt
          ? price
          : (fifoEst!.unitCost > 0
                ? fifoEst.unitCost
                : _selectedExistingAsset!.purchasePrice);

      final tx = PortfolioTransaction(
        id: 'tx_${DateTime.now().millisecondsSinceEpoch}',
        portfolioId: widget.portfolio.id,
        type: TransactionType.satis,
        symbol: _satisSymbolController.text.trim().toUpperCase(),
        name: _satisNameController.text.trim(),
        category: _selectedExistingAsset!.category,
        date: _satisDate,
        quantity: qty,
        price: price,
        costPrice: cost,
        realizedProfit: widget.portfolio.isDebt ? 0 : (price - cost) * qty,
        assetId: _selectedExistingAsset!.id,
        iconUrl: _satisIconUrl ?? _selectedExistingAsset!.iconUrl,
        withholdingTaxRate: widget.portfolio.isDebt
            ? 0
            : _selectedExistingAsset!.category == AssetCategory.fon
            ? _selectedExistingAsset!.effectiveWithholdingTaxRate
            : null,
      );

      // Satışta otomatik portföyden düşülür
      widget.onSave(tx, true);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final showTypeTabs = widget.allowSell && !widget.portfolio.isModel;
    final isAlis = !showTypeTabs || _selectedType == TransactionType.alis;
    final isMobile = MediaQuery.sizeOf(context).width < 600;
    final primaryActionColor = widget.portfolio.isDebt
        ? (isAlis ? AppColors.danger : AppColors.success)
        : (isAlis ? AppTheme.profit : AppTheme.loss);

    if (widget.isFullScreen) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.of(context).pop(),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: primaryActionColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  isAlis ? Icons.add_shopping_cart_rounded : Icons.sell_rounded,
                  color: primaryActionColor,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                widget.portfolio.isDebt
                    ? 'Borç İşlemi'
                    : (showTypeTabs ? 'İşlem Ekle' : 'Varlık Ekle'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
              child: _buildFormContent(context, isAlis, isMobile: true),
            ),
          ),
        ),
      );
    }

    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: isMobile ? 10 : 20,
        vertical: isMobile ? 10 : 16,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Form(
          key: _formKey,
          child: Padding(
            padding: EdgeInsets.all(isMobile ? 16 : 24),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildDesktopHeader(context, isAlis),
                  const SizedBox(height: 18),
                  _buildFormContent(context, isAlis, isMobile: isMobile),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopHeader(BuildContext context, bool isAlis) {
    final showTypeTabs = widget.allowSell && !widget.portfolio.isModel;
    final title = widget.portfolio.isDebt
        ? 'Borç İşlemi'
        : (showTypeTabs ? 'İşlem Ekle' : 'Varlık Ekle');
    final accent = widget.portfolio.isDebt
        ? (isAlis ? AppColors.danger : AppColors.success)
        : (isAlis ? AppTheme.profit : AppTheme.loss);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            isAlis ? Icons.add_shopping_cart_rounded : Icons.sell_rounded,
            color: accent,
            size: 24,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close_rounded, color: AppTheme.textMuted),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _buildFormContent(
    BuildContext context,
    bool isAlis, {
    required bool isMobile,
  }) {
    final showTypeTabs = widget.allowSell && !widget.portfolio.isModel;
    final addColor = widget.portfolio.isDebt
        ? AppColors.danger
        : AppTheme.profit;
    final removeColor = widget.portfolio.isDebt
        ? AppColors.success
        : AppTheme.loss;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTypeTabs) ...[
          // ÜST SEKME: ALIŞ (SOLDA) / SATIŞ (SAĞDA)
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.borderSubtle),
            ),
            child: Row(
              children: [
                // ALIŞ BUTONU (SOLDA)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      setState(() => _selectedType = TransactionType.alis);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: isAlis
                            ? addColor.withValues(alpha: 0.18)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: isAlis
                            ? Border.all(color: addColor, width: 1.2)
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.arrow_downward_rounded,
                            size: 16,
                            color: isAlis ? addColor : AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              widget.portfolio.isDebt ? 'Borç Ekle' : 'Alış',
                              style: TextStyle(
                                fontWeight: isAlis
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: isAlis
                                    ? addColor
                                    : AppTheme.textSecondary,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),

                // SATIŞ BUTONU (SAĞDA)
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      setState(() => _selectedType = TransactionType.satis);
                      if (_selectedExistingAsset != null) {
                        _fetchSatisMarketPriceForDate(
                          symbol: _selectedExistingAsset!.symbol,
                          category: _selectedExistingAsset!.category,
                          date: _satisDate,
                        );
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: !isAlis
                            ? removeColor.withValues(alpha: 0.18)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: !isAlis
                            ? Border.all(color: removeColor, width: 1.2)
                            : null,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.arrow_upward_rounded,
                            size: 16,
                            color: !isAlis
                                ? removeColor
                                : AppTheme.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              widget.portfolio.isDebt ? 'Borç Öde' : 'Satış',
                              style: TextStyle(
                                fontWeight: !isAlis
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: !isAlis
                                    ? removeColor
                                    : AppTheme.textSecondary,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
        ],

        // İÇERİK: ALIŞ EKRANI (Şu anki Varlık Ekle Ekranı Gibi)
        if (isAlis) ...[
          _buildAlisForm(),
        ] else ...[
          // İÇERİK: SATIŞ EKRANI (Portföyde Olan Varlıklar)
          _buildSatisForm(),
        ],

        const SizedBox(height: 24),

        // AKSİYON BUTONLARI (Mobilde tam genişlik, masaüstünde sağa hizalı)
        if (isMobile)
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    side: const BorderSide(color: AppTheme.borderSubtle),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text(
                    'İptal',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isAlis ? addColor : removeColor,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: _saveTransaction,
                  child: Text(
                    showTypeTabs
                        ? (widget.portfolio.isDebt
                              ? (isAlis ? 'Borcu Kaydet' : 'Ödemeyi Kaydet')
                              : (isAlis ? 'Alışı Kaydet' : 'Satışı Kaydet'))
                        : 'Varlığı Ekle',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          )
        else
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('İptal'),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isAlis ? addColor : removeColor,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                ),
                onPressed: _saveTransaction,
                child: Text(
                  showTypeTabs
                      ? (widget.portfolio.isDebt
                            ? (isAlis ? 'Borcu Kaydet' : 'Ödemeyi Kaydet')
                            : (isAlis ? 'Alışı Kaydet' : 'Satışı Kaydet'))
                      : 'Varlığı Ekle',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
      ],
    );
  }

  // ==========================================
  // ALIŞ FORMU (VARLIK EKLEME ARAYÜZÜ)
  // ==========================================
  Widget _buildAlisForm() {
    if (widget.portfolio.isModel) {
      return _buildModelAlisForm();
    }

    final pPrice = _parseVal(_alisPurchasePriceController.text);
    final qty = _parseVal(_alisQuantityController.text);
    final totalCost = pPrice * qty;
    final hasData = totalCost > 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Sembol ve Akıllı İsim Gösterimi
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: AssetLogo(
                iconUrl: _alisIconUrl,
                symbol: _alisHasSelectedAsset
                    ? _alisSymbolController.text.trim()
                    : '',
                name: _alisHasSelectedAsset
                    ? _alisNameController.text.trim()
                    : null,
                category: _alisCategory,
                size: 48,
                iconSize: 24,
                borderRadius: 12,
              ),
            ),
            Expanded(
              child: AssetSymbolAutocomplete(
                controller: _alisSymbolController,
                assetName: _alisNameController.text,
                isLoading: _isLoadingAlisMarketData,
                hintText: 'Varlık ara...',
                onChanged: _onAlisSymbolChanged,
                onSelected: _onAlisSuggestionSelected,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Varlık seçin veya sembol girin'
                    : null,
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),

        if (widget.portfolio.isDebt) ...[
          TextFormField(
            controller: _debtNameController,
            decoration: const InputDecoration(
              labelText: 'Borç Adı (Opsiyonel)',
              hintText: 'Örn: Kredi Kartı',
              prefixIcon: Icon(Icons.edit_note_rounded),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Alış Tarihi & Adet
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _pickAlisDate,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 18,
                        color: AppTheme.profit,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          Formatters.date(_alisDate),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _alisQuantityController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [TurkishNumberInputFormatter(maxDecimals: 6)],
                decoration: const InputDecoration(
                  labelText: 'Adet',
                  hintText: '0',
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Adet girin';
                  if (_parseVal(v) <= 0) return 'Geçerli miktar girin';
                  return null;
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Alış Fiyatı
        TextFormField(
          controller: _alisPurchasePriceController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [TurkishNumberInputFormatter(maxDecimals: 7)],
          onChanged: (val) {
            setState(() {
              _isAlisPurchasePriceManual = val.trim().isNotEmpty;
            });
          },
          decoration: InputDecoration(
            labelText: widget.portfolio.isDebt
                ? 'İşlem Tarihindeki Fiyat'
                : 'Alış Fiyatı',
            hintText: '0,00',
            prefixIcon: Icon(Icons.currency_lira_rounded),
          ),
          validator: (v) {
            if (v == null || v.trim().isEmpty) return 'Fiyat girin';
            if (_parseVal(v) <= 0) return 'Geçerli fiyat girin';
            return null;
          },
        ),
        const SizedBox(height: 14),

        // Toplam Maliyet Paneli (Ortalanmış & Hafif Yeşil Vurgu, Tıklanıp Düzenlenebilir)
        _buildEditableTotalCard(
          tapKey: const Key('alis_total_card'),
          inputKey: const Key('alis_total_input'),
          color: widget.portfolio.isDebt ? AppColors.danger : AppTheme.profit,
          currentTotal: totalCost,
          hasData: hasData,
          isEditing: _isAlisTotalEditing,
          controller: _alisTotalController,
          focusNode: _alisTotalFocusNode,
          onStartEdit: () {
            final prefill = hasData
                ? Formatters.formatPriceGrouped(
                    double.parse(totalCost.toStringAsFixed(2)),
                    maxDecimals: 2,
                  )
                : '';
            setState(() {
              _isAlisTotalEditing = true;
              _alisTotalController.value = TextEditingValue(
                text: prefill,
                selection: TextSelection(
                  baseOffset: 0,
                  extentOffset: prefill.length,
                ),
              );
            });
          },
          onApply: _applyAlisTotal,
        ),
      ],
    );
  }

  // ==========================================
  // MODEL PORTFÖY VARLIK EKLEME ARAYÜZÜ
  // (Yüzdelik Pay Odaklı ve Adetsiz)
  // ==========================================
  Widget _buildModelAlisForm() {
    final alloc = _parseVal(_alisAllocationController.text);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Sembol ve Akıllı İsim Gösterimi
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: AssetLogo(
                iconUrl: _alisIconUrl,
                symbol: _alisHasSelectedAsset
                    ? _alisSymbolController.text.trim()
                    : '',
                name: _alisHasSelectedAsset
                    ? _alisNameController.text.trim()
                    : null,
                category: _alisCategory,
                size: 48,
                iconSize: 24,
                borderRadius: 12,
              ),
            ),
            Expanded(
              child: AssetSymbolAutocomplete(
                controller: _alisSymbolController,
                assetName: _alisNameController.text,
                isLoading: _isLoadingAlisMarketData,
                hintText: 'Varlık ara...',
                onChanged: _onAlisSymbolChanged,
                onSelected: _onAlisSuggestionSelected,
                validator: (v) => (v == null || v.trim().isEmpty)
                    ? 'Varlık seçin veya sembol girin'
                    : null,
              ),
            ),
          ],
        ),

        const SizedBox(height: 14),

        // Alış Tarihi & Yüzdelik Pay (%)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: InkWell(
                onTap: _pickAlisDate,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 18,
                        color: AppTheme.profit,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Alış Tarihi',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppTheme.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              Formatters.date(_alisDate),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _alisAllocationController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [TurkishNumberInputFormatter(maxDecimals: 2)],
                decoration: InputDecoration(
                  labelText: 'Yüzdelik Pay (%)',
                  hintText: 'Örn: 25',
                  prefixIcon: const Icon(Icons.percent_rounded, size: 20),
                  helperText:
                      'Kalan Pay: %${_formatNumber(_remainingAllocation)}',
                  helperStyle: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textMuted,
                  ),
                ),
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Pay yüzdesi girin';
                  final val = _parseVal(v);
                  if (val <= 0) return '0\'dan büyük olmalı';
                  if (val > 100) return 'Maksimum %100 olabilir';
                  if (val > _remainingAllocation + 0.000000001) {
                    return 'Toplam pay %100’ü aşamaz';
                  }
                  return null;
                },
              ),
            ),
          ],
        ),

        const SizedBox(height: 10),

        // Hızlı Yüzde Çipleri
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final pct in [5, 10, 20, 25, 50])
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  final next = pct.toDouble().clamp(0.0, _remainingAllocation);
                  setState(() {
                    _alisAllocationController.text = _formatNumber(next);
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLight,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.borderSubtle),
                  ),
                  child: Text(
                    '%$pct',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ),
              ),
            if (_remainingAllocation > 0)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  setState(() {
                    _alisAllocationController.text = _formatNumber(
                      _remainingAllocation,
                    );
                  });
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppTheme.primary.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    'Kalanı Doldur (%${_formatNumber(_remainingAllocation)})',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primaryLight,
                    ),
                  ),
                ),
              ),
          ],
        ),

        const SizedBox(height: 14),

        // Model Portföy Payı Kartı (Ortalanmış & Yeşil Vurgu)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppTheme.profit.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.profit.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'Model Portföy Payı',
                style: TextStyle(
                  fontSize: 12,
                  color: AppTheme.profit.withValues(alpha: 0.85),
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                alloc > 0 ? '%${_formatNumber(alloc)}' : '%0',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.profit,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ==========================================
  // SATIŞ VARLIK SEÇİCİ BOTTOM SHEET
  // ==========================================
  void _showSatisAssetPicker(BuildContext context) {
    final assets = widget.portfolio.assets;
    if (assets.isEmpty) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      isScrollControlled: true,
      builder: (ctx) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.75,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 16, 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        widget.portfolio.isDebt
                            ? 'Ödenecek Borcu Seçin'
                            : 'Satılacak Varlığı Seçin',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        color: AppTheme.textMuted,
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                const Divider(color: AppTheme.borderSubtle, height: 1),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: assets.length,
                    separatorBuilder: (_, _) => const Divider(
                      color: AppTheme.borderSubtle,
                      height: 1,
                      indent: 68,
                    ),
                    itemBuilder: (context, index) {
                      final a = assets[index];
                      final isSelected = _selectedExistingAsset?.id == a.id;
                      return InkWell(
                        onTap: () {
                          Navigator.of(ctx).pop();
                          _selectExistingAsset(a);
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              AssetLogo(
                                iconUrl: a.iconUrl,
                                symbol: a.symbol,
                                name: a.name,
                                category: a.category,
                                size: 40,
                                iconSize: 20,
                                borderRadius: 10,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          a.symbol,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 1.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: a.category.color.withValues(
                                              alpha: 0.15,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            a.category.displayName,
                                            style: TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w700,
                                              color: a.category.color,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      a.name,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppTheme.textSecondary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              if (isSelected) ...[
                                const SizedBox(width: 8),
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 18,
                                  color: AppTheme.profit,
                                ),
                              ],
                              if (widget.portfolio.isDebt) ...[
                                const SizedBox(width: 8),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '${_formatNumber(a.quantity)} Adet',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      '-${Formatters.currency(a.currentValue)}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.danger,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const Divider(color: AppTheme.borderSubtle, height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: BorderSide(
                          color: AppTheme.primaryLight.withValues(alpha: 0.45),
                        ),
                        foregroundColor: AppTheme.primaryLight,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        _enterExternalSatisMode();
                      },
                      icon: const Icon(Icons.search_rounded, size: 18),
                      label: Text(
                        widget.portfolio.isDebt
                            ? 'Listede Yok — Borç / Varlık Ara'
                            : 'Listede Yok — Varlık Ara',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // SATIŞ FORMU (PORTFÖYDE OLANLARDAN SATIŞ)
  // ==========================================
  Widget _buildSatisForm() {
    final satisQty = _parseVal(_satisQuantityController.text);
    final satisPrice = _parseVal(_satisPriceController.text);
    final deductTax =
        !widget.portfolio.isDebt && _deductWithholdingTax(context);

    final double totalSatisRevenue = satisQty * satisPrice;
    final bool hasData = satisQty > 0 && satisPrice > 0;

    double displaySatisTotal = totalSatisRevenue;
    if (deductTax &&
        hasData &&
        _selectedExistingAsset != null &&
        _selectedExistingAsset!.category == AssetCategory.fon &&
        _selectedExistingAsset!.effectiveWithholdingTaxRate > 0) {
      final fifoEst = FifoCalculator.estimateSaleCost(
        widget.portfolio,
        _selectedExistingAsset!.symbol,
        satisQty,
        assetFallback: _selectedExistingAsset,
      );
      final costPerUnit = fifoEst.unitCost > 0
          ? fifoEst.unitCost
          : _selectedExistingAsset!.purchasePrice;
      final grossProfit = (satisPrice - costPerUnit) * satisQty;
      if (grossProfit > 0) {
        final estimatedTax =
            grossProfit *
            (_selectedExistingAsset!.effectiveWithholdingTaxRate / 100);
        displaySatisTotal = totalSatisRevenue - estimatedTax;
      }
    } else if (deductTax &&
        hasData &&
        _isExternalSatisMode &&
        _satisCategory == AssetCategory.fon) {
      final manualCost = _parseVal(_satisCostController.text);
      if (manualCost > 0 && satisPrice > manualCost) {
        final grossProfit = (satisPrice - manualCost) * satisQty;
        final rate = MarketDataService.defaultWithholdingTaxRate(
          AssetCategory.fon,
          _satisNameController.text.trim(),
          _satisSymbolController.text.trim(),
        );
        if (rate > 0) {
          displaySatisTotal = totalSatisRevenue - (grossProfit * (rate / 100));
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_isExternalSatisMode) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.portfolio.isDebt
                    ? 'Harici Borç / Varlık Ara'
                    : 'Harici Varlık Ara',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
              if (widget.portfolio.assets.isNotEmpty)
                TextButton.icon(
                  onPressed: _exitExternalSatisMode,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.list_rounded, size: 16),
                  label: const Text(
                    'Listeden Seç',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: AssetLogo(
                  iconUrl: _satisIconUrl,
                  symbol: _satisHasSelectedExternalAsset
                      ? _satisSymbolController.text.trim()
                      : '',
                  name: _satisHasSelectedExternalAsset
                      ? _satisNameController.text.trim()
                      : null,
                  category: _satisCategory,
                  size: 48,
                  iconSize: 24,
                  borderRadius: 12,
                ),
              ),
              Expanded(
                child: AssetSymbolAutocomplete(
                  controller: _satisSymbolController,
                  assetName: _satisNameController.text,
                  isLoading: _isLoadingSatisMarketData,
                  hintText: 'Varlık ara...',
                  onChanged: _onSatisSymbolChanged,
                  onSelected: _onSatisSuggestionSelected,
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Varlık seçin veya sembol girin'
                      : null,
                ),
              ),
            ],
          ),
          if (widget.portfolio.isDebt) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _satisDebtNameController,
              decoration: const InputDecoration(
                labelText: 'Borç Adı (Opsiyonel)',
                hintText: 'Örn: Kredi Kartı',
                prefixIcon: Icon(Icons.edit_note_rounded),
              ),
            ),
          ],
          const SizedBox(height: 14),
        ] else ...[
          // PORTFÖYDEKİ MEVCUT VARLIKLARDAN SEÇİM (Tıklanabilir Modern Kart)
          Text(
            widget.portfolio.isDebt ? 'Ödenecek Borç' : 'Portföydeki Varlık',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: () => _showSatisAssetPicker(context),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 52,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: AppTheme.surfaceLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderSubtle),
              ),
              child: Row(
                children: [
                  if (_selectedExistingAsset != null) ...[
                    AssetLogo(
                      iconUrl: _satisIconUrl,
                      symbol: _satisSymbolController.text.trim(),
                      name: _satisNameController.text.trim(),
                      category:
                          _selectedExistingAsset?.category ?? AssetCategory.fon,
                      size: 34,
                      iconSize: 18,
                      borderRadius: 8,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: _satisSymbolController.text.trim(),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (_satisNameController.text.trim().isNotEmpty)
                              TextSpan(
                                text: '   ${_satisNameController.text.trim()}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.normal,
                                  color: AppColors.textSecondary.withValues(
                                    alpha: 0.85,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ] else ...[
                  const Icon(
                    Icons.account_balance_wallet_outlined,
                    size: 20,
                    color: AppTheme.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.portfolio.isDebt
                          ? 'Borç Seç'
                          : 'Portföyden satılacak varlığı seçin...',
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ),
                ],
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppTheme.textMuted,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // TOPLAM ADET & TOPLAM FİYAT BİLGİ KUTUCUĞU
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppTheme.surfaceLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.borderSubtle),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.portfolio.isDebt ? 'Kalan Adet' : 'Toplam Adet',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _selectedExistingAsset != null
                          ? '${_formatNumber(_selectedExistingAsset!.quantity)} Adet'
                          : '-',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Container(
                height: 24,
                width: 1,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                color: AppTheme.borderSubtle,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.portfolio.isDebt
                          ? 'Güncel TL Borcu'
                          : 'Toplam Fiyat',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _selectedExistingAsset != null
                          ? Formatters.currency(
                              deductTax
                                  ? _selectedExistingAsset!.netCurrentValue
                                  : (_selectedExistingAsset!.quantity *
                                        _selectedExistingAsset!.currentPrice),
                            )
                          : '-',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: widget.portfolio.isDebt
                            ? AppColors.danger
                            : AppTheme.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ],

        // Satış Tarihi & Adet
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: _pickSatisDate,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: 52,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderSubtle),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 18,
                        color: AppTheme.loss,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          Formatters.date(_satisDate),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                focusNode: _satisQuantityFocusNode,
                controller: _satisQuantityController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [TurkishNumberInputFormatter(maxDecimals: 6)],
                decoration: const InputDecoration(
                  labelText: 'Adet',
                  hintText: '0',
                ),
                onFieldSubmitted: (_) => _clampSatisQuantity(),
                onEditingComplete: _clampSatisQuantity,
                validator: (v) {
                  if (!_isExternalSatisMode && _selectedExistingAsset == null) {
                    return 'Önce varlık seçin';
                  }
                  final val = _parseVal(v ?? '');
                  if (val <= 0) return 'Miktar girin';
                  if (!_isExternalSatisMode &&
                      val > _selectedExistingAsset!.quantity) {
                    return 'Mevcut adetten fazla satılamaz';
                  }
                  return null;
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Satış Fiyatı
        TextFormField(
          controller: _satisPriceController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [TurkishNumberInputFormatter(maxDecimals: 7)],
          onChanged: (val) {
            setState(() {
              _isSatisPriceManual = val.trim().isNotEmpty;
            });
          },
          decoration: const InputDecoration(
            labelText: 'Satış Fiyatı',
            hintText: '0,00',
            prefixIcon: Icon(Icons.currency_lira_rounded),
          ),
          validator: (v) =>
              _parseVal(v ?? '') <= 0 ? 'Geçerli fiyat girin' : null,
        ),
        if (_isExternalSatisMode && !widget.portfolio.isDebt) ...[
          const SizedBox(height: 14),
          TextFormField(
            controller: _satisCostController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [TurkishNumberInputFormatter(maxDecimals: 7)],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Alış Maliyeti (Opsiyonel)',
              hintText: 'Bilinmiyorsa boş bırakın (K/Z: 0)',
              prefixIcon: Icon(Icons.account_balance_wallet_outlined),
            ),
          ),
        ],
        const SizedBox(height: 14),

        // Toplam Satış Tutarı Paneli (Ortalanmış & Hafif Kırmızı Vurgu, Tıklanıp Düzenlenebilir)
        _buildEditableTotalCard(
          tapKey: const Key('satis_total_card'),
          inputKey: const Key('satis_total_input'),
          color: AppTheme.loss,
          currentTotal: displaySatisTotal,
          hasData: hasData,
          isEditing: _isSatisTotalEditing,
          controller: _satisTotalController,
          focusNode: _satisTotalFocusNode,
          onStartEdit: () {
            final prefill = hasData
                ? Formatters.formatPriceGrouped(
                    double.parse(displaySatisTotal.toStringAsFixed(2)),
                    maxDecimals: 2,
                  )
                : '';
            setState(() {
              _isSatisTotalEditing = true;
              _satisTotalController.value = TextEditingValue(
                text: prefill,
                selection: TextSelection(
                  baseOffset: 0,
                  extentOffset: prefill.length,
                ),
              );
            });
          },
          onApply: _applySatisTotal,
        ),
      ],
    );
  }
}
