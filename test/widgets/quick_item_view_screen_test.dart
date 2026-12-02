import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:urban_pets_verify/features/scanner/presentation/screens/quick_item_view_screen.dart';
import 'package:urban_pets_verify/shared/models/models.dart';

import '../helpers/test_harness.dart';

void main() {
  final testItem = ItemModel(
    id: '101',
    name: 'Pedigree Adult Meat & Rice 3kg',
    sku: 'PED-101',
    barcode: '8901234567890',
  );

  testWidgets(
    'QuickItemViewScreen renders branch-wise batches and quantities for staff',
    (tester) async {
      useTallViewport(tester);
      final itemsRepo = FakeItemRepository()
        ..branchBatchesByItem = {
          '101': [
            BranchBatchesModel(
              branchId: '1',
              branchName: 'Motera',
              totalQty: 50,
              batches: [
                BatchModel(
                  batchNo: 'XYZ',
                  expDate: DateTime.now().add(const Duration(days: 60)),
                  systemQty: 50,
                  hasSystemQty: true,
                  mrp: 900,
                  rackSection: 'Aisle 3, Shelf B',
                ),
              ],
            ),
            BranchBatchesModel(
              branchId: '2',
              branchName: 'Satellite',
              totalQty: 12,
              batches: [
                BatchModel(
                  batchNo: 'SAT-1',
                  expDate: DateTime.now().add(const Duration(days: 15)),
                  systemQty: 12,
                  hasSystemQty: true,
                ),
              ],
            ),
          ],
        };

      await pumpScreen(
        tester,
        QuickItemViewScreen(item: testItem),
        user: staffUser,
        items: itemsRepo,
      );

      expect(find.text('Item Details'), findsOneWidget);
      expect(find.text('Pedigree Adult Meat & Rice 3kg'), findsOneWidget);
      expect(find.text('Item ID: #101'), findsOneWidget);
      expect(find.text('PED-101'), findsOneWidget);
      expect(find.text('8901234567890'), findsOneWidget);

      expect(find.text('Motera'), findsOneWidget);
      expect(find.text('Total: 50 qty'), findsOneWidget);
      expect(find.text('Batch: XYZ'), findsOneWidget);
      expect(find.text('50 qty'), findsOneWidget);
      expect(find.text('Rack: Aisle 3, Shelf B'), findsOneWidget);

      expect(find.text('Satellite'), findsOneWidget);
      expect(find.text('Total: 12 qty'), findsOneWidget);
      expect(find.text('Batch: SAT-1'), findsOneWidget);
      expect(find.text('12 qty'), findsOneWidget);

      expect(find.text('Stock & Expiry Check'), findsOneWidget);
      expect(find.text('Start Stock Count'), findsOneWidget);
      expect(find.text('Verify Expiry Date'), findsOneWidget);
    },
  );

  testWidgets('QuickItemViewScreen toggles zero qty batches on demand', (
    tester,
  ) async {
    useTallViewport(tester);
    final itemsRepo = FakeItemRepository()
      ..branchBatchesByItem = {
        '101': [
          BranchBatchesModel(
            branchId: '1',
            branchName: 'Motera',
            totalQty: 5,
            batches: [
              BatchModel(
                batchNo: 'ACTIVE-1',
                systemQty: 5,
                hasSystemQty: true,
              ),
              BatchModel(
                batchNo: 'OLD-0',
                systemQty: 0,
                hasSystemQty: true,
              ),
            ],
          ),
        ],
      };

    await pumpScreen(
      tester,
      QuickItemViewScreen(item: testItem),
      user: staffUser,
      items: itemsRepo,
    );

    expect(find.text('Batch: ACTIVE-1'), findsOneWidget);
    expect(find.text('Batch: OLD-0'), findsNothing);

    await tester.tap(find.text('Show 0 qty'));
    await tester.pumpAndSettle();

    expect(find.text('Batch: OLD-0'), findsOneWidget);
    expect(find.text('0 qty'), findsOneWidget);
  });

  testWidgets('QuickItemViewScreen handles narrow 320px screen with long names without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final itemsRepo = FakeItemRepository()
      ..branchBatchesByItem = {
        '101': [
          BranchBatchesModel(
            branchId: '1',
            branchName: 'Ahmedabad Super Long Branch Name Motera Flagship',
            totalQty: 1500,
            batches: [
              BatchModel(
                batchNo: 'VERY-LONG-BATCH-IDENTIFIER-2026-9999',
                expDate: DateTime.now().add(const Duration(days: 45)),
                systemQty: 1500,
                hasSystemQty: true,
                mrp: 1999,
              ),
            ],
          ),
        ],
      };

    await pumpScreen(
      tester,
      QuickItemViewScreen(item: testItem),
      user: staffUser,
      items: itemsRepo,
    );

    expect(find.text('Total: 1500 qty'), findsOneWidget);
    expect(find.text('1500 qty'), findsOneWidget);
  });
}
