import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../shared/models/models.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../auth/state/auth_providers.dart';
import '../../../dashboard/state/dashboard_providers.dart';
import '../../../stock_count/presentation/widgets/quantity_stepper.dart';
import '../../data/purchase_order_model.dart';
import '../../state/purchase_providers.dart';

/// Staged item line grouped under a single Supplier / Purchase Order before
/// submitting to POS.
class _InwardDraftLine {
  const _InwardDraftLine({
    required this.item,
    this.poItemId,
    required this.qty,
    required this.costPrice,
    required this.mrp,
    required this.expDate,
    this.batchNo,
  });

  final ItemModel item;
  final String? poItemId;
  final num qty;
  final double costPrice;
  final double mrp;
  final DateTime expDate;
  final String? batchNo;
}

/// Supplier Inward / Purchase Order Screen:
/// - New Supplier Inward: Select a Supplier, add multiple items (Qty, editable
///   Purchase Rate, compulsory MRP, compulsory Expiry Date, optional Batch) into
///   one grouped list, and generate a single Open Purchase Order in POS without
///   modifying Stock Count (`observations`) or live stock.
/// - Existing PO Receive: Select an Open Purchase Order, scan/pick its items
///   with compulsory MRP & Expiry Date and editable Purchase Rate, and submit
///   directly to `/purchase-orders/{id}/inward`.
class InwardEntryScreen extends ConsumerStatefulWidget {
  const InwardEntryScreen({
    super.key,
    this.initialSupplier,
    this.initialPO,
    this.item,
    this.batch,
  });

  final SupplierModel? initialSupplier;
  final PurchaseOrderModel? initialPO;
  final ItemModel? item;
  final BatchModel? batch;

  @override
  ConsumerState<InwardEntryScreen> createState() => _InwardEntryScreenState();
}

class _InwardEntryScreenState extends ConsumerState<InwardEntryScreen> {
  PurchaseOrderModel? _selectedPO;
  SupplierModel? _selectedSupplier;
  ItemModel? _currentItem;
  BatchModel? _currentBatch;

  final List<_InwardDraftLine> _draftLines = [];
  bool _isSubmitting = false;
  String? _submitError;

  num? _inwardQty;
  final _mrpController = TextEditingController();
  final _costPriceController = TextEditingController();
  final _batchController = TextEditingController();
  final _dateController = TextEditingController();
  final _remarksController = TextEditingController();
  DateTime? _expDate;
  String? _dateParseError;

  Set<String> get _inwardedPoItemIds =>
      _draftLines.map((e) => e.item.id).toSet();

  @override
  void initState() {
    super.initState();
    _selectedPO = widget.initialPO ?? ref.read(selectedPurchaseOrderProvider);
    if (_selectedPO != null) {
      _selectedSupplier = SupplierModel(
        id: _selectedPO!.supplierId,
        name: _selectedPO!.supplierName,
        phone: _selectedPO!.supplierPhone,
      );
    } else {
      _selectedSupplier = widget.initialSupplier ?? ref.read(selectedSupplierProvider);
    }

    if (widget.item != null) {
      _loadItemIntoEditor(widget.item!, batch: widget.batch);
    }
  }

  @override
  void dispose() {
    _mrpController.dispose();
    _costPriceController.dispose();
    _batchController.dispose();
    _dateController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  String _formatPrice(num value) {
    final d = value.toDouble();
    return d == d.roundToDouble() ? d.toInt().toString() : d.toStringAsFixed(2);
  }

  void _loadItemIntoEditor(
    ItemModel item, {
    PurchaseOrderItemModel? matchedPo,
    BatchModel? batch,
  }) {
    _currentItem = item;
    _currentBatch = batch;
    _inwardQty = null;
    _submitError = null;
    _dateParseError = null;

    final resolvedPo = matchedPo ?? _findMatchingPoItem(item);

    final num? initialMrp = (resolvedPo != null && resolvedPo.mrp > 0)
        ? resolvedPo.mrp
        : (batch?.mrp != null && batch!.mrp! > 0 ? batch.mrp : item.mrp);
    _mrpController.text =
        (initialMrp != null && initialMrp > 0) ? _formatPrice(initialMrp) : '';

    final num? initialCost = (resolvedPo != null && resolvedPo.costPrice > 0)
        ? resolvedPo.costPrice
        : item.costPrice;
    _costPriceController.text = (initialCost != null && initialCost >= 0)
        ? _formatPrice(initialCost)
        : '';

    _batchController.clear();
    _dateController.clear();
    _expDate = null;

    if (batch != null) {
      _batchController.text = batch.batchNo;
      if (batch.expDate != null) {
        _expDate = batch.expDate;
        _dateController.text = _formatDisplayDate(batch.expDate!);
      }
    } else if (resolvedPo != null) {
      if (resolvedPo.batchNo != null && resolvedPo.batchNo!.isNotEmpty) {
        _batchController.text = resolvedPo.batchNo!;
      }
      if (resolvedPo.expDate != null && resolvedPo.expDate!.isNotEmpty) {
        final parsed = DateTime.tryParse(resolvedPo.expDate!);
        if (parsed != null) {
          _expDate = parsed;
          _dateController.text = _formatDisplayDate(parsed);
        }
      }
    }
  }

  PurchaseOrderItemModel? _findMatchingPoItem(ItemModel item) {
    if (_selectedPO == null) return null;
    for (final poItem in _selectedPO!.items) {
      if (poItem.itemId == item.id) return poItem;
      if (poItem.barcode != null &&
          poItem.barcode!.isNotEmpty &&
          (poItem.barcode == item.sku || poItem.barcode == item.barcode)) {
        return poItem;
      }
      if (poItem.itemCode != null &&
          poItem.itemCode!.isNotEmpty &&
          (poItem.itemCode == item.sku || poItem.itemCode == item.barcode)) {
        return poItem;
      }
    }
    return null;
  }

  /// Finds matching PO item from the selected Purchase Order
  PurchaseOrderItemModel? get _matchedPoItem =>
      _currentItem == null ? null : _findMatchingPoItem(_currentItem!);

  String _formatDisplayDate(DateTime dt) {
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  String _formatIsoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  DateTime? _parseManualDate(String raw) {
    final clean = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.length == 8) {
      final day = int.tryParse(clean.substring(0, 2));
      final month = int.tryParse(clean.substring(2, 4));
      final year = int.tryParse(clean.substring(4, 8));
      if (day != null && month != null && year != null) {
        if (month >= 1 && month <= 12 && day >= 1 && day <= 31 && year >= 2020 && year <= 2045) {
          return DateTime(year, month, day);
        }
      }
    } else if (clean.length == 6) {
      final month = int.tryParse(clean.substring(0, 2));
      final year = int.tryParse(clean.substring(2, 6));
      if (month != null && year != null) {
        if (month >= 1 && month <= 12 && year >= 2020 && year <= 2045) {
          final lastDay = DateTime(year, month + 1, 0).day;
          return DateTime(year, month, lastDay);
        }
      }
    }
    return null;
  }

  void _onDateTextChanged(String value) {
    final clean = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (clean.isEmpty) {
      setState(() {
        _expDate = null;
        _dateParseError = null;
      });
      return;
    }
    if (clean.length == 6 || clean.length == 8) {
      final parsed = _parseManualDate(clean);
      if (parsed != null) {
        setState(() {
          _expDate = parsed;
          _dateParseError = null;
        });
      } else {
        setState(() {
          _dateParseError = 'Invalid date. Use DDMMYYYY or MMYYYY';
        });
      }
    } else {
      setState(() {
        _dateParseError = 'Format: DDMMYYYY or MMYYYY';
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _expDate ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2045),
    );
    if (picked != null) {
      setState(() {
        _expDate = picked;
        _dateController.text = _formatDisplayDate(picked);
        _dateParseError = null;
      });
    }
  }

  void _addQty(num delta) {
    HapticFeedback.selectionClick();
    setState(() => _inwardQty = (_inwardQty ?? 0) + delta);
  }

  void _setQty(num? val) {
    HapticFeedback.selectionClick();
    setState(() => _inwardQty = val);
  }

  void _showErrorSnack(String message, {Color backgroundColor = AppColors.critical}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
      ),
    );
  }

  void _clearCurrentEditor() {
    _currentItem = null;
    _currentBatch = null;
    _inwardQty = null;
    _mrpController.clear();
    _costPriceController.clear();
    _batchController.clear();
    _dateController.clear();
    _expDate = null;
    _dateParseError = null;
  }

  void _editDraftLine(int index) {
    final line = _draftLines[index];
    setState(() {
      _draftLines.removeAt(index);
      _currentItem = line.item;
      _currentBatch = null;
      _inwardQty = line.qty;
      _costPriceController.text = _formatPrice(line.costPrice);
      _mrpController.text = _formatPrice(line.mrp);
      _batchController.text = line.batchNo ?? '';
      _expDate = line.expDate;
      _dateController.text = _formatDisplayDate(line.expDate);
      _dateParseError = null;
      _submitError = null;
    });
  }

  void _showRemarksModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: AppSpacing.md,
            right: AppSpacing.md,
            top: AppSpacing.md,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + AppSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Inward Remarks', style: AppTextStyles.h3),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _remarksController,
                autofocus: true,
                maxLines: 3,
                decoration: InputDecoration(
                  hintText: 'Invoice no, delivery challan, condition…',
                  hintStyle: AppTextStyles.captionMuted,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              AppButton(
                label: 'Done',
                onPressed: () {
                  setState(() {});
                  Navigator.pop(ctx);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showPurchaseOrderPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => _PurchaseOrderPickerSheet(
        selectedSupplierId: _selectedSupplier?.id,
        onSelected: (po) {
          setState(() {
            _selectedPO = po;
            _selectedSupplier = SupplierModel(
              id: po.supplierId,
              name: po.supplierName,
              phone: po.supplierPhone,
            );
            _draftLines.clear();
          });
          ref.read(selectedPurchaseOrderProvider.notifier).state = po;
          ref.read(selectedSupplierProvider.notifier).state = _selectedSupplier;
          Navigator.pop(ctx);
        },
      ),
    );
  }

  void _showSupplierPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => _SupplierPickerSheet(
        onSelected: (supplier) {
          setState(() {
            if (_selectedSupplier?.id != supplier.id) {
              _draftLines.clear();
            }
            _selectedSupplier = supplier;
            _selectedPO = null;
          });
          ref.read(selectedSupplierProvider.notifier).state = supplier;
          ref.read(selectedPurchaseOrderProvider.notifier).state = null;
          Navigator.pop(ctx);
        },
      ),
    );
  }

  void _showPoItemsChecklist() {
    if (_selectedPO == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => _PoItemsChecklistSheet(
        po: _selectedPO!,
        inwardedItemIds: _inwardedPoItemIds,
        onItemSelected: (poItem) {
          Navigator.pop(ctx);
          setState(() {
            _loadItemIntoEditor(
              ItemModel(
                id: poItem.itemId,
                name: poItem.name,
                sku: poItem.itemCode ?? poItem.barcode ?? '',
                barcode: poItem.barcode,
                mrp: poItem.mrp,
                costPrice: poItem.costPrice,
              ),
              matchedPo: poItem,
            );
          });
        },
      ),
    );
  }

  Future<void> _scanBarcode() async {
    if (_selectedSupplier == null && _selectedPO == null) {
      _showErrorSnack(
        'Please select a Supplier or Purchase Order first.',
        backgroundColor: AppColors.warning,
      );
      _showSupplierPicker();
      return;
    }

    final scannedItem = await context.push(
      '/scanner',
      extra: {'mode': 'inward', 'supplier': _selectedSupplier},
    );

    if (scannedItem != null && scannedItem is ItemModel) {
      setState(() {
        _loadItemIntoEditor(scannedItem);
      });
    }
  }

  Future<void> _searchProduct() async {
    if (_selectedSupplier == null && _selectedPO == null) {
      _showErrorSnack(
        'Please select a Supplier or Purchase Order first.',
        backgroundColor: AppColors.warning,
      );
      _showSupplierPicker();
      return;
    }

    final selectedItem = await context.push(
      '/product-search',
      extra: {'mode': 'inward', 'supplier': _selectedSupplier},
    );

    if (selectedItem != null && selectedItem is ItemModel) {
      setState(() {
        _loadItemIntoEditor(selectedItem);
      });
    }
  }

  _InwardDraftLine? _validateCurrentLine() {
    if (_currentItem == null) {
      _showErrorSnack('Please scan or select a product.');
      return null;
    }

    if (_inwardQty == null || _inwardQty! <= 0) {
      _showErrorSnack('Please enter inward quantity before saving.');
      return null;
    }

    final costRaw = _costPriceController.text.trim();
    final costPrice = double.tryParse(costRaw);
    if (costPrice == null || costPrice < 0) {
      _showErrorSnack('Please enter a valid Purchase Rate (Cost Price).');
      return null;
    }

    final mrpRaw = _mrpController.text.trim();
    final mrp = double.tryParse(mrpRaw);
    if (mrp == null || mrp <= 0) {
      _showErrorSnack('MRP is compulsory and must be greater than 0.');
      return null;
    }

    final rawDate = _dateController.text.trim();
    if (rawDate.isNotEmpty) {
      final parsed = _parseManualDate(rawDate);
      if (parsed != null) {
        _expDate = parsed;
      } else if (_expDate == null) {
        _showErrorSnack('Invalid expiry date format. Use DDMMYYYY or MMYYYY.');
        return null;
      }
    }

    if (_expDate == null) {
      _showErrorSnack('Expiry Date is compulsory.');
      return null;
    }

    final matchedPo = _matchedPoItem;
    if (_selectedPO != null && matchedPo == null) {
      _showErrorSnack(
        'This item is not in PO #${_selectedPO!.poNumber}. Clear the PO to generate a new PO.',
      );
      return null;
    }

    final batchText = _batchController.text.trim();

    return _InwardDraftLine(
      item: _currentItem!,
      poItemId: matchedPo?.poItemId,
      qty: _inwardQty!,
      costPrice: costPrice,
      mrp: mrp,
      expDate: _expDate!,
      batchNo: batchText.isNotEmpty ? batchText : _currentBatch?.batchNo,
    );
  }

  void _addCurrentAndNextItem() {
    if (_selectedSupplier == null && _selectedPO == null) {
      _showErrorSnack('Please select a Supplier or Purchase Order.');
      return;
    }

    final line = _validateCurrentLine();
    if (line == null) return;

    final supplierLabel =
        _selectedSupplier?.name ?? _selectedPO?.supplierName ?? 'Supplier';

    setState(() {
      _draftLines.add(line);
      _clearCurrentEditor();
      _submitError = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added to $supplierLabel (${_draftLines.length} item${_draftLines.length == 1 ? '' : 's'}). Scan next item or generate PO.',
        ),
        backgroundColor: AppColors.success,
      ),
    );
  }

  Future<void> _submitGroupedPO({bool includeCurrent = false}) async {
    if (_selectedSupplier == null && _selectedPO == null) {
      _showErrorSnack('Please select a Supplier or Purchase Order.');
      return;
    }

    if (includeCurrent && _currentItem != null) {
      final line = _validateCurrentLine();
      if (line == null) return;
      setState(() {
        _draftLines.add(line);
        _clearCurrentEditor();
      });
    }

    if (_draftLines.isEmpty) {
      _showErrorSnack('Add at least one item before submitting.');
      return;
    }

    if (_selectedPO != null && _draftLines.any((l) => l.poItemId == null)) {
      _showErrorSnack(
        'One or more items are not linked to PO #${_selectedPO!.poNumber}.',
      );
      return;
    }

    final repo = ref.read(purchaseRepositoryProvider);
    final branches = ref.read(branchesProvider).value;
    final branchId = ref.read(selectedBranchIdProvider) ??
        ref.read(authControllerProvider).user?.branchId ??
        (branches != null && branches.isNotEmpty ? branches.first.id : '1');
    final supplierId = _selectedSupplier?.id ?? _selectedPO?.supplierId ?? '1';
    final supplierName =
        _selectedSupplier?.name ?? _selectedPO?.supplierName ?? 'Supplier';
    final remarks = _remarksController.text.trim();

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      String summaryTitle;
      String confirmType;

      if (_selectedPO != null) {
        final itemsPayload = _draftLines
            .map((l) => {
                  'po_item_id': int.tryParse(l.poItemId!) ?? l.poItemId,
                  'received_qty': l.qty.toInt(),
                  'cost_price': l.costPrice,
                  'mrp': l.mrp,
                  if (l.batchNo != null && l.batchNo!.isNotEmpty)
                    'batch_no': l.batchNo,
                  'exp_date': _formatIsoDate(l.expDate),
                })
            .toList();

        await repo.inwardPurchaseOrder(
          poId: _selectedPO!.id,
          remarks: remarks.isEmpty ? null : remarks,
          items: itemsPayload,
        );
        summaryTitle =
            '${_selectedPO!.poNumber} ($supplierName • ${_draftLines.length} item${_draftLines.length == 1 ? '' : 's'})';
        confirmType = 'po_inward';
      } else {
        final itemsPayload = _draftLines
            .map((l) => {
                  'item_id': int.tryParse(l.item.id) ?? l.item.id,
                  'qty': l.qty,
                  'cost_price': l.costPrice,
                  'mrp': l.mrp,
                  if (l.batchNo != null && l.batchNo!.isNotEmpty)
                    'batch_no': l.batchNo,
                  'exp_date': _formatIsoDate(l.expDate),
                })
            .toList();

        final createdPo = await repo.createPurchaseOrder(
          supplierId: supplierId,
          branchId: branchId,
          remarks: remarks.isEmpty ? null : remarks,
          items: itemsPayload,
        );
        summaryTitle =
            '${createdPo.poNumber} ($supplierName • ${createdPo.items.isNotEmpty ? createdPo.items.length : _draftLines.length} item${_draftLines.length == 1 ? '' : 's'})';
        confirmType = 'purchase_order';
      }

      if (!mounted) return;
      ref.read(selectedPurchaseOrderProvider.notifier).state = null;
      ref.read(selectedSupplierProvider.notifier).state = null;
      ref.invalidate(purchaseOrdersProvider);
      ref.invalidate(openPurchaseOrdersProvider);

      setState(() {
        _isSubmitting = false;
        _selectedPO = null;
        _selectedSupplier = null;
        _draftLines.clear();
        _clearCurrentEditor();
        _remarksController.clear();
      });

      context.pushReplacement(
        '/submission-confirmation',
        extra: {
          'itemName': summaryTitle,
          'type': confirmType,
        },
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _isSubmitting = false;
        _submitError = msg;
      });
      _showErrorSnack(msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final matchedPo = _matchedPoItem;
    final totalDraftQty = _draftLines.fold<num>(0, (acc, l) => acc + l.qty);
    final totalDraftAmt =
        _draftLines.fold<double>(0, (acc, l) => acc + (l.qty * l.costPrice));

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          ref.read(selectedPurchaseOrderProvider.notifier).state = null;
          ref.read(selectedSupplierProvider.notifier).state = null;
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Inward / Purchase Order'),
          actions: [
            Container(
              margin: const EdgeInsets.only(right: AppSpacing.md),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.primaryBlue.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.primaryBlueLight,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.receipt_long_rounded,
                    color: AppColors.primaryBlue,
                    size: 13,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _selectedPO != null ? 'PO-Linked Mode' : 'New PO (Grouped)',
                    style: const TextStyle(
                      color: AppColors.primaryBlue,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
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
              // STEP 1: PO / Supplier Card
              AppCard(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(
                                _selectedPO != null
                                    ? Icons.receipt_long_rounded
                                    : Icons.local_shipping_rounded,
                                size: 16,
                                color: AppColors.primaryBlue,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _selectedPO != null
                                      ? 'Step 1: Purchase Order'
                                      : 'Step 1: Supplier / PO',
                                  style: AppTextStyles.label.copyWith(fontSize: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (_selectedPO != null || _selectedSupplier != null) ...[
                          TextButton(
                            onPressed: _showPurchaseOrderPicker,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(50, 24),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text('Select PO', style: TextStyle(fontSize: 12)),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            onPressed: () {
                              setState(() {
                                _selectedPO = null;
                                _selectedSupplier = null;
                                _draftLines.clear();
                              });
                              ref.read(selectedPurchaseOrderProvider.notifier).state = null;
                              ref.read(selectedSupplierProvider.notifier).state = null;
                            },
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(40, 24),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text(
                              'Clear',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.critical,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Case A: Existing Open PO Selected
                    if (_selectedPO != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                          border: Border.all(color: AppColors.primaryBlueLight),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryBlue,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    _selectedPO!.poNumber,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _selectedPO!.supplierName,
                                    style: AppTextStyles.bodyStrong.copyWith(fontSize: 14),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    'PO Items: ${_selectedPO!.items.length} (${_selectedPO!.totalQty} units)',
                                    style: AppTextStyles.captionMuted.copyWith(fontSize: 11),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  '${_inwardedPoItemIds.length} of ${_selectedPO!.items.length} added',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: _inwardedPoItemIds.length == _selectedPO!.items.length
                                        ? AppColors.success
                                        : AppColors.primaryBlue,
                                  ),
                                ),
                              ],
                            ),
                            if (_selectedPO!.items.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: _selectedPO!.items.isEmpty
                                      ? 0
                                      : (_inwardedPoItemIds.length / _selectedPO!.items.length),
                                  backgroundColor: AppColors.border,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    _inwardedPoItemIds.length == _selectedPO!.items.length
                                        ? AppColors.success
                                        : AppColors.primaryBlue,
                                  ),
                                  minHeight: 5,
                                ),
                              ),
                            ],
                            const SizedBox(height: 8),
                            InkWell(
                              onTap: _showPoItemsChecklist,
                              borderRadius: BorderRadius.circular(6),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.format_list_bulleted_rounded,
                                      size: 15,
                                      color: AppColors.primaryBlue,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'View PO Checklist (${_selectedPO!.items.length} items)',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryBlue,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ]
                    // Case B: Supplier Selected -> New Grouped PO
                    else if (_selectedSupplier != null) ...[
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBlue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.business_rounded,
                              color: AppColors.primaryBlue,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _selectedSupplier!.name,
                                  style: AppTextStyles.bodyStrong.copyWith(fontSize: 15),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (_selectedSupplier!.mobile != null || _selectedSupplier!.phone != null) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    _selectedSupplier!.mobile ?? _selectedSupplier!.phone ?? '',
                                    style: AppTextStyles.captionMuted.copyWith(fontSize: 11),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: _showSupplierPicker,
                            child: const Text('Change', style: TextStyle(fontSize: 12)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'All items added below will be grouped into 1 Purchase Order for this supplier.',
                        style: AppTextStyles.captionMuted.copyWith(fontSize: 11),
                      ),
                    ]
                    // Case C: Neither Supplier nor PO selected
                    else ...[
                      InkWell(
                        onTap: _showSupplierPicker,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                            border: Border.all(color: AppColors.primaryBlueLight),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: const BoxDecoration(
                                  color: AppColors.primaryBlue,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.local_shipping_rounded,
                                  color: Colors.white,
                                  size: 16,
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Select Supplier (Create New PO)',
                                      style: TextStyle(
                                        color: AppColors.primaryBlue,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    Text(
                                      'Group multiple items into 1 Purchase Order',
                                      style: TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: AppColors.primaryBlue,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: _showPurchaseOrderPicker,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceAlt,
                            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.receipt_long_rounded, size: 15, color: AppColors.textSecondary),
                              SizedBox(width: 6),
                              Text(
                                'Or Select Existing Open PO',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),

              // GROUPED ITEMS CARD (shows all staged items grouped under current supplier)
              if (_draftLines.isNotEmpty) ...[
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.playlist_add_check_rounded,
                            size: 18,
                            color: AppColors.primaryBlue,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${_selectedSupplier?.name ?? _selectedPO?.supplierName ?? 'Supplier'} (${_draftLines.length} item${_draftLines.length == 1 ? '' : 's'})',
                              style: AppTextStyles.bodyStrong.copyWith(fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 0,
                            child: Text(
                              'Qty: ${_formatPrice(totalDraftQty)} • ₹${totalDraftAmt.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.success,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Divider(height: 1),
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _draftLines.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, i) {
                          final line = _draftLines[i];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        line.item.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        'Qty: ${_formatPrice(line.qty)} • Rate: ₹${_formatPrice(line.costPrice)} • MRP: ₹${_formatPrice(line.mrp)}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                      Text(
                                        'Exp: ${_formatDisplayDate(line.expDate)}'
                                        '${line.batchNo != null && line.batchNo!.isNotEmpty ? ' • Batch: ${line.batchNo}' : ''}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.primaryBlue,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                    color: AppColors.primaryBlue,
                                  ),
                                  tooltip: 'Edit item',
                                  onPressed: _isSubmitting ? null : () => _editDraftLine(i),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: AppColors.critical,
                                  ),
                                  tooltip: 'Remove item',
                                  onPressed: _isSubmitting
                                      ? null
                                      : () {
                                          setState(() => _draftLines.removeAt(i));
                                        },
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],

              // STEP 2: Product Barcode Scan / Lookup
              if (_currentItem == null)
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    children: [
                      const Icon(
                        Icons.qr_code_scanner_rounded,
                        size: 40,
                        color: AppColors.primaryBlue,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _draftLines.isEmpty
                            ? 'Step 2: Add Product'
                            : 'Add Another Item to Group',
                        style: AppTextStyles.h3.copyWith(fontSize: 15),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _selectedPO != null
                            ? 'Scan incoming box barcode to match with PO #${_selectedPO!.poNumber}.'
                            : 'Scan barcode or search item to add to this supplier PO.',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.captionMuted,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: ElevatedButton.icon(
                              icon: const Icon(Icons.qr_code_scanner, size: 18),
                              label: const Text('Scan Barcode'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryBlue,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                                ),
                              ),
                              onPressed: _scanBarcode,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: OutlinedButton.icon(
                              icon: const Icon(Icons.search, size: 18),
                              label: const Text('Search Item'),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primaryBlue,
                                side: const BorderSide(color: AppColors.primaryBlueLight),
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                                ),
                              ),
                              onPressed: _searchProduct,
                            ),
                          ),
                        ],
                      ),
                      if (_selectedPO != null && _selectedPO!.items.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        TextButton.icon(
                          icon: const Icon(Icons.touch_app_rounded, size: 16),
                          label: const Text('Or tap item from PO checklist'),
                          onPressed: _showPoItemsChecklist,
                        ),
                      ],
                    ],
                  ),
                )
              else ...[
                // Scanned Product Card with PO Matching Status
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBlue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                            ),
                            child: const Icon(
                              Icons.inventory_2_rounded,
                              color: AppColors.primaryBlue,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _currentItem!.name,
                                  style: AppTextStyles.h3.copyWith(fontSize: 15),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'SKU / Code: ${_currentItem!.sku}',
                                  style: AppTextStyles.captionMuted,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 18),
                            tooltip: 'Clear product',
                            onPressed: () => setState(_clearCurrentEditor),
                          ),
                        ],
                      ),

                      // PO Match Status Banner
                      if (_selectedPO != null) ...[
                        const SizedBox(height: 10),
                        if (matchedPo != null)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: AppColors.successBg,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: AppColors.success.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.verified_rounded,
                                  size: 16,
                                  color: AppColors.success,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'PO Match: Ordered ${matchedPo.orderedQty} units in #${_selectedPO!.poNumber}'
                                    '${matchedPo.receivedQty > 0 ? " (Received: ${matchedPo.receivedQty})" : ""}',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.success,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                            decoration: BoxDecoration(
                              color: AppColors.warning.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: AppColors.warning.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 16,
                                  color: AppColors.warning,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Extra Item: Not listed in Purchase Order #${_selectedPO!.poNumber}.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.warning,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // Inward Quantity Card
                AppCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: 12,
                  ),
                  child: Column(
                    children: [
                      Text(
                        'Inward Quantity *',
                        style: AppTextStyles.label.copyWith(fontSize: 12),
                      ),
                      const SizedBox(height: 8),
                      QuantityStepper(
                        value: _inwardQty,
                        onChanged: (v) => setState(() => _inwardQty = v),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            _QuickQtyChip(label: '+1', onTap: () => _addQty(1)),
                            const SizedBox(width: 8),
                            _QuickQtyChip(label: '+5', onTap: () => _addQty(5)),
                            const SizedBox(width: 8),
                            _QuickQtyChip(label: '+10', onTap: () => _addQty(10)),
                            if (matchedPo != null && matchedPo.orderedQty > 0) ...[
                              const SizedBox(width: 8),
                              _QuickQtyChip(
                                label: 'Match PO (${matchedPo.orderedQty.toInt()})',
                                onTap: () => _setQty(matchedPo.orderedQty),
                              ),
                            ],
                            const SizedBox(width: 8),
                            _QuickQtyChip(
                              label: 'Reset',
                              isReset: true,
                              onTap: () => _setQty(null),
                            ),
                          ],
                        ),
                      ),

                      if (matchedPo != null) ...[
                        const SizedBox(height: 8),
                        if (_inwardQty == null)
                          Text(
                            'Enter arrived quantity to compare with ordered ${matchedPo.orderedQty} units',
                            style: AppTextStyles.captionMuted.copyWith(fontSize: 11),
                          )
                        else if (_inwardQty == matchedPo.orderedQty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.successBg,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '✓ Exact Match with PO quantity (${matchedPo.orderedQty.toInt()} units)',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.success,
                              ),
                            ),
                          )
                        else if (_inwardQty! > matchedPo.orderedQty)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.warning.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '⚠️ Excess Delivery: +${(_inwardQty! - matchedPo.orderedQty).toInt()} extra units than ordered!',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.warning,
                              ),
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.primaryBlue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Shortage: ${(matchedPo.orderedQty - _inwardQty!).toInt()} units pending from supplier',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryBlue,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // Pricing Card: Editable Purchase Rate + Compulsory MRP
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.currency_rupee_rounded,
                            size: 16,
                            color: AppColors.primaryBlue,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Purchase Rate & MRP *',
                              style: AppTextStyles.label.copyWith(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _costPriceController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'^\d*\.?\d{0,2}'),
                                ),
                              ],
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: 'Purchase Rate (₹) *',
                                hintText: '0.00',
                                prefixText: '₹ ',
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                                  borderSide: const BorderSide(color: AppColors.border),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(
                            child: TextField(
                              controller: _mrpController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              inputFormatters: [
                                FilteringTextInputFormatter.allow(
                                  RegExp(r'^\d*\.?\d{0,2}'),
                                ),
                              ],
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: 'MRP (₹) *',
                                hintText: '0.00',
                                prefixText: '₹ ',
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                                  borderSide: const BorderSide(color: AppColors.border),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // Batch & Compulsory Expiry Date Card
                AppCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.event_available_rounded,
                            size: 16,
                            color: AppColors.primaryBlue,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Batch & Expiry Date *',
                              style: AppTextStyles.label.copyWith(fontSize: 12),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _batchController,
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Batch Number (Optional)',
                          hintText: 'e.g. A2301',
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                            borderSide: const BorderSide(color: AppColors.border),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      TextField(
                        controller: _dateController,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Expiry Date *',
                          hintText: 'DDMMYYYY (e.g. 15102026) or MMYYYY',
                          helperText: _expDate != null
                              ? 'Valid date: ${_formatDisplayDate(_expDate!)}'
                              : 'Required — Format: DDMMYYYY or MMYYYY',
                          helperStyle: TextStyle(
                            color: _expDate != null ? AppColors.success : AppColors.textMuted,
                            fontSize: 11,
                            fontWeight: _expDate != null ? FontWeight.w600 : FontWeight.normal,
                          ),
                          errorText: _dateParseError,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                            borderSide: const BorderSide(color: AppColors.border),
                          ),
                          suffixIcon: IconButton(
                            icon: const Icon(
                              Icons.calendar_month_rounded,
                              color: AppColors.primaryBlue,
                            ),
                            tooltip: 'Open Calendar',
                            onPressed: _pickDate,
                          ),
                        ),
                        onChanged: _onDateTextChanged,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],

              if (_selectedSupplier != null || _selectedPO != null)
                _CompactPillButton(
                  icon: _remarksController.text.trim().isNotEmpty
                      ? Icons.check_circle_rounded
                      : Icons.edit_note_rounded,
                  label: _remarksController.text.trim().isNotEmpty
                      ? 'Remarks: ${_remarksController.text.trim()}'
                      : 'Add PO / Inward Remarks (Optional)',
                  color: _remarksController.text.trim().isNotEmpty
                      ? AppColors.primaryBlue
                      : AppColors.textSecondary,
                  onTap: _showRemarksModal,
                ),

              if (_submitError != null) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  _submitError!,
                  style: const TextStyle(color: AppColors.critical, fontSize: 12),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
        bottomNavigationBar: (_currentItem == null && _draftLines.isEmpty)
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_currentItem != null) ...[
                        AppButton(
                          label: 'Add Item & Scan Next',
                          onPressed: _isSubmitting ? null : _addCurrentAndNextItem,
                        ),
                        const SizedBox(height: 6),
                        AppButton(
                          label: _selectedPO != null
                              ? 'Add & Receive PO (${_draftLines.length + 1} item${_draftLines.isEmpty ? '' : 's'})'
                              : 'Add & Generate PO (${_draftLines.length + 1} item${_draftLines.isEmpty ? '' : 's'})',
                          variant: AppButtonVariant.secondary,
                          loading: _isSubmitting,
                          onPressed: _isSubmitting
                              ? null
                              : () => _submitGroupedPO(includeCurrent: true),
                        ),
                      ] else if (_draftLines.isNotEmpty) ...[
                        AppButton(
                          label: _selectedPO != null
                              ? 'Receive PO (${_draftLines.length} item${_draftLines.length == 1 ? '' : 's'})'
                              : 'Generate Purchase Order (${_draftLines.length} item${_draftLines.length == 1 ? '' : 's'})',
                          loading: _isSubmitting,
                          onPressed: _isSubmitting
                              ? null
                              : () => _submitGroupedPO(includeCurrent: false),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// Bottom Sheet for selecting a Purchase Order (PO)
class _PurchaseOrderPickerSheet extends ConsumerStatefulWidget {
  const _PurchaseOrderPickerSheet({
    this.selectedSupplierId,
    required this.onSelected,
  });

  final String? selectedSupplierId;
  final ValueChanged<PurchaseOrderModel> onSelected;

  @override
  ConsumerState<_PurchaseOrderPickerSheet> createState() => _PurchaseOrderPickerSheetState();
}

class _PurchaseOrderPickerSheetState extends ConsumerState<_PurchaseOrderPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _isLoadingPo = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final posAsync = ref.watch(purchaseOrdersProvider(widget.selectedSupplierId));

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.md,
          right: AppSpacing.md,
          top: AppSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Select Purchase Order (PO)', style: AppTextStyles.h2),
                      Text(
                        'Option 1: PO-Linked Inward',
                        style: TextStyle(fontSize: 11, color: AppColors.primaryBlue, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search PO number or supplier name…',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                ),
                onChanged: (val) => setState(() => _query = val.trim().toLowerCase()),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: _isLoadingPo
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 8),
                            Text('Loading PO items…', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                          ],
                        ),
                      )
                    : posAsync.when(
                        data: (orders) {
                          final filtered = _query.isEmpty
                              ? orders
                              : orders.where((po) {
                                  return po.poNumber.toLowerCase().contains(_query) ||
                                      po.supplierName.toLowerCase().contains(_query);
                                }).toList();

                          if (filtered.isEmpty) {
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.receipt_long_outlined, size: 48, color: AppColors.textMuted),
                                  const SizedBox(height: 8),
                                  const Text(
                                    'No open purchase orders found.',
                                    style: TextStyle(color: AppColors.textSecondary),
                                  ),
                                  const SizedBox(height: 12),
                                  TextButton(
                                    onPressed: () => Navigator.pop(context),
                                    child: const Text('Cancel / Direct Inward'),
                                  ),
                                ],
                              ),
                            );
                          }

                          return ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (ctx, i) {
                              final po = filtered[i];
                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                leading: CircleAvatar(
                                  backgroundColor: AppColors.primaryBlue.withValues(alpha: 0.1),
                                  child: const Icon(Icons.receipt_long_rounded, color: AppColors.primaryBlue, size: 20),
                                ),
                                title: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppColors.primaryBlue,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        po.poNumber,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        po.supplierName,
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                subtitle: Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Row(
                                    children: [
                                      Text(
                                        '${po.totalItems} items (${po.totalQty} units)',
                                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                      ),
                                      if (po.poDate != null) ...[
                                        const SizedBox(width: 8),
                                        Text('• ${po.poDate}', style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                                      ],
                                    ],
                                  ),
                                ),
                                trailing: const Icon(Icons.chevron_right, size: 18),
                                onTap: () async {
                                  // If PO already has items, use directly
                                  if (po.items.isNotEmpty) {
                                    widget.onSelected(po);
                                    return;
                                  }

                                  // Otherwise fetch full details
                                  setState(() => _isLoadingPo = true);
                                  try {
                                    final fullPo = await ref
                                        .read(purchaseRepositoryProvider)
                                        .purchaseOrderDetail(po.id);
                                    if (mounted) {
                                      widget.onSelected(fullPo);
                                    }
                                  } catch (e) {
                                    // Fallback to basic PO model if detail fails
                                    if (mounted) {
                                      widget.onSelected(po);
                                    }
                                  } finally {
                                    if (mounted) setState(() => _isLoadingPo = false);
                                  }
                                },
                              );
                            },
                          );
                        },
                        loading: () => const Center(child: CircularProgressIndicator()),
                        error: (e, _) => Center(
                          child: Text('Failed to load purchase orders: $e',
                              style: const TextStyle(color: AppColors.critical)),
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

/// Bottom Sheet showing the complete checklist of items in the selected PO
class _PoItemsChecklistSheet extends StatelessWidget {
  const _PoItemsChecklistSheet({
    required this.po,
    required this.inwardedItemIds,
    required this.onItemSelected,
  });

  final PurchaseOrderModel po;
  final Set<String> inwardedItemIds;
  final ValueChanged<PurchaseOrderItemModel> onItemSelected;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('PO #${po.poNumber} Items', style: AppTextStyles.h2),
                      Text(
                        '${inwardedItemIds.length} of ${po.items.length} items checked in',
                        style: const TextStyle(fontSize: 12, color: AppColors.primaryBlue),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Tap any item to inward it directly without scanning:',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: po.items.isEmpty
                    ? const Center(
                        child: Text(
                          'No items found in this purchase order.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      )
                    : ListView.separated(
                        itemCount: po.items.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (ctx, i) {
                          final item = po.items[i];
                          final isInwarded = inwardedItemIds.contains(item.itemId);

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                            leading: Icon(
                              isInwarded ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                              color: isInwarded ? AppColors.success : AppColors.textMuted,
                              size: 22,
                            ),
                            title: Text(
                              item.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                                decoration: isInwarded ? TextDecoration.lineThrough : null,
                                color: isInwarded ? AppColors.textMuted : AppColors.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              'Ordered: ${item.orderedQty.toInt()} units'
                              '${item.barcode != null ? " • Barcode: ${item.barcode}" : ""}',
                              style: const TextStyle(fontSize: 11),
                            ),
                            trailing: isInwarded
                                ? const Chip(
                                    label: Text('Inwarded', style: TextStyle(fontSize: 10, color: AppColors.success)),
                                    backgroundColor: AppColors.successBg,
                                    visualDensity: VisualDensity.compact,
                                  )
                                : const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                            onTap: () => onItemSelected(item),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SupplierPickerSheet extends ConsumerStatefulWidget {
  const _SupplierPickerSheet({required this.onSelected});

  final ValueChanged<SupplierModel> onSelected;

  @override
  ConsumerState<_SupplierPickerSheet> createState() => _SupplierPickerSheetState();
}

class _SupplierPickerSheetState extends ConsumerState<_SupplierPickerSheet> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suppliersAsync = ref.watch(suppliersProvider);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.md,
          right: AppSpacing.md,
          top: AppSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Select Supplier', style: AppTextStyles.h2),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: 'Search supplier name or phone…',
                  prefixIcon: const Icon(Icons.search, size: 20),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
                  ),
                ),
                onChanged: (val) => setState(() => _query = val.trim().toLowerCase()),
              ),
              const SizedBox(height: AppSpacing.sm),
              Expanded(
                child: suppliersAsync.when(
                  data: (suppliers) {
                    final filtered = _query.isEmpty
                        ? suppliers
                        : suppliers.where((s) {
                            return s.name.toLowerCase().contains(_query) ||
                                (s.mobile != null && s.mobile!.contains(_query)) ||
                                (s.phone != null && s.phone!.contains(_query));
                          }).toList();

                    if (filtered.isEmpty) {
                      return const Center(
                        child: Text(
                          'No suppliers found matching search.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      );
                    }

                    return ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final s = filtered[i];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          leading: CircleAvatar(
                            backgroundColor: AppColors.primaryBlue.withValues(alpha: 0.1),
                            child: const Icon(Icons.local_shipping_outlined, color: AppColors.primaryBlue, size: 20),
                          ),
                          title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                          subtitle: (s.mobile != null || s.phone != null)
                              ? Text(s.mobile ?? s.phone ?? '', style: const TextStyle(fontSize: 12))
                              : null,
                          onTap: () => widget.onSelected(s),
                        );
                      },
                    );
                  },
                  loading: () => const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(
                    child: Text('Failed to load suppliers: $e', style: const TextStyle(color: AppColors.critical)),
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

class _CompactPillButton extends StatelessWidget {
  const _CompactPillButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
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

class _QuickQtyChip extends StatelessWidget {
  const _QuickQtyChip({
    required this.label,
    required this.onTap,
    this.isReset = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool isReset;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isReset
                ? AppColors.surfaceAlt
                : AppColors.primaryBlue.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isReset ? AppColors.border : AppColors.primaryBlueLight,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: isReset ? AppColors.textSecondary : AppColors.primaryBlue,
            ),
          ),
        ),
      ),
    );
  }
}
