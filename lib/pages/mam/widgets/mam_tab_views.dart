import 'package:crm_app/app_haptics.dart';
import 'package:crm_app/pages/mam/models/mam_models.dart';
import 'package:crm_app/pages/mam/widgets/mam_shared_widgets.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lucide_flutter/lucide_flutter.dart';

/// Tab 0 view displaying MAM master node management, summary KPIs, and search/filters.
class MamManagerTabView extends StatelessWidget {
  const MamManagerTabView({
    super.key,
    required this.masters,
    required this.isLoading,
    this.error,
    required this.searchController,
    required this.searchQuery,
    required this.selectedFilter,
    required this.updatingMasterLogins,
    required this.onRefresh,
    required this.onRetry,
    required this.onCreateMaster,
    required this.onSelectFilter,
    required this.onClearSearch,
    required this.onOpenMaster,
    required this.onDepositMaster,
    required this.onWithdrawMaster,
    required this.onToggleMasterStatus,
    this.onOpenMasterQuotes,
  });

  final List<MamMasterAccount> masters;
  final bool isLoading;
  final String? error;
  final TextEditingController searchController;
  final String searchQuery;
  final String selectedFilter;
  final Set<String> updatingMasterLogins;
  final Future<void> Function() onRefresh;
  final VoidCallback onRetry;
  final VoidCallback onCreateMaster;
  final ValueChanged<String> onSelectFilter;
  final VoidCallback onClearSearch;
  final ValueChanged<MamMasterAccount> onOpenMaster;
  final ValueChanged<MamMasterAccount> onDepositMaster;
  final ValueChanged<MamMasterAccount> onWithdrawMaster;
  final ValueChanged<MamMasterAccount> onToggleMasterStatus;
  final ValueChanged<MamMasterAccount>? onOpenMasterQuotes;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final query = searchQuery.trim().toLowerCase();
    final filtered = masters
        .where((master) {
          final statusMatches =
              selectedFilter == 'All Masters' ||
              master.status == selectedFilter;
          final queryMatches =
              query.isEmpty ||
              master.name.toLowerCase().contains(query) ||
              master.login.toLowerCase().contains(query);
          return statusMatches && queryMatches;
        })
        .toList(growable: false);

    final showSkeleton = isLoading && masters.isEmpty;
    final skeletonSamples = MamMasterAccount.skeletonSamples();
    final metricSource = showSkeleton ? skeletonSamples : masters;

    final totalAum = metricSource.fold<double>(
      0.0,
      (acc, m) => acc + m.totalAum,
    );
    final activeMastersCount = metricSource
        .where((m) => m.status == 'Active')
        .length;
    final totalInvestorsCount = metricSource.fold<int>(
      0,
      (acc, m) => acc + m.investorsCount,
    );
    final hasActiveFilters =
        searchQuery.trim().isNotEmpty ||
        (selectedFilter.isNotEmpty && selectedFilter != 'All Masters');

    return RefreshIndicator(
      color: MamColors.brandBlue,
      onRefresh: () {
        AppHaptics.selectionClick();
        return onRefresh();
      },
      child: CustomScrollView(
        key: const PageStorageKey<String>('mam-manager-tab'),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                MamFeatureBanner(
                  icon: LucideIcons.crown,
                  title: 'Create Master Node',
                  tag: 'MAM LEADER',
                  subtitle: 'Set allocation rules, profit share %, and accept investor capital',
                  actionLabel: 'Create Master Node',
                  onAction: onCreateMaster,
                ),
                const SizedBox(height: 12),
                MamSkeletonizer(
                  enabled: showSkeleton,
                  child: Row(
                    children: [
                      Expanded(
                        child: MamMetricCard(
                          label: 'MANAGED AUM',
                          value: formatMamCurrency(totalAum),
                          subtext: 'Combined capital',
                          icon: LucideIcons.wallet,
                          accent: c.blue,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: MamMetricCard(
                          label: 'ACTIVE NODES',
                          value: '$activeMastersCount',
                          subtext: 'Live masters',
                          icon: LucideIcons.server,
                          accent: c.green,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: MamMetricCard(
                          label: 'INVESTORS',
                          value: '$totalInvestorsCount',
                          subtext: 'Connected followers',
                          icon: LucideIcons.usersRound,
                          accent: c.gold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                MamSearchAndFilters(
                  controller: searchController,
                  query: searchQuery,
                  hintText: 'Search master nodes by name or login...',
                  filters: const ['All Masters', 'Active', 'Paused'],
                  selectedFilter: selectedFilter,
                  onSelectFilter: onSelectFilter,
                  onClearQuery: onClearSearch,
                ),
                const SizedBox(height: 12),
              ]),
            ),
          ),
          if (showSkeleton)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
              sliver: SliverList.builder(
                itemCount: skeletonSamples.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: IgnorePointer(
                    child: MamSkeletonizer(
                      enabled: true,
                      child: MamMasterNodeCard(
                        master: skeletonSamples[index],
                        isUpdatingStatus: false,
                        onTap: () {},
                        onDeposit: () {},
                        onWithdraw: () {},
                        onToggleStatus: () {},
                      ),
                    ),
                  ),
                ),
              ),
            )
          else if (error != null && masters.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverToBoxAdapter(
                child: MamErrorState(
                  message: error!,
                  loading: isLoading,
                  onRetry: onRetry,
                ),
              ),
            )
          else if (filtered.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverToBoxAdapter(
                child: MamEmptyState(
                  icon: LucideIcons.searchX,
                  title: 'No Master Accounts Found',
                  message: masters.isNotEmpty || hasActiveFilters
                      ? 'Try clearing your search query or switching filters.'
                      : 'Create a master node to start managing pooled capital.',
                  actionLabel: masters.isNotEmpty || hasActiveFilters
                      ? 'Reset filters'
                      : null,
                  onAction: masters.isNotEmpty || hasActiveFilters
                      ? () {
                          onClearSearch();
                          onSelectFilter('All Masters');
                        }
                      : null,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
              sliver: SliverList.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final master = filtered[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MamMasterNodeCard(
                      master: master,
                      isUpdatingStatus: updatingMasterLogins.contains(
                        master.login,
                      ),
                      onTap: () => onOpenMaster(master),
                      onDeposit: () => onDepositMaster(master),
                      onWithdraw: () => onWithdrawMaster(master),
                      onToggleStatus: () => onToggleMasterStatus(master),
                      onOpenQuotes: onOpenMasterQuotes == null
                          ? null
                          : () => onOpenMasterQuotes!(master),
                    ),
                  );
                },
              ),
            ),
          if (isLoading && masters.isNotEmpty)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(14, 8, 14, 90),
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tab 1 view displaying client MAM investor accounts, summary KPIs, and skeleton loader.
class MamInvestorTabView extends StatelessWidget {
  const MamInvestorTabView({
    super.key,
    required this.accounts,
    required this.isLoading,
    this.error,
    required this.onRefresh,
    required this.onRetry,
    required this.onExploreAvailable,
    required this.onOpenAccountDetails,
  });

  final List<MamInvestorAccount> accounts;
  final bool isLoading;
  final String? error;
  final Future<void> Function() onRefresh;
  final VoidCallback onRetry;
  final VoidCallback onExploreAvailable;
  final ValueChanged<MamInvestorAccount> onOpenAccountDetails;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final hasAccounts = accounts.isNotEmpty;
    final showSkeleton = isLoading && !hasAccounts;
    final skeletonSamples = MamInvestorAccount.skeletonSamples();
    final metricSource = showSkeleton ? skeletonSamples : accounts;
    final totalBalance = metricSource.fold<double>(
      0.0,
      (sum, account) => sum + account.balance,
    );

    return RefreshIndicator(
      color: MamColors.brandBlue,
      onRefresh: () {
        AppHaptics.selectionClick();
        return onRefresh();
      },
      child: CustomScrollView(
        key: const PageStorageKey<String>('mam-investor-tab'),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: c.card,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: c.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.blueLight,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: c.blueBorder),
                        ),
                        child: Icon(
                          LucideIcons.usersRound,
                          color: c.blue,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Investor Accounts',
                              style: GoogleFonts.inter(
                                color: c.text,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Select an account to view its investment workspace',
                              style: TextStyle(color: c.muted, fontSize: 11),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: isLoading
                            ? null
                            : () {
                                AppHaptics.selectionClick();
                                onRefresh();
                              },
                        tooltip: 'Refresh',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: Icon(
                          LucideIcons.refreshCw,
                          color: isLoading ? c.muted : c.blue,
                          size: 18,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (hasAccounts || showSkeleton) ...[
                  MamSkeletonizer(
                    enabled: showSkeleton,
                    child: Row(
                      children: [
                        Expanded(
                          child: MamMetricCard(
                            label: 'INVESTMENT ACCOUNTS',
                            value: '${metricSource.length}',
                            subtext: 'Live from backend',
                            icon: LucideIcons.wallet,
                            accent: c.blue,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: MamMetricCard(
                            label: 'CURRENT BALANCE',
                            value: formatMamCurrency(totalBalance),
                            subtext: 'Across MAM accounts',
                            icon: LucideIcons.wallet,
                            accent: c.green,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
              ]),
            ),
          ),
          if (showSkeleton)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
              sliver: SliverList.builder(
                itemCount: skeletonSamples.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: IgnorePointer(
                    child: MamSkeletonizer(
                      enabled: true,
                      child: MamInvestorAccountCard(
                        account: skeletonSamples[index],
                        onOpenDetails: () {},
                      ),
                    ),
                  ),
                ),
              ),
            )
          else if (error != null && !hasAccounts)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverToBoxAdapter(
                child: MamErrorState(
                  message: error!,
                  loading: isLoading,
                  onRetry: onRetry,
                ),
              ),
            )
          else if (!hasAccounts)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverToBoxAdapter(
                child: MamEmptyState(
                  icon: LucideIcons.wallet,
                  title: 'No MAM investments yet',
                  message: 'Explore available managers and create your first investment account.',
                  actionLabel: 'Explore Available Managers',
                  onAction: onExploreAvailable,
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
              sliver: SliverList.builder(
                itemCount: accounts.length,
                itemBuilder: (context, index) {
                  final account = accounts[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MamInvestorAccountCard(
                      account: account,
                      onOpenDetails: () => onOpenAccountDetails(account),
                    ),
                  );
                },
              ),
            ),
          if (isLoading && hasAccounts)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(8),
                child: Center(child: LinearProgressIndicator()),
              ),
            ),
        ],
      ),
    );
  }
}

/// Tab 2 view displaying discoverable MAM pools, risk filters, and pagination.
class MamAvailableTabView extends StatelessWidget {
  const MamAvailableTabView({
    super.key,
    required this.pools,
    required this.totalCount,
    required this.currentPage,
    this.pageSize = 10,
    required this.avgProfitShare,
    required this.isLoading,
    this.error,
    required this.searchController,
    required this.searchQuery,
    required this.selectedFilter,
    required this.investingPoolIds,
    required this.onRefresh,
    required this.onRetry,
    required this.onSelectFilter,
    required this.onClearSearch,
    required this.onViewPool,
    required this.onInvestPool,
    required this.onPreviousPage,
    required this.onNextPage,
  });

  final List<AvailableMamPool> pools;
  final int totalCount;
  final int currentPage;
  final int pageSize;
  final double avgProfitShare;
  final bool isLoading;
  final String? error;
  final TextEditingController searchController;
  final String searchQuery;
  final String selectedFilter;
  final Set<String> investingPoolIds;
  final Future<void> Function() onRefresh;
  final VoidCallback onRetry;
  final ValueChanged<String> onSelectFilter;
  final VoidCallback onClearSearch;
  final ValueChanged<AvailableMamPool> onViewPool;
  final ValueChanged<AvailableMamPool> onInvestPool;
  final VoidCallback onPreviousPage;
  final VoidCallback onNextPage;

  @override
  Widget build(BuildContext context) {
    final c = MamColors.of(context);
    final filtered = pools
        .where((pool) {
          if (selectedFilter == 'Low Risk') {
            return pool.riskScore.toLowerCase() == 'low';
          }
          if (selectedFilter == 'Medium Risk') {
            return pool.riskScore.toLowerCase() == 'medium';
          }
          if (selectedFilter == 'High Risk') {
            return pool.riskScore.toLowerCase() == 'high';
          }
          return true;
        })
        .toList(growable: false);

    final showSkeleton = isLoading && pools.isEmpty;
    final skeletonSamples = AvailableMamPool.skeletonSamples();
    final hasActiveFilters =
        searchQuery.trim().isNotEmpty ||
        (selectedFilter.isNotEmpty && selectedFilter != 'All Pools');
    final totalPages = pageSize > 0
        ? (totalCount / pageSize).ceil().clamp(1, 999999)
        : 1;
    final showPagination =
        !showSkeleton && error == null && totalCount > pageSize;

    return RefreshIndicator(
      color: MamColors.brandBlue,
      onRefresh: () {
        AppHaptics.selectionClick();
        return onRefresh();
      },
      child: CustomScrollView(
        key: const PageStorageKey<String>('mam-available-tab'),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                MamSkeletonizer(
                  enabled: showSkeleton,
                  child: Row(
                    children: [
                      Expanded(
                        child: MamMetricCard(
                          label: 'AVAILABLE MANAGERS',
                          value: showSkeleton
                              ? '${skeletonSamples.length}'
                              : '$totalCount',
                          subtext: 'Active MAM accounts',
                          icon: LucideIcons.users,
                          accent: c.blue,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: MamMetricCard(
                          label: 'PAGE AVG SHARE',
                          value: showSkeleton
                              ? '15.0%'
                              : '${avgProfitShare.toStringAsFixed(1)}%',
                          subtext: 'Returned by backend',
                          icon: LucideIcons.percent,
                          accent: c.green,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                MamSearchAndFilters(
                  controller: searchController,
                  query: searchQuery,
                  hintText: 'Search manager, account name or login ID...',
                  filters: const [
                    'All Pools',
                    'Low Risk',
                    'Medium Risk',
                    'High Risk',
                  ],
                  selectedFilter: selectedFilter,
                  onSelectFilter: onSelectFilter,
                  onClearQuery: onClearSearch,
                ),
                const SizedBox(height: 12),
              ]),
            ),
          ),
          if (showSkeleton)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
              sliver: SliverList.builder(
                itemCount: skeletonSamples.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: IgnorePointer(
                    child: MamSkeletonizer(
                      enabled: true,
                      child: MamAvailablePoolCard(
                        manager: skeletonSamples[index],
                        isInvesting: false,
                        onView: () {},
                        onInvest: () {},
                      ),
                    ),
                  ),
                ),
              ),
            )
          else if (error != null)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverToBoxAdapter(
                child: MamErrorState(
                  message: error!,
                  loading: isLoading,
                  onRetry: onRetry,
                ),
              ),
            )
          else if (filtered.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              sliver: SliverToBoxAdapter(
                child: MamEmptyState(
                  icon: LucideIcons.searchX,
                  title: 'No Master Pools Found',
                  message: 'Try adjusting your search keywords or risk filter selection.',
                  actionLabel: hasActiveFilters ? 'Reset filters' : null,
                  onAction: hasActiveFilters
                      ? () {
                          onClearSearch();
                          onSelectFilter('All Pools');
                        }
                      : null,
                ),
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsets.fromLTRB(14, 0, 14, showPagination ? 10 : 90),
              sliver: SliverList.builder(
                itemCount: filtered.length,
                itemBuilder: (context, index) {
                  final manager = filtered[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: MamAvailablePoolCard(
                      manager: manager,
                      isInvesting: investingPoolIds.contains(manager.id),
                      onView: () => onViewPool(manager),
                      onInvest: () => onInvestPool(manager),
                    ),
                  );
                },
              ),
            ),
          if (showPagination)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 90),
              sliver: SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Page $currentPage of $totalPages',
                        style: TextStyle(color: c.muted, fontSize: 11),
                      ),
                      Row(
                        children: [
                          IconButton(
                            onPressed: currentPage > 1 && !isLoading
                                ? () {
                                    AppHaptics.selectionClick();
                                    onPreviousPage();
                                  }
                                : null,
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: const Icon(LucideIcons.chevronLeft),
                          ),
                          IconButton(
                            onPressed: currentPage < totalPages && !isLoading
                                ? () {
                                    AppHaptics.selectionClick();
                                    onNextPage();
                                  }
                                : null,
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: const Icon(LucideIcons.chevronRight),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
