import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../models/asset_category.dart';
import '../models/portfolio.dart';
import '../models/portfolio_asset.dart';
import '../models/portfolio_transaction.dart';
import '../models/return_mode.dart';
import '../services/asset_catalog_service.dart';
import '../services/inflation_service.dart';
import '../services/market_data_service.dart';
import '../services/storage_service.dart';
import '../utils/fifo_calculator.dart';
import '../features/auth_gate/services/auth_gate_service.dart';

class PortfolioProvider extends ChangeNotifier {
  final StorageService _storageService = StorageService();
  final AuthService _authService = AuthService();
  final FirestoreService _firestoreService = FirestoreService();
  StreamSubscription<User?>? _authSubscription;
  StreamSubscription<List<Portfolio>>? _portfoliosSubscription;
  StreamSubscription<Map<String, dynamic>?>? _settingsSubscription;
  bool _isLiveConnected = false;
  bool _isSyncing = false;
  DateTime? _lastSyncTime;
  String? _syncError;

  List<Portfolio> _portfolios = [];
  bool _isLoading = true;
  bool _isRefreshing = false;
  AssetCategory? _selectedCategoryFilter;
  bool _showNetValues = false;
  ReturnCalculationMode _returnMode = ReturnCalculationMode.brut;
  Map<String, double> _assetInflationRates = {};
  double _latestAnnualInflation = 0.0;
  PeriodInflationData? _periodInflation;
  bool _isLoadingInflation = false;

  bool get isRefreshing => _isRefreshing;
  bool get showNetValues => _showNetValues;

  /// Net ve Reel modlarda stopaj düşülmüş gerçek tutarların gösterilmesi
  bool get deductWithholdingTax => _returnMode != ReturnCalculationMode.brut;
  ReturnCalculationMode get returnMode => _returnMode;
  Map<String, double> get assetInflationRates => _assetInflationRates;
  double get latestAnnualInflation => _latestAnnualInflation;
  PeriodInflationData? get periodInflation => _periodInflation;
  bool get isLoadingInflation => _isLoadingInflation;
  User? get currentUser => _authService.currentUser;
  bool get isSignedIn => _authService.isSignedIn;
  bool get isSyncing => _isSyncing;
  DateTime? get lastSyncTime => _lastSyncTime;
  String? get syncError => _syncError;
  bool get isLiveConnected => _isLiveConnected && isSignedIn;

  double getAssetInflation(String assetId) =>
      _assetInflationRates[assetId] ?? 0.0;

  List<Portfolio> get portfolios {
    if (_selectedCategoryFilter == null) {
      return _portfolios;
    }
    return _portfolios.where((portfolio) {
      return portfolio.assets.any((a) => a.category == _selectedCategoryFilter);
    }).toList();
  }

  List<Portfolio> get rawPortfolios => _portfolios;
  bool get isLoading => _isLoading;
  AssetCategory? get selectedCategoryFilter => _selectedCategoryFilter;

  List<Portfolio> get visiblePortfolios =>
      _portfolios.where((p) => p.isVisible).toList();

  List<Portfolio> get visibleStandardPortfolios =>
      visiblePortfolios.where((p) => p.isStandard).toList();

  List<Portfolio> get visibleDebtPortfolios =>
      visiblePortfolios.where((p) => p.isDebt).toList();

  // Yalnızca görünür canlı portföylerin toplam varlık değeri
  double get grandTotalAssetsValue =>
      visibleStandardPortfolios.fold(0.0, (sum, p) => sum + p.totalValue);

  double get grandTotalDebt =>
      visibleDebtPortfolios.fold(0.0, (sum, p) => sum + p.totalDebt);

  double get grandTotalValue => grandTotalAssetsValue - grandTotalDebt;

  double get grandTotalCost =>
      visibleStandardPortfolios.fold(0.0, (sum, p) => sum + p.totalCost);

  double get grandTotalProfit =>
      grandTotalAssetsValue - grandTotalCost;

  double get grandTotalWithholdingTax => visibleStandardPortfolios.fold(
    0.0,
    (sum, p) => sum + p.totalWithholdingTax,
  );

  double get grandTotalNetProfit => grandTotalProfit - grandTotalWithholdingTax;

  double get grandTotalRealizedProfit =>
      visibleStandardPortfolios.fold(0.0, (sum, p) => sum + p.realizedProfit);

  double get grandTotalRealizedWithholdingTax => visibleStandardPortfolios.fold(
    0.0,
    (sum, p) => sum + p.realizedWithholdingTax,
  );

  double get grandTotalNetRealizedProfit => visibleStandardPortfolios.fold(
    0.0,
    (sum, p) => sum + p.netRealizedProfit,
  );

  double get grandTotalProfitPercent =>
      grandTotalCost > 0 ? (grandTotalProfit / grandTotalCost) * 100 : 0.0;

  double get grandTotalNetProfitPercent =>
      grandTotalCost > 0 ? (grandTotalNetProfit / grandTotalCost) * 100 : 0.0;

  double get grandTotalNetValue =>
      grandTotalAssetsValue - grandTotalWithholdingTax - grandTotalDebt;

  // Enflasyona göre düzeltilmiş genel toplamlar (Reel Getiri)
  double get grandTotalRealCost => visibleStandardPortfolios.fold(
    0.0,
    (sum, p) => sum + p.realCost(_assetInflationRates),
  );

  double get grandTotalRealProfit =>
      visibleStandardPortfolios.fold(
        0.0,
        (sum, p) => sum + p.realTotalProfit(_assetInflationRates),
      );

  double get grandTotalRealProfitPercent {
    final cost = grandTotalRealCost;
    if (cost <= 0) return 0.0;
    return (grandTotalRealProfit / cost) * 100.0;
  }

  // Seçili getiri moduna duyarlı genel gösterim değerleri
  double get displayGrandTotalValue {
    switch (_returnMode) {
      case ReturnCalculationMode.brut:
        return grandTotalValue;
      case ReturnCalculationMode.net:
      case ReturnCalculationMode.reel:
        return grandTotalNetValue;
    }
  }

  double get displayGrandTotalProfit {
    switch (_returnMode) {
      case ReturnCalculationMode.brut:
        return grandTotalProfit;
      case ReturnCalculationMode.net:
      case ReturnCalculationMode.reel:
        return grandTotalNetProfit;
    }
  }

  double get displayGrandTotalProfitPercent {
    switch (_returnMode) {
      case ReturnCalculationMode.brut:
        return grandTotalProfitPercent;
      case ReturnCalculationMode.net:
        return grandTotalNetProfitPercent;
      case ReturnCalculationMode.reel:
        return grandTotalRealProfitPercent;
    }
  }

  int get grandTotalAssetCount =>
      visiblePortfolios.fold(0, (sum, p) => sum + p.assetCount);

  int get grandTotalFundCount =>
      visiblePortfolios.fold(0, (sum, p) => sum + p.fundCount);

  bool _matchesAsset(
    Portfolio portfolio,
    PortfolioAsset asset,
    PortfolioTransaction transaction,
  ) {
    if (transaction.assetId != null && transaction.assetId == asset.id) {
      return true;
    }
    if (asset.symbol.toUpperCase() != transaction.symbol.toUpperCase()) {
      return false;
    }
    if (!portfolio.isDebt) return true;
    return asset.name.trim().toLowerCase() ==
        transaction.name.trim().toLowerCase();
  }

  PortfolioProvider() {
    _initAuthListener();
    loadData();
  }

  void _initAuthListener() {
    _authSubscription = _authService.authStateChanges.listen((user) async {
      if (user != null) {
        await syncWithCloud();
        _startRealtimeSubscriptions(user.uid);
      } else {
        _cancelRealtimeSubscriptions();
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    _cancelRealtimeSubscriptions();
    super.dispose();
  }

  Future<void> _persistPortfolios() async {
    await _storageService.savePortfolios(_portfolios);
    final user = _authService.currentUser;
    if (user != null && _firestoreService.isFirebaseAvailable) {
      try {
        await _firestoreService.savePortfolios(user.uid, _portfolios);
        _lastSyncTime = DateTime.now();
        _syncError = null;
        notifyListeners();
      } catch (e) {
        debugPrint('Bulut senkronizasyon hatası: $e');
        _syncError = 'Bulut senkronizasyon hatası: $e';
        notifyListeners();
      }
    }
  }

  Future<void> signInWithGoogle() async {
    try {
      _isSyncing = true;
      _syncError = null;
      notifyListeners();
      final userCred = await _authService.signInWithGoogle();
      if (userCred?.user != null) {
        final user = userCred!.user!;
        await _firestoreService.markUserApproved(user);
        await AuthGateService.instance.unlockByGoogleUser(user.uid);
        await syncWithCloud();
        _startRealtimeSubscriptions(user.uid);
      }
    } catch (e) {
      _syncError = e.toString();
      notifyListeners();
      rethrow;
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    try {
      _cancelRealtimeSubscriptions();
      _syncError = null;
      await _authService.signOut();
      await AuthGateService.instance.clearGoogleApproval();
      notifyListeners();
    } catch (e) {
      _syncError = e.toString();
      notifyListeners();
      rethrow;
    }
  }

  Future<void> syncWithCloud() async {
    final user = _authService.currentUser;
    if (user == null || !_firestoreService.isFirebaseAvailable) return;

    // Veritabanında kullanıcıyı onaylı olarak kaydet ve kapıyı aç
    await _firestoreService.markUserApproved(user);
    await AuthGateService.instance.unlockByGoogleUser(user.uid);

    _isSyncing = true;
    _syncError = null;
    notifyListeners();

    try {
      final cloudPortfolios = await _firestoreService.loadPortfolios(user.uid);

      if (cloudPortfolios.isNotEmpty) {
        final cloudIds = cloudPortfolios.map((p) => p.id).toSet();
        final localOnly = _portfolios
            .where((p) => !cloudIds.contains(p.id))
            .toList();
        if (localOnly.isNotEmpty) {
          _portfolios = [...cloudPortfolios, ...localOnly];
          await _firestoreService.savePortfolios(user.uid, _portfolios);
        } else {
          _portfolios = cloudPortfolios;
        }
        _portfolios.sort((a, b) {
          if (a.sortIndex != b.sortIndex) {
            return a.sortIndex.compareTo(b.sortIndex);
          }
          return b.createdAt.compareTo(a.createdAt);
        });
        await _storageService.savePortfolios(_portfolios);
        _backfillMissingAssetIcons();
      } else if (_portfolios.isNotEmpty) {
        for (int i = 0; i < _portfolios.length; i++) {
          if (_portfolios[i].sortIndex != i) {
            _portfolios[i] = _portfolios[i].copyWith(sortIndex: i);
          }
        }
        await _firestoreService.savePortfolios(user.uid, _portfolios);
      }

      final cloudSettings = await _firestoreService.loadSettings(user.uid);
      if (cloudSettings != null) {
        final modeStr = cloudSettings['returnCalculationMode'] as String?;
        if (modeStr != null) {
          _returnMode = ReturnCalculationMode.values.firstWhere(
            (e) => e.name == modeStr,
            orElse: () => _returnMode,
          );
        }
        if (cloudSettings.containsKey('showNetValuesWithholdingTax')) {
          _showNetValues = cloudSettings['showNetValuesWithholdingTax'] as bool;
        }
      } else {
        await _firestoreService.saveSettings(user.uid, {
          'returnCalculationMode': _returnMode.name,
          'showNetValuesWithholdingTax': _showNetValues,
        });
      }

      _lastSyncTime = DateTime.now();
      _isLiveConnected = true;
    } catch (e) {
      debugPrint('Bulut senkronizasyon hatası: $e');
      _syncError = 'Senkronizasyon hatası: $e';
    } finally {
      _isSyncing = false;
      notifyListeners();
    }
  }

  /// Canlı Firestore portföy ve ayar dinleyicilerini başlatır
  void _startRealtimeSubscriptions(String uid) {
    _cancelRealtimeSubscriptions();

    _portfoliosSubscription = _firestoreService
        .portfoliosStream(uid)
        .listen(
          (cloudPortfolios) {
            _onPortfoliosSnapshot(cloudPortfolios);
          },
          onError: (e) {
            debugPrint('Canlı portföy akışında hata: $e');
            _isLiveConnected = false;
            _syncError = 'Canlı bağlantı hatası: $e';
            notifyListeners();
          },
        );

    _settingsSubscription = _firestoreService
        .settingsStream(uid)
        .listen(
          (cloudSettings) {
            _onSettingsSnapshot(cloudSettings);
          },
          onError: (e) {
            debugPrint('Canlı ayar akışında hata: $e');
          },
        );

    _isLiveConnected = true;
    notifyListeners();
  }

  /// Canlı Firestore dinleyicilerini durdurur
  void _cancelRealtimeSubscriptions() {
    _portfoliosSubscription?.cancel();
    _portfoliosSubscription = null;
    _settingsSubscription?.cancel();
    _settingsSubscription = null;
    _isLiveConnected = false;
  }

  /// Buluttan anlık portföy verisi geldiğinde tetiklenir
  void _onPortfoliosSnapshot(List<Portfolio> cloudPortfolios) {
    if (_isSyncing) return;

    final mergedPortfolios = <Portfolio>[];
    for (final cp in cloudPortfolios) {
      final existingPortfolio = _portfolios.firstWhere(
        (p) => p.id == cp.id,
        orElse: () => cp,
      );

      final updatedAssets = cp.assets.map((asset) {
        final localAsset = existingPortfolio.assets.firstWhere(
          (a) => a.id == asset.id,
          orElse: () => asset,
        );

        // Fiyat koruması: Buluttan gelen 0 ise ama yerelde piyasa fiyatı çekilmişse koru
        if (asset.currentPrice <= 0 && localAsset.currentPrice > 0) {
          return asset.copyWith(
            currentPrice: localAsset.currentPrice,
            iconUrl: asset.iconUrl ?? localAsset.iconUrl,
            dailyChangePercent: localAsset.dailyChangePercent,
            weeklyChangePercent: localAsset.weeklyChangePercent,
            monthlyChangePercent: localAsset.monthlyChangePercent,
            threeMonthlyChangePercent: localAsset.threeMonthlyChangePercent,
            sixMonthlyChangePercent: localAsset.sixMonthlyChangePercent,
            yearlyChangePercent: localAsset.yearlyChangePercent,
          );
        }
        return asset;
      }).toList();

      mergedPortfolios.add(cp.copyWith(assets: updatedAssets));
    }

    // Portföyleri öncelikle sortIndex'e göre, eşitlik durumunda oluşturulma tarihine göre sırala
    mergedPortfolios.sort((a, b) {
      if (a.sortIndex != b.sortIndex) {
        return a.sortIndex.compareTo(b.sortIndex);
      }
      return b.createdAt.compareTo(a.createdAt);
    });

    _portfolios = mergedPortfolios;
    _lastSyncTime = DateTime.now();
    _syncError = null;
    _isLiveConnected = true;

    _storageService.savePortfolios(_portfolios);
    _backfillMissingAssetIcons();

    if (_returnMode == ReturnCalculationMode.reel) {
      refreshInflationData();
    }

    notifyListeners();
  }

  /// Buluttan anlık ayar verisi geldiğinde tetiklenir
  void _onSettingsSnapshot(Map<String, dynamic>? cloudSettings) {
    if (cloudSettings == null) return;
    bool changed = false;

    final modeStr = cloudSettings['returnCalculationMode'] as String?;
    if (modeStr != null) {
      final newMode = ReturnCalculationMode.values.firstWhere(
        (e) => e.name == modeStr,
        orElse: () => _returnMode,
      );
      if (newMode != _returnMode) {
        _returnMode = newMode;
        changed = true;
      }
    }

    if (cloudSettings.containsKey('showNetValuesWithholdingTax')) {
      final newNet = cloudSettings['showNetValuesWithholdingTax'] as bool;
      if (newNet != _showNetValues) {
        _showNetValues = newNet;
        changed = true;
      }
    }

    if (changed) {
      _storageService.saveSettings({
        'returnCalculationMode': _returnMode.name,
        'showNetValuesWithholdingTax': _showNetValues,
      });
      if (_returnMode == ReturnCalculationMode.reel) {
        refreshInflationData();
      }
      notifyListeners();
    }
  }

  Future<void> loadData() async {
    _isLoading = true;
    notifyListeners();

    final settings = await _storageService.loadSettings();
    final modeStr = settings['returnCalculationMode'] as String?;
    if (modeStr != null) {
      _returnMode = ReturnCalculationMode.values.firstWhere(
        (e) => e.name == modeStr,
        orElse: () => ReturnCalculationMode.brut,
      );
    } else {
      final netVal = settings['showNetValuesWithholdingTax'] ?? false;
      _returnMode = netVal
          ? ReturnCalculationMode.net
          : ReturnCalculationMode.brut;
    }
    _showNetValues = _returnMode == ReturnCalculationMode.net;

    await MarketDataService.ensureLogoCacheLoaded();
    _portfolios = await _storageService.loadPortfolios();
    _portfolios.sort((a, b) {
      if (a.sortIndex != b.sortIndex) {
        return a.sortIndex.compareTo(b.sortIndex);
      }
      return b.createdAt.compareTo(a.createdAt);
    });
    _backfillMissingAssetIcons();
    if (_returnMode == ReturnCalculationMode.reel) {
      refreshInflationData();
    }
    _isLoading = false;
    notifyListeners();
  }

  Future<void> setReturnMode(ReturnCalculationMode mode) async {
    if (_returnMode == mode) return;
    _returnMode = mode;
    _showNetValues = mode == ReturnCalculationMode.net;
    notifyListeners();

    await _storageService.saveSettings({
      'returnCalculationMode': _returnMode.name,
      'showNetValuesWithholdingTax': _showNetValues,
    });

    final user = _authService.currentUser;
    if (user != null && _firestoreService.isFirebaseAvailable) {
      _firestoreService.saveSettings(user.uid, {
        'returnCalculationMode': _returnMode.name,
        'showNetValuesWithholdingTax': _showNetValues,
      });
    }

    if (_returnMode == ReturnCalculationMode.reel) {
      await refreshInflationData();
    }
  }

  Future<void> refreshInflationData() async {
    _isLoadingInflation = true;
    notifyListeners();

    try {
      await InflationService.ensureCacheLoaded();
      _periodInflation = await InflationService.getPeriodInflationRates(
        forceRefresh: true,
      );
      _latestAnnualInflation =
          _periodInflation?.yearly ??
          await InflationService.getLatestAnnualInflation();

      final rates = <String, double>{};
      for (final portfolio in _portfolios) {
        if (portfolio.isDebt) continue;
        for (final asset in portfolio.assets) {
          final fifo = FifoCalculator.calculate(
            portfolio,
            asset.symbol,
            assetFallback: asset,
          );
          DateTime buyDate = asset.purchaseDate;
          if (fifo.activeLots.isNotEmpty) {
            buyDate = fifo.activeLots.first.date;
          }
          final rate = await InflationService.getInflationSince(buyDate);
          rates[asset.id] = rate;
        }
      }
      _assetInflationRates = rates;
    } catch (_) {
    } finally {
      _isLoadingInflation = false;
      notifyListeners();
    }
  }

  Future<void> setShowNetValues(bool value) async {
    await setReturnMode(
      value ? ReturnCalculationMode.net : ReturnCalculationMode.brut,
    );
  } /*

    notifyListeners();


    });
  }

  */

  void _backfillMissingAssetIcons() {
    bool hasChanges = false;
    final updatedPortfolios = <Portfolio>[];

    for (final portfolio in _portfolios) {
      final updatedAssets = <PortfolioAsset>[];
      for (var asset in portfolio.assets) {
        // GPN veya bilinen TEFAS fonlarının yabancı hisse isimleriyle bozulmasını düzelt (Self-healing)
        if (asset.category == AssetCategory.fon) {
          final curated = AssetCatalogService.findCurated(
            asset.symbol,
            AssetCategory.fon,
          );
          if (curated != null && curated.category == AssetCategory.fon) {
            final isCorrupted =
                asset.name.toLowerCase().contains('global payments') ||
                (asset.symbol.toUpperCase() == 'GPN' &&
                    !asset.name.toLowerCase().contains('garanti'));
            if (isCorrupted && !portfolio.isDebt) {
              asset = asset.copyWith(
                name: curated.name,
                iconUrl: curated.iconUrl ?? asset.iconUrl,
              );
              hasChanges = true;
            }
          }
        } else if (asset.category == AssetCategory.hisse &&
            asset.symbol.toUpperCase() == 'GPN') {
          // Global Payments hissesinin Garanti logosu almasını düzelt
          if (asset.iconUrl == null || asset.iconUrl!.contains('garanti')) {
            asset = asset.copyWith(
              iconUrl:
                  'https://s3-symbol-logo.tradingview.com/global-payments.svg',
            );
            MarketDataService.cacheLogo(
              asset.symbol,
              AssetCategory.hisse,
              asset.iconUrl!,
            );
            hasChanges = true;
          }
        }

        // Kuveyt Türk fonlarına yanlışlıkla Albaraka logosu atanmışsa düzelt
        final isKuveyt =
            asset.symbol.toUpperCase() == 'KUT' ||
            asset.name.toLowerCase().contains('kuveyt');
        if (isKuveyt &&
            (asset.iconUrl == null ||
                asset.iconUrl!.contains('albaraka') ||
                asset.iconUrl!.contains('kuveyt-turk.svg'))) {
          final correctedLogo = MarketDataService.resolveFundLogo(
            asset.symbol,
            asset.name,
          );
          if (correctedLogo != null) {
            asset = asset.copyWith(iconUrl: correctedLogo);
            MarketDataService.cacheLogo(
              asset.symbol,
              asset.category,
              correctedLogo,
            );
            hasChanges = true;
          }
        }

        if (asset.iconUrl == null || asset.iconUrl!.trim().isEmpty) {
          final matchingTx = portfolio.transactions.firstWhere(
            (t) =>
                _matchesAsset(portfolio, asset, t) &&
                t.iconUrl != null &&
                t.iconUrl!.trim().isNotEmpty,
            orElse: () => PortfolioTransaction(
              id: '',
              portfolioId: '',
              type: TransactionType.alis,
              symbol: '',
              name: '',
              category: asset.category,
              date: DateTime.now(),
              quantity: 0,
              price: 0,
            ),
          );

          final resolvedIcon =
              (matchingTx.iconUrl != null && matchingTx.iconUrl!.isNotEmpty)
              ? matchingTx.iconUrl
              : MarketDataService.getKnownAssetLogo(
                  asset.symbol,
                  asset.category,
                  asset.name,
                );

          if (resolvedIcon != null && resolvedIcon.isNotEmpty) {
            asset = asset.copyWith(iconUrl: resolvedIcon);
            MarketDataService.cacheLogo(
              asset.symbol,
              asset.category,
              resolvedIcon,
            );
            hasChanges = true;
          }
        }

        // Self-healing: Varlığın kalan lot miktarı ve ortalama maliyetini
        // gerçek işlemlerle (FifoCalculator) eşleştirerek bozulmaları onar
        if (!portfolio.isModel) {
          final hasTx = portfolio.transactions.any(
            (t) => _matchesAsset(portfolio, asset, t),
          );
          if (hasTx) {
            final fifoResult = FifoCalculator.calculate(
              portfolio,
              asset.symbol,
              assetFallback: null,
              assetId: portfolio.isDebt ? asset.id : null,
              assetName: portfolio.isDebt ? asset.name : null,
            );
            if (fifoResult.remainingQuantity <= 0.00001) {
              hasChanges = true;
              continue; // Tümü satılmış veya silinmiş varlığı temizle
            } else {
              final qtyDiff = (asset.quantity - fifoResult.remainingQuantity)
                  .abs();
              final costDiff = fifoResult.averageRemainingCost > 0
                  ? (asset.purchasePrice - fifoResult.averageRemainingCost)
                        .abs()
                  : 0.0;
              if (qtyDiff > 0.0001 || costDiff > 0.0001) {
                final oldestActiveDate = fifoResult.activeLots.isNotEmpty
                    ? fifoResult.activeLots.first.date
                    : asset.purchaseDate;
                asset = asset.copyWith(
                  quantity: fifoResult.remainingQuantity,
                  purchasePrice: fifoResult.averageRemainingCost > 0
                      ? fifoResult.averageRemainingCost
                      : asset.purchasePrice,
                  purchaseDate: oldestActiveDate,
                );
                hasChanges = true;
              }
            }
          }
        }

        updatedAssets.add(asset);
      }

      final updatedTransactions = portfolio.transactions.map((t) {
        if (t.category == AssetCategory.fon) {
          final curated = AssetCatalogService.findCurated(
            t.symbol,
            AssetCategory.fon,
          );
          if (curated != null && curated.category == AssetCategory.fon) {
            final isCorrupted =
                t.name.toLowerCase().contains('global payments') ||
                (t.symbol.toUpperCase() == 'GPN' &&
                    !t.name.toLowerCase().contains('garanti'));
            if (isCorrupted && !portfolio.isDebt) {
              hasChanges = true;
              t = t.copyWith(
                name: curated.name,
                iconUrl: curated.iconUrl ?? t.iconUrl,
              );
            }
          }

          final isKuveytTx =
              t.symbol.toUpperCase() == 'KUT' ||
              t.name.toLowerCase().contains('kuveyt');
          if (isKuveytTx &&
              (t.iconUrl == null ||
                  t.iconUrl!.contains('albaraka') ||
                  t.iconUrl!.contains('kuveyt-turk.svg'))) {
            final correctedLogo = MarketDataService.resolveFundLogo(
              t.symbol,
              t.name,
            );
            if (correctedLogo != null) {
              hasChanges = true;
              t = t.copyWith(iconUrl: correctedLogo);
            }
          }
        } else if (t.category == AssetCategory.hisse &&
            t.symbol.toUpperCase() == 'GPN') {
          if (t.iconUrl == null || t.iconUrl!.contains('garanti')) {
            hasChanges = true;
            t = t.copyWith(
              iconUrl:
                  'https://s3-symbol-logo.tradingview.com/global-payments.svg',
            );
          }
        }
        return t;
      }).toList();

      updatedPortfolios.add(
        portfolio.copyWith(
          assets: updatedAssets,
          transactions: updatedTransactions,
        ),
      );
    }

    if (hasChanges) {
      _portfolios = updatedPortfolios;
      _persistPortfolios();
    }
  }

  /// Varlıkların kalan lot adetlerini ve ortalama maliyetlerini,
  /// gerçek işlemler (FifoCalculator) ile eşleştirerek bozulmaları onarır.
  Future<void> reconcileFifoLots({String? portfolioId}) async {
    bool hasChanges = false;
    for (int pIdx = 0; pIdx < _portfolios.length; pIdx++) {
      final portfolio = _portfolios[pIdx];
      if (portfolioId != null && portfolio.id != portfolioId) continue;
      if (portfolio.isModel) continue;

      final updatedAssets = <PortfolioAsset>[];
      for (var asset in portfolio.assets) {
        final hasTx = portfolio.transactions.any(
          (t) => _matchesAsset(portfolio, asset, t),
        );
        if (hasTx) {
          final fifoResult = FifoCalculator.calculate(
            portfolio,
            asset.symbol,
            assetFallback: null,
            assetId: portfolio.isDebt ? asset.id : null,
            assetName: portfolio.isDebt ? asset.name : null,
          );
          if (fifoResult.remainingQuantity <= 0.00001) {
            hasChanges = true;
            continue;
          } else {
            final qtyDiff = (asset.quantity - fifoResult.remainingQuantity)
                .abs();
            final costDiff = fifoResult.averageRemainingCost > 0
                ? (asset.purchasePrice - fifoResult.averageRemainingCost).abs()
                : 0.0;
            if (qtyDiff > 0.0001 || costDiff > 0.0001) {
              final oldestActiveDate = fifoResult.activeLots.isNotEmpty
                  ? fifoResult.activeLots.first.date
                  : asset.purchaseDate;
              asset = asset.copyWith(
                quantity: fifoResult.remainingQuantity,
                purchasePrice: fifoResult.averageRemainingCost > 0
                    ? fifoResult.averageRemainingCost
                    : asset.purchasePrice,
                purchaseDate: oldestActiveDate,
              );
              hasChanges = true;
            }
          }
        }
        updatedAssets.add(asset);
      }

      if (hasChanges) {
        _portfolios[pIdx] = portfolio.copyWith(assets: updatedAssets);
      }
    }

    if (hasChanges) {
      await _persistPortfolios();
      notifyListeners();
    }
  }

  void setCategoryFilter(AssetCategory? category) {
    _selectedCategoryFilter = category;
    notifyListeners();
  }

  Future<void> addPortfolio({
    required String name,
    String description = '',
    bool isModel = false,
    bool isDebt = false,
  }) async {
    final nextSortIndex = _portfolios.isEmpty
        ? 0
        : _portfolios.map((p) => p.sortIndex).reduce(math.max) + 1;

    final newPortfolio = Portfolio(
      id: 'port_${DateTime.now().millisecondsSinceEpoch}',
      name: name,
      description: description,
      createdAt: DateTime.now(),
      assets: [],
      sortIndex: nextSortIndex,
      isModel: isModel,
      isDebt: isDebt,
    );

    // Yeni portföy listenin en altına eklenir
    _portfolios.add(newPortfolio);
    for (int i = 0; i < _portfolios.length; i++) {
      _portfolios[i] = _portfolios[i].copyWith(sortIndex: i);
    }
    await _persistPortfolios();
    notifyListeners();
  }

  Future<void> updatePortfolio({
    required String id,
    required String name,
    String description = '',
  }) async {
    final index = _portfolios.indexWhere((p) => p.id == id);
    if (index != -1) {
      _portfolios[index] = _portfolios[index].copyWith(
        name: name,
        description: description,
      );
      await _persistPortfolios();
      notifyListeners();
    }
  }

  Future<void> togglePortfolioVisibility(String id) async {
    final index = _portfolios.indexWhere((p) => p.id == id);
    if (index != -1) {
      _portfolios[index] = _portfolios[index].copyWith(
        isVisible: !_portfolios[index].isVisible,
      );
      await _persistPortfolios();
      notifyListeners();
    }
  }

  Future<void> deletePortfolio(String id) async {
    _portfolios.removeWhere((p) => p.id == id);
    for (int i = 0; i < _portfolios.length; i++) {
      _portfolios[i] = _portfolios[i].copyWith(sortIndex: i);
    }
    await _persistPortfolios();
    notifyListeners();
  }

  Future<void> reorderPortfolios(
    int oldIndex,
    int newIndex, {
    bool alreadyAdjusted = false,
  }) async {
    if (!alreadyAdjusted && oldIndex < newIndex) {
      newIndex -= 1;
    }
    if (oldIndex < 0 ||
        oldIndex >= _portfolios.length ||
        newIndex < 0 ||
        newIndex >= _portfolios.length) {
      return;
    }
    final item = _portfolios.removeAt(oldIndex);
    _portfolios.insert(newIndex, item);
    // Sıralamayı kalıcı hale getirmek için her portföye yeni indeksini ata
    for (int i = 0; i < _portfolios.length; i++) {
      _portfolios[i] = _portfolios[i].copyWith(sortIndex: i);
    }
    await _persistPortfolios();
    notifyListeners();
  }

  Future<void> addAsset(String portfolioId, PortfolioAsset asset) async {
    final index = _portfolios.indexWhere((p) => p.id == portfolioId);
    if (index != -1) {
      final updatedAssets = List<PortfolioAsset>.from(_portfolios[index].assets)
        ..add(asset);
      _portfolios[index] = _portfolios[index].copyWith(assets: updatedAssets);
      await _persistPortfolios();
      notifyListeners();
      refreshPortfolioPrices(portfolioId);
    }
  }

  Future<void> updateAsset(
    String portfolioId,
    PortfolioAsset updatedAsset,
  ) async {
    final pIndex = _portfolios.indexWhere((p) => p.id == portfolioId);
    if (pIndex != -1) {
      final assets = List<PortfolioAsset>.from(_portfolios[pIndex].assets);
      final aIndex = assets.indexWhere((a) => a.id == updatedAsset.id);
      if (aIndex != -1) {
        assets[aIndex] = updatedAsset;
        _portfolios[pIndex] = _portfolios[pIndex].copyWith(assets: assets);
        await _persistPortfolios();
        notifyListeners();
        refreshPortfolioPrices(portfolioId);
      }
    }
  }

  Future<void> deleteAsset(String portfolioId, String assetId) async {
    final pIndex = _portfolios.indexWhere((p) => p.id == portfolioId);
    if (pIndex != -1) {
      final assets = List<PortfolioAsset>.from(_portfolios[pIndex].assets)
        ..removeWhere((a) => a.id == assetId);
      _portfolios[pIndex] = _portfolios[pIndex].copyWith(assets: assets);
      await _persistPortfolios();
      notifyListeners();
      refreshPortfolioPrices(portfolioId);
    }
  }

  Future<void> addTransaction(
    String portfolioId,
    PortfolioTransaction transaction, {
    bool updateHoldings = true,
  }) async {
    final pIndex = _portfolios.indexWhere((p) => p.id == portfolioId);
    if (pIndex == -1) return;

    var tx = transaction;
    // GPN / Bilinen Fonların yabancı hisse isimleriyle bozulmasını ekleme anında onar (Self-healing)
    if (tx.category == AssetCategory.fon) {
      final curated = AssetCatalogService.findCurated(
        tx.symbol,
        AssetCategory.fon,
      );
      if (curated != null && curated.category == AssetCategory.fon) {
        final isCorrupted =
            tx.name.toLowerCase().contains('global payments') ||
            (tx.symbol.toUpperCase() == 'GPN' &&
                !tx.name.toLowerCase().contains('garanti'));
        if (isCorrupted && !_portfolios[pIndex].isDebt) {
          tx = tx.copyWith(
            name: curated.name,
            iconUrl: curated.iconUrl ?? tx.iconUrl,
          );
        }
      }

      final isKuveyt =
          tx.symbol.toUpperCase() == 'KUT' ||
          tx.name.toLowerCase().contains('kuveyt');
      if (isKuveyt &&
          (tx.iconUrl == null ||
              tx.iconUrl!.contains('albaraka') ||
              tx.iconUrl!.contains('kuveyt-turk.svg'))) {
        final correctedLogo = MarketDataService.resolveFundLogo(
          tx.symbol,
          tx.name,
        );
        if (correctedLogo != null) {
          tx = tx.copyWith(iconUrl: correctedLogo);
        }
      }
    } else if (tx.category == AssetCategory.hisse &&
        tx.symbol.toUpperCase() == 'GPN') {
      if (tx.iconUrl == null || tx.iconUrl!.contains('garanti')) {
        tx = tx.copyWith(
          iconUrl: 'https://s3-symbol-logo.tradingview.com/global-payments.svg',
        );
      }
    }

    final portfolio = _portfolios[pIndex];
    final updatedTransactions = [tx, ...portfolio.transactions];
    List<PortfolioAsset> updatedAssets = List.from(portfolio.assets);

    if (updateHoldings) {
      if (tx.type == TransactionType.satis) {
        // Satış işleminde FIFO ile varlığı ve kalan maliyeti güncelle
        final aIndex = updatedAssets.indexWhere(
          (a) => _matchesAsset(portfolio, a, tx),
        );

        if (aIndex != -1) {
          final target = updatedAssets[aIndex];
          final tempPortfolio = portfolio.copyWith(
            transactions: updatedTransactions,
            assets: updatedAssets,
          );
          final fifoResult = FifoCalculator.calculate(
            tempPortfolio,
            tx.symbol,
            assetFallback: null,
            assetId: portfolio.isDebt ? target.id : null,
            assetName: portfolio.isDebt ? target.name : null,
          );

          if (fifoResult.remainingQuantity <= 0.00001) {
            updatedAssets.removeAt(aIndex);
          } else {
            final double newCost = fifoResult.averageRemainingCost > 0
                ? fifoResult.averageRemainingCost
                : target.purchasePrice;

            final oldestActiveDate = fifoResult.activeLots.isNotEmpty
                ? fifoResult.activeLots.first.date
                : target.purchaseDate;

            updatedAssets[aIndex] = target.copyWith(
              quantity: fifoResult.remainingQuantity,
              purchasePrice: newCost,
              purchaseDate: oldestActiveDate,
              currentPrice: tx.currentPrice ?? target.currentPrice,
            );
          }
        }
      } else if (tx.type == TransactionType.alis) {
        // Alış işleminde varlık ekle veya miktar/maliyet güncelle
        final aIndex = updatedAssets.indexWhere(
          (a) => _matchesAsset(portfolio, a, tx),
        );

        if (aIndex != -1) {
          final existing = updatedAssets[aIndex];
          final newQty = portfolio.isModel
              ? (tx.targetAllocationPercent ?? tx.quantity)
              : (existing.quantity + tx.quantity);
          final newAvgCost = portfolio.isModel
              ? (tx.price > 0 ? tx.price : existing.purchasePrice)
              : (newQty > 0
                    ? ((existing.purchasePrice * existing.quantity) +
                              (tx.price * tx.quantity)) /
                          newQty
                    : tx.price);

          updatedAssets[aIndex] = existing.copyWith(
            name:
                (existing.name.toLowerCase().contains('global payments') &&
                    tx.symbol.toUpperCase() == 'GPN' &&
                    tx.category == AssetCategory.fon)
                ? tx.name
                : existing.name,
            quantity: newQty,
            purchaseDate: portfolio.isModel ? tx.date : existing.purchaseDate,
            purchasePrice: newAvgCost,
            currentPrice: tx.currentPrice ?? existing.currentPrice,
            iconUrl: tx.iconUrl ?? existing.iconUrl,
            dailyChangePercent:
                tx.dailyChangePercent ?? existing.dailyChangePercent,
            weeklyChangePercent:
                tx.weeklyChangePercent ?? existing.weeklyChangePercent,
            monthlyChangePercent:
                tx.monthlyChangePercent ?? existing.monthlyChangePercent,
            threeMonthlyChangePercent:
                tx.threeMonthlyChangePercent ??
                existing.threeMonthlyChangePercent,
            sixMonthlyChangePercent:
                tx.sixMonthlyChangePercent ?? existing.sixMonthlyChangePercent,
            yearlyChangePercent:
                tx.yearlyChangePercent ?? existing.yearlyChangePercent,
            targetAllocationPercent:
                tx.targetAllocationPercent ??
                (portfolio.isModel
                    ? tx.quantity
                    : existing.targetAllocationPercent),
          );
        } else {
          updatedAssets.add(
            PortfolioAsset(
              id:
                  tx.assetId ??
                  'asset_${DateTime.now().millisecondsSinceEpoch}',
              name: tx.name,
              symbol: tx.symbol.toUpperCase(),
              category: tx.category,
              purchaseDate: tx.date,
              purchasePrice: tx.price,
              quantity: tx.quantity,
              currentPrice: tx.currentPrice ?? tx.price,
              targetAllocationPercent:
                  tx.targetAllocationPercent ??
                  (portfolio.isModel ? tx.quantity : 0.0),
              iconUrl: tx.iconUrl,
              dailyChangePercent: tx.dailyChangePercent ?? 0.0,
              weeklyChangePercent: tx.weeklyChangePercent ?? 0.0,
              monthlyChangePercent: tx.monthlyChangePercent ?? 0.0,
              threeMonthlyChangePercent: tx.threeMonthlyChangePercent ?? 0.0,
              sixMonthlyChangePercent: tx.sixMonthlyChangePercent ?? 0.0,
              yearlyChangePercent: tx.yearlyChangePercent ?? 0.0,
            ),
          );
        }
      }
    }

    _portfolios[pIndex] = portfolio.copyWith(
      transactions: updatedTransactions,
      assets: updatedAssets,
    );
    await _persistPortfolios();
    notifyListeners();
    refreshPortfolioPrices(portfolioId);
  }

  Future<void> deleteTransaction(
    String portfolioId,
    String transactionId, {
    bool reverseHoldings = true,
  }) async {
    final pIndex = _portfolios.indexWhere((p) => p.id == portfolioId);
    if (pIndex == -1) return;

    final portfolio = _portfolios[pIndex];
    final tIndex = portfolio.transactions.indexWhere(
      (t) => t.id == transactionId,
    );
    if (tIndex == -1) return;

    final transaction = portfolio.transactions[tIndex];
    final updatedTransactions = List<PortfolioTransaction>.from(
      portfolio.transactions,
    )..removeAt(tIndex);
    List<PortfolioAsset> updatedAssets = List.from(portfolio.assets);

    if (reverseHoldings) {
      final cleanSymbol = transaction.symbol.toUpperCase();
      final aIndex = updatedAssets.indexWhere(
        (a) => _matchesAsset(portfolio, a, transaction),
      );

      // Her iki işlem tipinde de (Alış veya Satış geri alma) varlığın
      // kalan miktar ve ortalama maliyetini güncel işlemler üzerinden FIFO ile belirle
      final tempPortfolio = portfolio.copyWith(
        transactions: updatedTransactions,
        assets: updatedAssets,
      );
      final fifoResult = FifoCalculator.calculate(
        tempPortfolio,
        cleanSymbol,
        assetFallback: null,
        assetId: portfolio.isDebt ? transaction.assetId : null,
        assetName: portfolio.isDebt ? transaction.name : null,
      );

      if (fifoResult.remainingQuantity <= 0.00001) {
        if (aIndex != -1) {
          updatedAssets.removeAt(aIndex);
        }
      } else {
        final oldestActiveDate = fifoResult.activeLots.isNotEmpty
            ? fifoResult.activeLots.first.date
            : (transaction.type == TransactionType.satis
                  ? transaction.date
                  : DateTime.now());

        if (aIndex != -1) {
          updatedAssets[aIndex] = updatedAssets[aIndex].copyWith(
            quantity: fifoResult.remainingQuantity,
            purchasePrice: fifoResult.averageRemainingCost > 0
                ? fifoResult.averageRemainingCost
                : updatedAssets[aIndex].purchasePrice,
            purchaseDate: oldestActiveDate,
          );
        } else {
          updatedAssets.add(
            PortfolioAsset(
              id:
                  transaction.assetId ??
                  'asset_${DateTime.now().millisecondsSinceEpoch}',
              name: transaction.name,
              symbol: cleanSymbol,
              category: transaction.category,
              purchaseDate: oldestActiveDate,
              purchasePrice: fifoResult.averageRemainingCost > 0
                  ? fifoResult.averageRemainingCost
                  : (transaction.costPrice > 0
                        ? transaction.costPrice
                        : transaction.price),
              quantity: fifoResult.remainingQuantity,
              currentPrice: transaction.price,
              iconUrl: transaction.iconUrl,
            ),
          );
        }
      }
    }

    _portfolios[pIndex] = portfolio.copyWith(
      transactions: updatedTransactions,
      assets: updatedAssets,
    );
    await _persistPortfolios();
    notifyListeners();
    refreshPortfolioPrices(portfolioId);
  }

  Future<void> refreshAllPortfolios() async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    notifyListeners();

    try {
      final cache = <String, MarketAssetInfo?>{};

      // 1. Tüm portföylerdeki benzersiz varlıklar için piyasa verilerini topla
      final allAssets = <PortfolioAsset>[];
      for (final p in _portfolios) {
        allAssets.addAll(p.assets);
      }

      for (final asset in allAssets) {
        final cacheKey = '${asset.category.name}_${asset.symbol.toUpperCase()}';
        if (!cache.containsKey(cacheKey)) {
          final info = await MarketDataService.fetchAssetData(
            category: asset.category,
            symbol: asset.symbol,
            purchaseDate: asset.purchaseDate,
          );
          cache[cacheKey] = info;
          if (info != null &&
              info.iconUrl != null &&
              info.iconUrl!.isNotEmpty) {
            MarketDataService.cacheLogo(
              asset.symbol,
              asset.category,
              info.iconUrl!,
            );
          }
        }
      }

      // 2. Canlı portföylere piyasa verilerini entegre et (asenkron sürede eklenen/silinen işlemleri ezmez)
      final updatedPortfolios = <Portfolio>[];
      for (final livePortfolio in _portfolios) {
        final updatedAssets = livePortfolio.assets.map((asset) {
          final cacheKey =
              '${asset.category.name}_${asset.symbol.toUpperCase()}';
          final info = cache[cacheKey];
          if (info != null && info.currentPrice > 0) {
            return asset.copyWith(
              name: (livePortfolio.isDebt ||
                      (asset.name.isNotEmpty && asset.name != asset.symbol))
                  ? asset.name
                  : (info.name.isNotEmpty ? info.name : asset.name),
              currentPrice: info.currentPrice,
              iconUrl: info.iconUrl ?? asset.iconUrl,
              dailyChangePercent: info.dailyChangePercent,
              weeklyChangePercent: info.weeklyChangePercent,
              monthlyChangePercent: info.monthlyChangePercent,
              threeMonthlyChangePercent: info.threeMonthlyChangePercent,
              sixMonthlyChangePercent: info.sixMonthlyChangePercent,
              yearlyChangePercent: info.yearlyChangePercent,
              twoYearlyChangePercent: info.twoYearlyChangePercent,
              threeYearlyChangePercent: info.threeYearlyChangePercent,
              fiveYearlyChangePercent: info.fiveYearlyChangePercent,
              earliestDate: info.earliestDate ?? asset.earliestDate,
              withholdingTaxRate: livePortfolio.isModel ? info.withholdingTaxRate : null,
              monthlyReturns: info.monthlyReturns.isNotEmpty
                  ? info.monthlyReturns
                  : asset.monthlyReturns,
            );
          }
          return asset;
        }).toList();

        updatedPortfolios.add(livePortfolio.copyWith(assets: updatedAssets));
      }

      _portfolios = updatedPortfolios;
      await _persistPortfolios();
    } catch (_) {
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  Future<void> refreshPortfolioPrices(String portfolioId) async {
    final pIndex = _portfolios.indexWhere((p) => p.id == portfolioId);
    if (pIndex == -1) return;

    _isRefreshing = true;
    notifyListeners();

    try {
      final initialPortfolio = _portfolios[pIndex];
      final marketInfoMap = <String, MarketAssetInfo>{};

      for (final asset in initialPortfolio.assets) {
        final info = await MarketDataService.fetchAssetData(
          category: asset.category,
          symbol: asset.symbol,
          purchaseDate: asset.purchaseDate,
        );

        if (info != null && info.currentPrice > 0) {
          marketInfoMap['${asset.category.name}_${asset.symbol.toUpperCase()}'] =
              info;
          if (info.iconUrl != null && info.iconUrl!.isNotEmpty) {
            MarketDataService.cacheLogo(asset.symbol, info.iconUrl!);
          }
        }
      }

      // Canlı portföyü yeniden al: asenkron çağrılar sırasında değişen işlemleri ve varlıkları koru
      final currentIndex = _portfolios.indexWhere((p) => p.id == portfolioId);
      if (currentIndex != -1) {
        final livePortfolio = _portfolios[currentIndex];
        final updatedAssets = livePortfolio.assets.map((asset) {
          final info =
              marketInfoMap['${asset.category.name}_${asset.symbol.toUpperCase()}'];
          if (info != null && info.currentPrice > 0) {
            return asset.copyWith(
              name: (livePortfolio.isDebt ||
                      (asset.name.isNotEmpty && asset.name != asset.symbol))
                  ? asset.name
                  : (info.name.isNotEmpty ? info.name : asset.name),
              currentPrice: info.currentPrice,
              purchasePrice:
                  (asset.purchasePrice == 0 && info.purchaseDatePrice != null)
                  ? info.purchaseDatePrice!
                  : asset.purchasePrice,
              iconUrl: info.iconUrl ?? asset.iconUrl,
              dailyChangePercent: info.dailyChangePercent,
              weeklyChangePercent: info.weeklyChangePercent,
              monthlyChangePercent: info.monthlyChangePercent,
              threeMonthlyChangePercent: info.threeMonthlyChangePercent,
              sixMonthlyChangePercent: info.sixMonthlyChangePercent,
              yearlyChangePercent: info.yearlyChangePercent,
              twoYearlyChangePercent: info.twoYearlyChangePercent,
              threeYearlyChangePercent: info.threeYearlyChangePercent,
              fiveYearlyChangePercent: info.fiveYearlyChangePercent,
              earliestDate: info.earliestDate ?? asset.earliestDate,
              withholdingTaxRate: livePortfolio.isModel ? info.withholdingTaxRate : null,
              monthlyReturns: info.monthlyReturns.isNotEmpty
                  ? info.monthlyReturns
                  : asset.monthlyReturns,
            );
          }
          return asset;
        }).toList();

        _portfolios[currentIndex] = livePortfolio.copyWith(
          assets: updatedAssets,
        );
        await _persistPortfolios();
      }
    } catch (_) {
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  Portfolio? getPortfolioById(String id) {
    try {
      return _portfolios.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  /// Tüm portföyleri, varlıkları, işlem geçmişini ve ayarları JSON yedeği olarak üretir.
  String exportFullBackupJson() {
    final payload = {
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'settings': {
        'returnCalculationMode': _returnMode.name,
        'showNetValuesWithholdingTax': _showNetValues,
      },
      'portfolios': _portfolios.map((p) => p.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  /// JSON yedeğini geri yükler (`merge: true` mevcut verilerle birleştirir, `false` sıfırdan yazar).
  Future<int> restoreBackup(String jsonContent, {required bool merge}) async {
    final dynamic decoded = jsonDecode(jsonContent);
    List<dynamic> rawPortfolios;
    Map<String, dynamic>? rawSettings;

    if (decoded is Map<String, dynamic>) {
      final list = decoded['portfolios'];
      if (list is! List) {
        throw const FormatException('Geçersiz yedek dosyası: portföy listesi bulunamadı.');
      }
      rawPortfolios = list;
      if (decoded['settings'] is Map<String, dynamic>) {
        rawSettings = decoded['settings'] as Map<String, dynamic>;
      }
    } else if (decoded is List) {
      rawPortfolios = decoded;
    } else {
      throw const FormatException('Geçersiz yedek dosyası formatı.');
    }

    final imported = rawPortfolios
        .map((item) => Portfolio.fromJson(Map<String, dynamic>.from(item as Map)))
        .toList();

    if (!merge) {
      _portfolios = imported;
      if (rawSettings != null) {
        final modeStr = rawSettings['returnCalculationMode'] as String?;
        if (modeStr != null) {
          final parsedMode = ReturnCalculationMode.values.firstWhere(
            (m) => m.name == modeStr,
            orElse: () => ReturnCalculationMode.brut,
          );
          await setReturnMode(parsedMode);
        }
      }
    } else {
      final merged = List<Portfolio>.from(_portfolios);
      for (final incoming in imported) {
        final existingIdx = merged.indexWhere((p) => p.id == incoming.id);
        if (existingIdx == -1) {
          merged.add(incoming);
        } else {
          final existing = merged[existingIdx];
          final mergedAssets = List<PortfolioAsset>.from(existing.assets);
          for (final asset in incoming.assets) {
            final assetIdx = mergedAssets.indexWhere((a) => a.id == asset.id);
            if (assetIdx == -1) {
              mergedAssets.add(asset);
            } else {
              mergedAssets[assetIdx] = asset;
            }
          }

          final existingTxIds = existing.transactions.map((t) => t.id).toSet();
          final mergedTransactions = [
            ...incoming.transactions.where((t) => !existingTxIds.contains(t.id)),
            ...existing.transactions,
          ];

          merged[existingIdx] = existing.copyWith(
            assets: mergedAssets,
            transactions: mergedTransactions,
          );
        }
      }
      _portfolios = merged;
    }

    notifyListeners();
    await _persistPortfolios();
    return imported.length;
  }

  /// Tüm portföy ve işlem verilerini yerel ve bulut depolamadan sıfırlar.
  Future<void> resetAllData() async {
    _portfolios = [];
    notifyListeners();
    await _persistPortfolios();
  }
}
