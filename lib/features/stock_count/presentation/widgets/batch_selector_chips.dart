import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../shared/models/models.dart';
import '../../../scanner/state/scanner_providers.dart';

/// Displays selectable existing batch chips for an item in the active branch
/// without exposing system quantities (safe for blind counting).
class BatchSelectorChips extends ConsumerWidget {
  const BatchSelectorChips({
    super.key,
    required this.itemId,
    required this.branchId,
    required this.selectedBatchNo,
    required this.onSelected,
  });

  final String itemId;
  final String branchId;
  final String selectedBatchNo;
  final void Function(BatchModel batch) onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batchesAsync = ref.watch(
      itemBatchesProvider((itemId: itemId, branchId: branchId)),
    );

    return batchesAsync.maybeWhen(
      data: (batches) {
        final visible = batches
            .where((b) => b.batchNo.trim().isNotEmpty && b.batchNo != '-')
            .toList();
        if (visible.isEmpty) return const SizedBox.shrink();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Select Existing Batch (Tap to fill)',
              style: AppTextStyles.caption.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: visible.map((b) {
                final isSelected =
                    selectedBatchNo.trim().toLowerCase() ==
                    b.batchNo.trim().toLowerCase();
                final expText = b.expDate != null
                    ? ' · Exp ${b.expDate!.day}/${b.expDate!.month}/${b.expDate!.year}'
                    : '';
                final mrpText = (b.mrp != null && b.mrp! > 0)
                    ? ' · MRP ₹${_fmtPrice(b.mrp!)}'
                    : '';
                return ChoiceChip(
                  label: Text(
                    '${b.batchNo}$expText$mrpText',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? Colors.white
                          : AppColors.textPrimary,
                    ),
                  ),
                  selected: isSelected,
                  selectedColor: AppColors.primaryBlue,
                  backgroundColor: AppColors.surfaceAlt,
                  side: BorderSide(
                    color: isSelected
                        ? AppColors.primaryBlue
                        : AppColors.border,
                  ),
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => onSelected(b),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }

  static String _fmtPrice(num price) {
    final d = price.toDouble();
    return d % 1 == 0 ? d.toInt().toString() : d.toStringAsFixed(2);
  }
}
