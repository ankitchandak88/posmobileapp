import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../shared/models/models.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../auth/state/auth_providers.dart';
import '../../../dashboard/state/dashboard_providers.dart';
import '../../state/scanner_providers.dart';

/// Read-only Quick Item View screen showing product details, active batches
/// grouped branch-wise with live remaining quantities, expiry dates, and
/// quick launch actions.
class QuickItemViewScreen extends ConsumerStatefulWidget {
  const QuickItemViewScreen({super.key, required this.item, this.taskId});

  final ItemModel item;
  final String? taskId;

  @override
  ConsumerState<QuickItemViewScreen> createState() =>
      _QuickItemViewScreenState();
}

class _QuickItemViewScreenState extends ConsumerState<QuickItemViewScreen> {
  bool _showZeroQty = false;

  String _formatQty(num qty) {
    if (qty % 1 == 0) return qty.toInt().toString();
    return qty.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final auth = ref.watch(authControllerProvider);
    final branches = ref.watch(branchesProvider).value;
    final selectedBranchId = ref.watch(selectedBranchIdProvider);
    final userBranchId = auth.user?.branchId;
    final preferredBranchId =
        selectedBranchId ??
        userBranchId ??
        (branches != null && branches.isNotEmpty ? branches.first.id : null);

    final branchBatchesAsync = ref.watch(
      itemBatchesByBranchProvider((
        itemId: item.id,
        preferredBranchId: preferredBranchId,
      )),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Item Details'),
        backgroundColor: AppColors.navy,
        actions: [
          IconButton(
            tooltip: 'Scan Another Barcode',
            icon: const Icon(
              Icons.qr_code_scanner_rounded,
              color: Colors.white,
            ),
            onPressed: () => context.push(
              '/scanner',
              extra: {'mode': 'view', 'taskId': widget.taskId},
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Primary Product Header Card
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppColors.infoBg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: AppColors.info.withValues(alpha: 0.18),
                          ),
                        ),
                        child: const Icon(
                          Icons.inventory_2_rounded,
                          color: AppColors.info,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.name,
                              style: AppTextStyles.bodyStrong.copyWith(
                                fontSize: 15,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Item ID: #${item.id}',
                              style: AppTextStyles.caption.copyWith(
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: AppSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('SKU Code', style: AppTextStyles.caption),
                            const SizedBox(height: 2),
                            Text(
                              item.sku.isNotEmpty ? item.sku : '-',
                              style: AppTextStyles.barcode,
                            ),
                          ],
                        ),
                      ),
                      if (item.barcode != null && item.barcode!.isNotEmpty)
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Barcode / EAN',
                                style: AppTextStyles.caption,
                              ),
                              const SizedBox(height: 2),
                              Text(item.barcode!, style: AppTextStyles.barcode),
                            ],
                          ),
                        ),
                      if (item.mrp != null)
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('MRP', style: AppTextStyles.caption),
                              const SizedBox(height: 2),
                              Text(
                                '₹${item.mrp}',
                                style: AppTextStyles.bodyStrong.copyWith(
                                  color: AppColors.success,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 2. Branch-Wise Batches, Stock Qty & Expiry
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Branch-Wise Batches & Stock',
                    style: AppTextStyles.h3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _showZeroQty = !_showZeroQty),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _showZeroQty
                          ? AppColors.primaryBlue.withValues(alpha: 0.1)
                          : AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: _showZeroQty
                            ? AppColors.primaryBlue
                            : AppColors.border,
                      ),
                    ),
                    child: Text(
                      _showZeroQty ? 'Showing 0 qty' : 'Show 0 qty',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _showZeroQty
                            ? AppColors.primaryBlue
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            branchBatchesAsync.when(
              data: (branchList) {
                if (branchList.isEmpty) {
                  return AppCard(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.info_outline_rounded,
                          color: AppColors.textMuted,
                          size: 20,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            'No branch stock records found.',
                            style: AppTextStyles.caption,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return Column(
                  children: branchList.map((branchGroup) {
                    final isCurrentBranch =
                        preferredBranchId != null &&
                        branchGroup.branchId == preferredBranchId;
                    final visibleBatches = _showZeroQty
                        ? branchGroup.batches
                        : branchGroup.batches
                              .where((b) => (b.systemQty ?? 0) > 0)
                              .toList();

                    return Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.md),
                      child: AppCard(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Branch Header Row
                            Row(
                              children: [
                                Icon(
                                  Icons.store_mall_directory_rounded,
                                  size: 18,
                                  color: isCurrentBranch
                                      ? AppColors.primaryBlue
                                      : AppColors.navy,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      Text(
                                        branchGroup.branchName,
                                        style: AppTextStyles.bodyStrong
                                            .copyWith(
                                              fontSize: 15,
                                              color: AppColors.navy,
                                            ),
                                      ),
                                      if (isCurrentBranch)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.infoBg,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: const Text(
                                            'Current',
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.primaryBlue,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: branchGroup.totalQty > 0
                                        ? AppColors.successBg
                                        : AppColors.surfaceAlt,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'Total: ${_formatQty(branchGroup.totalQty)} qty',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: branchGroup.totalQty > 0
                                          ? AppColors.success
                                          : AppColors.textMuted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: AppSpacing.md),
                            if (visibleBatches.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Text(
                                  branchGroup.batches.isEmpty
                                      ? 'No active batches in ${branchGroup.branchName}.'
                                      : 'No in-stock batches (toggle "Show 0 qty" above to inspect exhausted batches).',
                                  style: AppTextStyles.captionMuted,
                                ),
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: visibleBatches.length,
                                separatorBuilder: (_, __) =>
                                    const Divider(height: AppSpacing.sm),
                                itemBuilder: (context, idx) {
                                  final b = visibleBatches[idx];
                                  final qty = b.systemQty ?? 0;
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 3,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  const Icon(
                                                    Icons.layers_outlined,
                                                    size: 15,
                                                    color: AppColors.navy,
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Flexible(
                                                    child: Text(
                                                      'Batch: ${b.batchNo}',
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: AppTextStyles
                                                          .bodyStrong
                                                          .copyWith(
                                                            fontSize: 13,
                                                          ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 2),
                                              Wrap(
                                                spacing: 8,
                                                children: [
                                                  Text(
                                                    b.expDate != null
                                                        ? 'Exp: ${b.expDate!.day}/${b.expDate!.month}/${b.expDate!.year}'
                                                        : 'Exp: -',
                                                    style:
                                                        AppTextStyles.caption,
                                                  ),
                                                  if (b.mrp != null &&
                                                      b.mrp! > 0)
                                                    Text(
                                                      'MRP: ₹${_formatQty(b.mrp!)}',
                                                      style:
                                                          AppTextStyles.caption,
                                                    ),
                                                  if (b.rackSection != null &&
                                                      b.rackSection!.isNotEmpty)
                                                    Text(
                                                      'Rack: ${b.rackSection}',
                                                      style: AppTextStyles
                                                          .captionMuted,
                                                    ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(width: AppSpacing.sm),
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.end,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: qty > 0
                                                    ? AppColors.primaryBlue
                                                          .withValues(
                                                            alpha: 0.1,
                                                          )
                                                    : AppColors.surfaceAlt,
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                              child: Text(
                                                '${_formatQty(qty)} qty',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  color: qty > 0
                                                      ? AppColors.primaryBlue
                                                      : AppColors.textMuted,
                                                ),
                                              ),
                                            ),
                                            if (b.expDate != null) ...[
                                              const SizedBox(height: 4),
                                              _ExpiryBadge(expDate: b.expDate!),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
              loading: () => const ShimmerListPlaceholder(itemCount: 2),
              error: (e, _) => ErrorState(
                message: e.toString(),
                onRetry: () => ref.invalidate(
                  itemBatchesByBranchProvider((
                    itemId: item.id,
                    preferredBranchId: preferredBranchId,
                  )),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // 3. Quick Actions
            Text('Actions for this Product', style: AppTextStyles.h3),
            const SizedBox(height: AppSpacing.md),
            AppButton(
              label: 'Stock & Expiry Check',
              icon: Icons.fact_check_rounded,
              onPressed: () {
                context.push(
                  '/stock-and-expiry',
                  extra: {'item': item, 'batch': null, 'taskId': widget.taskId},
                );
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: 'Start Stock Count',
              variant: AppButtonVariant.secondary,
              icon: Icons.inventory_2_outlined,
              onPressed: () {
                context.push(
                  '/stock-count',
                  extra: {'item': item, 'batch': null, 'taskId': widget.taskId},
                );
              },
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              label: 'Verify Expiry Date',
              variant: AppButtonVariant.secondary,
              icon: Icons.event_available_outlined,
              onPressed: () {
                context.push(
                  '/expiry-check',
                  extra: {'item': item, 'batch': null, 'taskId': widget.taskId},
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpiryBadge extends StatelessWidget {
  const _ExpiryBadge({required this.expDate});
  final DateTime expDate;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(expDate.year, expDate.month, expDate.day);
    final days = target.difference(today).inDays;

    final Color bgColor;
    final Color textColor;
    final String label;

    if (days < 0) {
      bgColor = AppColors.criticalBg;
      textColor = AppColors.critical;
      label = 'Expired';
    } else if (days <= 30) {
      bgColor = AppColors.criticalBg;
      textColor = AppColors.critical;
      label = '$days d left';
    } else if (days <= 90) {
      bgColor = AppColors.warningBg;
      textColor = AppColors.warning;
      label = '$days d left';
    } else {
      bgColor = AppColors.successBg;
      textColor = AppColors.success;
      label = '$days d left';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
