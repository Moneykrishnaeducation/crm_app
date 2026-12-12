import 'dart:async';

import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_investor_page.dart';
import 'package:crm_app/pages/mam/widgets/mam_master_node_workspace.dart';
import 'package:crm_app/pages/mam/widgets/mam_modals.dart';
import 'package:crm_app/pages/mam/widgets/mam_tab_views.dart';
import 'package:crm_app/pages/mam/widgets/mam_top_bar.dart';
import 'package:crm_app/services/auth_api.dart';
import 'package:flutter/material.dart';

export 'package:crm_app/pages/mam/models/mam_models.dart'
    show
        AvailableMamPool,
        MamInvestmentSubscription,
        MamInvestorAccount,
        MamManagerProfileData,
        MamMasterAccount;
export 'package:crm_app/pages/mam/widgets/mam_investor_live_positions_page.dart'
    show MamInvestorLivePositionsPage;
export 'package:crm_app/pages/mam/widgets/mam_investor_page.dart'
    show MamInvestorPage;
export 'package:crm_app/pages/mam/widgets/mam_modals.dart';
export 'package:crm_app/pages/mam/widgets/mam_shared_widgets.dart'
    show MamSkeletonizer;

/// Top-level coordinator page for the Multi-Account Manager (MAM) module.
class MamPage extends StatefulWidget {
  const MamPage({
    super.key,
    this.initialTab = 0,
    this.onBack,
    this.showBackButton = false,
    this.onOpenQuotes,
    this.onOpenDeposit,
    this.onOpenWithdraw,
  });

  final int initialTab;
  final VoidCallback? onBack;
  final bool showBackButton;
  final ValueChanged<String>? onOpenQuotes;
  final MamFundsRedirectCallback? onOpenDeposit;
  final MamFundsRedirectCallback? onOpenWithdraw;

  @override
  State<MamPage> createState() => MamPageState();
}

/// State for [MamPage], coordinating Manager, Investor, and Available MAM views.
class MamPageState extends State<MamPage> {
  static const int _availablePageSize = 10;

  late int _tab;

  // Search & Filter controllers
  final TextEditingController _managerSearchController =
      TextEditingController();
  Timer? _managerSearchDebounce;
  String _managerStatusFilter = 'All Masters';
  String _managerSearchQuery = '';

  final TextEditingController _availableSearchController =
      TextEditingController();
  Timer? _availableSearchDebounce;
  String _availableFilter = 'All Pools';
  String _availableSearchQuery = '';

  // Active sub-view selection
  MamMasterAccount? _selectedMasterDetail;
  String? _selectedInvestorAccountId;

  // Tab datasets & loading states
  List<MamMasterAccount> _masters = [];
  bool _isLoadingMamAccounts = true;
  String? _mamAccountsError;
  int _mamAccountsRequestId = 0;
  final Set<String> _mamStatusUpdating = <String>{};

  List<MamInvestorAccount> _investorAccounts = [];
  List<MamInvestmentSubscription> _investments = [];
  bool _investorAccountsLoading = false;
  String? _investorAccountsError;
  int _investorAccountsRequestId = 0;

  List<AvailableMamPool> _availablePools = [];
  bool _availableLoading = false;
  String? _availableError;
  int _availableRequestId = 0;
  int _availableTotal = 0;
  int _availablePage = 1;
  final Set<String> _investingManagerIds = <String>{};

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 2);

    // Load only the selected MAM tab. Other tab APIs are deferred until
    // the user opens those tabs.
    _loadTabDataIfNeeded(_tab);

    _managerSearchController.addListener(() {
      _managerSearchDebounce?.cancel();
      _managerSearchDebounce = Timer(const Duration(milliseconds: 250), () {
        if (mounted) {
          setState(
            () => _managerSearchQuery = _managerSearchController.text.trim(),
          );
        }
      });
    });

    _availableSearchController.addListener(() {
      _availableSearchDebounce?.cancel();
      _availableSearchDebounce = Timer(const Duration(milliseconds: 250), () {
        if (mounted) {
          setState(() {
            _availableSearchQuery = _availableSearchController.text.trim();
            _availablePage = 1;
          });
          if (_tab == 2) {
            _loadAvailableManagers();
          }
        }
      });
    });
  }

  void _loadTabDataIfNeeded(int tab) {
    switch (tab) {
      case 0:
        if (_mamAccountsRequestId == 0) unawaited(_loadMamAccounts());
        break;
      case 1:
        if (_investorAccountsRequestId == 0) {
          unawaited(_loadMamInvestments());
        }
        break;
      case 2:
        if (_availableRequestId == 0) unawaited(_loadAvailableManagers());
        break;
    }
  }

  @override
  void didUpdateWidget(covariant MamPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      final nextTab = widget.initialTab.clamp(0, 2);
      setState(() {
        _tab = nextTab;
      });
      _loadTabDataIfNeeded(nextTab);
    }
  }

  @override
  void dispose() {
    _managerSearchDebounce?.cancel();
    _availableSearchDebounce?.cancel();
    _managerSearchController.dispose();
    _availableSearchController.dispose();
    super.dispose();
  }

  double get _avgProfitShare => _availablePools.isEmpty
      ? 0.0
      : _availablePools.fold(0.0, (acc, p) => acc + p.profitSharingPercentage) /
            _availablePools.length;

  /// Whether a master workspace or investor account detail view is currently open.
  bool get hasActiveSubView =>
      _selectedMasterDetail != null || _selectedInvestorAccountId != null;

  /// Closes the active sub-view if one is open and returns whether one was closed.
  bool popSubView() {
    if (_selectedMasterDetail != null) {
      setState(() {
        _selectedMasterDetail = null;
      });
      return true;
    }
    if (_selectedInvestorAccountId != null) {
      setState(() {
        _selectedInvestorAccountId = null;
      });
      return true;
    }
    return false;
  }

  void _handleBack() {
    if (popSubView()) return;
    if (widget.onBack != null) {
      widget.onBack!();
    } else if (Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  void _selectTab(int tab) {
    final nextTab = tab.clamp(0, 2);
    setState(() {
      _selectedMasterDetail = null;
      _selectedInvestorAccountId = null;
      _tab = nextTab;
    });
    _loadTabDataIfNeeded(nextTab);
  }

  Map<String, dynamic>? _investorAccountDetails(String accountId) {
    for (final account in _investorAccounts) {
      if (account.accountId == accountId) {
        return <String, dynamic>{
          'account_id': account.accountId,
          'master_account_id': account.masterAccountId,
          'name': account.alias,
          'balance': account.balance,
          'profit': account.totalProfit,
          'profit_share': account.profitShare,
          'risk_level': account.riskLevel,
          'leverage': account.leverage,
          'copy_mode': account.copyMode,
          'copy_factor': account.copyFactor,
          'dual_trade_enabled': account.dualTradeEnabled,
          'multi_trade_count': account.multiTradeCount,
          'investor_allow_copy': account.investorAllowCopy,
          'status': account.isCopying ? 'Copying' : 'Paused',
        };
      }
    }
    return null;
  }

  // ---------------------------------------------------------------------------
  // DATA LOADING
  // ---------------------------------------------------------------------------

  Future<void> _loadMamAccounts() async {
    final requestId = ++_mamAccountsRequestId;
    if (mounted) {
      setState(() {
        _isLoadingMamAccounts = true;
        _mamAccountsError = null;
      });
    }

    try {
      final accounts = await AuthApi.instance.getUserMamAccounts();
      if (!mounted || requestId != _mamAccountsRequestId) return;
      final masters = <MamMasterAccount>[];
      const chunkSize = 3;
      for (var i = 0; i < accounts.length; i += chunkSize) {
        if (!mounted || requestId != _mamAccountsRequestId) return;
        final chunk = accounts.sublist(
          i,
          i + chunkSize > accounts.length ? accounts.length : i + chunkSize,
        );
        final chunkMasters = await Future.wait(
          chunk.map((account) async {
            final master = mamMasterAccountFromMap(account);
            try {
              final investors = await AuthApi.instance.getMamInvestors(
                master.login,
              );
              master.investorsCount = investors.length;
              final investorCapital = investors.fold<double>(
                0.0,
                (total, investor) => total + mamDouble(investor['balance']),
              );
              // Managed AUM reflects the master balance plus linked investor capital.
              master.totalAum = master.balance + investorCapital;
            } catch (error) {
              debugPrint(
                'Could not load investors for MAM ${master.login}: $error',
              );
            }
            return master;
          }),
        );
        masters.addAll(chunkMasters);
      }

      if (!mounted || requestId != _mamAccountsRequestId) return;
      setState(() {
        _masters = masters;
        if (_selectedMasterDetail != null) {
          final idx = masters.indexWhere(
            (m) => m.login == _selectedMasterDetail!.login,
          );
          if (idx != -1) {
            final refreshed = masters[idx];
            if (refreshed.pendingRelease == 0 &&
                refreshed.releasedPayout == 0 &&
                refreshed.tradesProcessed == 0) {
              refreshed.pendingRelease = _selectedMasterDetail!.pendingRelease;
              refreshed.releasedPayout = _selectedMasterDetail!.releasedPayout;
              refreshed.pendingWallet = _selectedMasterDetail!.pendingWallet;
              refreshed.totalSettled = _selectedMasterDetail!.totalSettled;
              refreshed.tradesProcessed =
                  _selectedMasterDetail!.tradesProcessed;
            }
            _selectedMasterDetail = refreshed;
          }
        }
        _isLoadingMamAccounts = false;
        _mamAccountsError = null;
      });
    } catch (error, stackTrace) {
      debugPrint('Could not load MAM accounts: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted || requestId != _mamAccountsRequestId) return;
      setState(() {
        _masters = [];
        _isLoadingMamAccounts = false;
        _mamAccountsError = mamRequestError(
          error,
          'Could not load MAM accounts.',
        );
      });
    }
  }

  /// Load the signed-in client's MAM investor accounts from UserInvestmentsView.
  Future<void> _loadMamInvestments() async {
    final requestId = ++_investorAccountsRequestId;
    if (mounted) {
      setState(() {
        _investorAccountsLoading = true;
        _investorAccountsError = null;
      });
    }
    try {
      final response = await AuthApi.instance.getUserMamInvestments();
      final rows = extractMamRows(response);
      final accounts = <MamInvestorAccount>[];
      final subscriptions = <MamInvestmentSubscription>[];
      for (final item in rows) {
        final account = mamInvestorAccountFromMap(item);
        if (account.accountId.isEmpty) continue;
        accounts.add(account);
        subscriptions.add(mamSubscriptionFromMap(item));
      }
      if (!mounted || requestId != _investorAccountsRequestId) return;
      setState(() {
        _investorAccounts = accounts;
        _investments = subscriptions;
        _investorAccountsLoading = false;
      });
    } catch (error) {
      if (!mounted || requestId != _investorAccountsRequestId) return;
      setState(() {
        _investorAccounts = [];
        _investments = [];
        _investorAccountsLoading = false;
        _investorAccountsError = mamRequestError(
          error,
          'Could not load your MAM investment accounts.',
        );
      });
    }
  }

  Future<void> _loadAvailableManagers() async {
    final requestId = ++_availableRequestId;
    if (!mounted) return;
    setState(() {
      _availableLoading = true;
      _availableError = null;
    });
    try {
      final response = await AuthApi.instance.getAvailableMamManagers(
        page: _availablePage,
        pageSize: _availablePageSize,
        search: _availableSearchQuery,
      );
      final managers = extractMamRows(response)
          .map(availableMamPoolFromMap)
          .where((manager) => manager.id.isNotEmpty)
          .toList(growable: false);

      if (!mounted || requestId != _availableRequestId) return;
      setState(() {
        _availablePools = managers;
        _availableTotal = mamDouble(response['count']).toInt();
      });
    } catch (error) {
      if (!mounted || requestId != _availableRequestId) return;
      setState(() {
        _availableError = mamRequestError(
          error,
          'Could not load available MAM managers. Please try again.',
        );
        _availablePools = [];
        _availableTotal = 0;
      });
    } finally {
      if (mounted && requestId == _availableRequestId) {
        setState(() => _availableLoading = false);
      }
    }
  }

  // ---------------------------------------------------------------------------
  // ACTIONS
  // ---------------------------------------------------------------------------

  Future<void> _toggleMasterStatus(MamMasterAccount master) async {
    final mamId = master.login.trim();
    if (mamId.isEmpty || _mamStatusUpdating.contains(mamId)) return;

    final enableTrading = master.status != 'Active';
    setState(() => _mamStatusUpdating.add(mamId));

    try {
      final response = await AuthApi.instance.setMamTradingEnabled(
        mamId: mamId,
        enabled: enableTrading,
      );
      if (!mounted) return;
      AppHaptics.heavyImpact();

      final confirmed = AuthApi.canonicalMamTradingStatus(response);
      if (confirmed == null) {
        throw const AuthApiException(
          'The server did not confirm the MAM trading status.',
        );
      }
      setState(() {
        master.status = confirmed ? 'Active' : 'Paused';
      });
      showMamMessage(
        context,
        (response['message'] ??
                'MAM trading ${confirmed ? 'resumed' : 'paused'} successfully.')
            .toString(),
      );
    } catch (error) {
      AppHaptics.vibrate();
      debugPrint('Could not update MAM trading status for $mamId: $error');
      if (mounted) {
        showMamMessage(
          context,
          mamRequestError(
            error,
            'Could not ${enableTrading ? 'resume' : 'pause'} this MAM node. Please try again.',
          ),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _mamStatusUpdating.remove(mamId));
    }
  }

  void _openMasterDetails(MamMasterAccount master) {
    setState(() {
      _selectedMasterDetail = master;
    });
  }

  void _openCreateMasterSheet() {
    showEstablishMasterMamSheet(
      context,
      onCreated: (newMaster) {
        if (!mounted) return;
        setState(() {
          _masters.insert(0, newMaster);
        });
        _loadMamAccounts();
      },
    );
  }

  void _openInvestorAccountDetails(String accountId) {
    setState(() {
      _selectedInvestorAccountId = accountId;
    });
  }

  void _depositToMaster(MamMasterAccount master) {
    unawaited(
      openMamFundsPage(
        context,
        withdrawal: false,
        accountId: master.login,
        accountLabel: '${master.name} · Master ${master.login}',
        onRedirect: widget.onOpenDeposit,
        onCompleted: () => unawaited(_loadMamAccounts()),
      ),
    );
  }

  void _withdrawFromMaster(MamMasterAccount master) {
    unawaited(
      openMamFundsPage(
        context,
        withdrawal: true,
        accountId: master.login,
        accountLabel: '${master.name} · Master ${master.login}',
        onRedirect: widget.onOpenWithdraw,
        onCompleted: () => unawaited(_loadMamAccounts()),
      ),
    );
  }

  void _viewAvailableManager(AvailableMamPool manager) {
    showMamAvailableManagerDetailSheet(
      context,
      manager: manager,
      onInvest: () => _investInManager(manager),
    );
  }

  Future<void> _investInManager(AvailableMamPool manager) async {
    final managerId = manager.id.trim();
    if (managerId.isEmpty || _investingManagerIds.contains(managerId)) return;

    final password = await showInvestMamPasswordDialog(context, pool: manager);
    if (password == null || password.isEmpty || !mounted) return;

    setState(() => _investingManagerIds.add(managerId));
    try {
      final response = await AuthApi.instance.createMamInvestment(
        managerId: managerId,
        investorPassword: password,
      );
      AppHaptics.heavyImpact();

      // The create endpoint returns the newly provisioned MT5 investor login.
      // Refresh the investor list first so the new account can be selected.
      final createdAccountId = mamText(
        mamFirstValue(response, const [
          'account_id',
          'accountId',
          'trading_account_id',
          'id',
        ]),
      );

      await _loadMamInvestments();
      if (!mounted) return;

      // Some deployments cache UserInvestmentsView briefly. If the newly
      // created account is not in that response yet, seed the selected session
      // from the create response instead of opening an empty workspace.
      final nested =
          response['account'] ??
          response['trading_account'] ??
          response['data'];
      final responseAccount = nested is Map
          ? nested.cast<String, dynamic>()
          : response;

      final responseAccountId = mamText(
        mamFirstValue(responseAccount, const [
              'account_id',
              'accountId',
              'login',
              'id',
            ]) ??
            createdAccountId,
      );
      final refreshedAccountId = createdAccountId.isNotEmpty
          ? createdAccountId
          : responseAccountId.isNotEmpty
          ? responseAccountId
          : (_investorAccounts.isNotEmpty
                ? _investorAccounts.last.accountId
                : '');

      if (refreshedAccountId.isNotEmpty &&
          !_investorAccounts.any(
            (account) => account.accountId == refreshedAccountId,
          )) {
        final fallbackMasterId = mamText(
          mamFirstValue(responseAccount, const [
            'master_account_id',
            'mam_master_id',
          ]),
        );
        final fallbackAlias = mamText(
          mamFirstValue(responseAccount, const [
            'name',
            'account_name',
            'mam_account_name',
          ]),
        );
        final fallbackShare = mamFirstValue(responseAccount, const [
          'profit_sharing_percentage',
          'profit_share',
          'profitShare',
        ]);
        final fallbackBalance = mamFirstValue(responseAccount, const [
          'current_balance',
          'balance',
          'initial_balance',
        ]);
        final seededAccount = mamInvestorAccountFromMap({
          ...responseAccount,
          'account_id': refreshedAccountId,
          'master_account_id': fallbackMasterId.isNotEmpty
              ? fallbackMasterId
              : manager.id,
          'name': fallbackAlias.isNotEmpty
              ? fallbackAlias
              : '${manager.name} Investment',
          'balance': ?fallbackBalance,
          'profit_share':
              fallbackShare ??
              (manager.profitSharingPercentage > 0
                  ? manager.profitSharingPercentage
                  : manager.performanceFee),
          'status': 'copying',
        });
        setState(() {
          _investorAccounts = [..._investorAccounts, seededAccount];
        });
      }

      if (refreshedAccountId.isEmpty) {
        setState(() => _tab = 1);
        showMamMessage(
          context,
          'Investment account created, but its account ID was not returned. Open Investor Accounts to view it.',
        );
        return;
      }

      setState(() {
        _tab = 1;
        _selectedInvestorAccountId = refreshedAccountId;
      });

      final message = mamText(response['message']);
      showMamMessage(
        context,
        message.isNotEmpty
            ? message
            : 'Investment account created. Opening your investor session.',
      );
    } catch (error) {
      AppHaptics.vibrate();
      if (mounted) {
        showMamMessage(
          context,
          mamRequestError(
            error,
            'Could not create the MAM investment account. Please try again.',
          ),
          isError: true,
        );
      }
    } finally {
      if (mounted) setState(() => _investingManagerIds.remove(managerId));
    }
  }

  // ---------------------------------------------------------------------------
  // BUILD
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);

    Widget wrapStandalonePopScope(Widget child) {
      if (widget.onBack != null) return child;
      return PopScope(
        canPop: !hasActiveSubView,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          _handleBack();
        },
        child: child,
      );
    }

    if (_selectedMasterDetail != null) {
      return wrapStandalonePopScope(
        Scaffold(
          backgroundColor: c.bg,
          body: SafeArea(
            child: MamMasterNodeWorkspace(
              master: _selectedMasterDetail!,
              showBackButton: widget.showBackButton,
              onBack: popSubView,
              onUpdate: (updatedMaster) {
                setState(() {
                  _selectedMasterDetail = updatedMaster;
                  final idx = _masters.indexWhere(
                    (m) => m.login == updatedMaster.login,
                  );
                  if (idx != -1) {
                    _masters[idx] = updatedMaster;
                  }
                });
                unawaited(_loadMamAccounts());
              },
              onOpenDeposit: () => _depositToMaster(_selectedMasterDetail!),
              onOpenWithdraw: () => _withdrawFromMaster(_selectedMasterDetail!),
            ),
          ),
        ),
      );
    }

    if (_selectedInvestorAccountId != null) {
      return wrapStandalonePopScope(
        Scaffold(
          backgroundColor: c.bg,
          body: SafeArea(
            child: MamInvestorPage(
              showBackButton: false,
              initialAccountId: _selectedInvestorAccountId,
              initialAccountDetails: _investorAccountDetails(
                _selectedInvestorAccountId!,
              ),
              onBack: popSubView,
              onExploreAvailable: () => _selectTab(2),
              onOpenDeposit: widget.onOpenDeposit,
              onOpenWithdraw: widget.onOpenWithdraw,
              onAccountUpdated: (updatedAccount) {
                setState(() {
                  final idx = _investorAccounts.indexWhere(
                    (account) => account.accountId == updatedAccount.accountId,
                  );
                  if (idx != -1) {
                    _investorAccounts[idx] = updatedAccount;
                  } else {
                    _investorAccounts = [..._investorAccounts, updatedAccount];
                  }
                });
                unawaited(_loadMamInvestments());
              },
            ),
          ),
        ),
      );
    }

    final investorsBadgeCount = _investorAccounts.length >= _investments.length
        ? _investorAccounts.length
        : _investments.length;

    return wrapStandalonePopScope(
      Scaffold(
        backgroundColor: c.bg,
        body: SafeArea(
          child: Column(
            children: [
              MamTopBar(
                activeTab: _tab,
                mastersCount: _masters.length,
                investorsCount: investorsBadgeCount,
                availableCount: _availableTotal > 0
                    ? _availableTotal
                    : _availablePools.length,
                showBackButton: widget.showBackButton,
                canPopRoute: widget.onBack != null || Navigator.canPop(context),
                onBack: _handleBack,
                onSelectTab: _selectTab,
              ),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 580),
                    child: IndexedStack(
                      index: _tab,
                      children: [
                        MamManagerTabView(
                          masters: _masters,
                          isLoading: _isLoadingMamAccounts,
                          error: _mamAccountsError,
                          searchController: _managerSearchController,
                          searchQuery: _managerSearchQuery,
                          selectedFilter: _managerStatusFilter,
                          updatingMasterLogins: _mamStatusUpdating,
                          onRefresh: _loadMamAccounts,
                          onRetry: _loadMamAccounts,
                          onCreateMaster: _openCreateMasterSheet,
                          onSelectFilter: (filter) =>
                              setState(() => _managerStatusFilter = filter),
                          onClearSearch: () {
                            _managerSearchDebounce?.cancel();
                            _managerSearchController.clear();
                            setState(() => _managerSearchQuery = '');
                          },
                          onOpenMaster: _openMasterDetails,
                          onDepositMaster: _depositToMaster,
                          onWithdrawMaster: _withdrawFromMaster,
                          onToggleMasterStatus: _toggleMasterStatus,
                          onOpenMasterQuotes: widget.onOpenQuotes == null
                              ? null
                              : (master) => widget.onOpenQuotes!(master.login),
                        ),
                        MamInvestorTabView(
                          accounts: _investorAccounts,
                          isLoading: _investorAccountsLoading,
                          error: _investorAccountsError,
                          onRefresh: _loadMamInvestments,
                          onRetry: _loadMamInvestments,
                          onExploreAvailable: () => _selectTab(2),
                          onOpenAccountDetails: (account) =>
                              _openInvestorAccountDetails(account.accountId),
                        ),
                        MamAvailableTabView(
                          pools: _availablePools,
                          totalCount: _availableTotal,
                          currentPage: _availablePage,
                          pageSize: _availablePageSize,
                          avgProfitShare: _avgProfitShare,
                          isLoading: _availableLoading,
                          error: _availableError,
                          searchController: _availableSearchController,
                          searchQuery: _availableSearchQuery,
                          selectedFilter: _availableFilter,
                          investingPoolIds: _investingManagerIds,
                          onRefresh: _loadAvailableManagers,
                          onRetry: _loadAvailableManagers,
                          onSelectFilter: (filter) =>
                              setState(() => _availableFilter = filter),
                          onClearSearch: () {
                            _availableSearchDebounce?.cancel();
                            _availableSearchController.clear();
                            setState(() {
                              _availableSearchQuery = '';
                              _availablePage = 1;
                            });
                            if (_tab == 2) {
                              _loadAvailableManagers();
                            }
                          },
                          onViewPool: _viewAvailableManager,
                          onInvestPool: _investInManager,
                          onPreviousPage: () {
                            if (_availablePage <= 1 || _availableLoading) {
                              return;
                            }
                            setState(() => _availablePage--);
                            _loadAvailableManagers();
                          },
                          onNextPage: () {
                            final totalPages =
                                (_availableTotal / _availablePageSize)
                                    .ceil()
                                    .clamp(1, 999999);
                            if (_availablePage >= totalPages ||
                                _availableLoading) {
                              return;
                            }
                            setState(() => _availablePage++);
                            _loadAvailableManagers();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
