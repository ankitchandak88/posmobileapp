import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:urban_pets_verify/features/purchase/data/purchase_order_model.dart';
import 'package:urban_pets_verify/features/purchase/presentation/screens/inward_entry_screen.dart';
import 'package:urban_pets_verify/shared/models/models.dart';

import '../helpers/test_harness.dart';

final testItem = ItemModel(
  id: '101',
  name: 'Pedigree Adult Meat & Rice 10kg',
  sku: 'PED-10K',
  mrp: 1250,
  costPrice: 900,
);

final testExtraItem = ItemModel(
  id: '999',
  name: 'Royal Canin Maxi Puppy 4kg',
  sku: 'RC-MAXI',
  mrp: 2900,
  costPrice: 2100,
);

const testSupplier = SupplierModel(
  id: '7',
  name: 'Mars Petcare India',
  mobile: '9876543210',
);

const testPO = PurchaseOrderModel(
  id: '501',
  poNumber: 'PO-2026-0042',
  supplierId: '7',
  supplierName: 'Mars Petcare India',
  branchId: '1',
  totalQty: 25,
  totalItems: 2,
  items: [
    PurchaseOrderItemModel(
      id: '1',
      poItemId: '1',
      itemId: '101',
      name: 'Pedigree Adult Meat & Rice 10kg',
      orderedQty: 10,
      costPrice: 880,
      mrp: 1250,
    ),
    PurchaseOrderItemModel(
      id: '2',
      poItemId: '2',
      itemId: '102',
      name: 'Whiskas Ocean Fish 3kg',
      orderedQty: 15,
      costPrice: 600,
      mrp: 900,
    ),
  ],
);

void main() {
  group('InwardEntryScreen', () {
    testWidgets('shows Supplier PO creation primary option and Existing PO option', (tester) async {
      useTallViewport(tester);
      await pumpScreen(
        tester,
        const InwardEntryScreen(),
        user: staffUser,
      );

      expect(find.text('Inward / Purchase Order'), findsOneWidget);
      expect(find.text('Select Supplier (Create New PO)'), findsOneWidget);
      expect(find.text('Or Select Existing Open PO'), findsOneWidget);
    });

    testWidgets('requires compulsory MRP and Expiry Date before submitting', (tester) async {
      useTallViewport(tester);
      final obsRepo = FakeObservationRepository();
      final purchaseRepo = FakePurchaseRepository();

      await pumpScreen(
        tester,
        InwardEntryScreen(
          initialSupplier: testSupplier,
          item: ItemModel(
            id: '101',
            name: 'Pedigree Adult Meat & Rice 10kg',
            sku: 'PED-10K',
            mrp: null,
            costPrice: 900,
          ),
        ),
        user: staffUser,
        observations: obsRepo,
        purchases: purchaseRepo,
      );

      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();

      // Try submitting without MRP
      await tester.tap(find.text('Add & Generate PO (1 item)'));
      await tester.pumpAndSettle();
      expect(find.text('MRP is compulsory and must be greater than 0.'), findsOneWidget);
      expect(purchaseRepo.createPoCalls, isEmpty);

      // Fill MRP, still missing Expiry Date
      await tester.enterText(find.widgetWithText(TextField, 'MRP (₹) *'), '1300');
      await tester.tap(find.text('Add & Generate PO (1 item)'));
      await tester.pumpAndSettle();
      expect(find.text('Expiry Date is compulsory.'), findsOneWidget);
      expect(purchaseRepo.createPoCalls, isEmpty);
      expect(obsRepo.submitCalls, isEmpty);
    });

    testWidgets('groups multiple items for a supplier into a single Purchase Order without calling observations', (tester) async {
      useTallViewport(tester);
      final obsRepo = FakeObservationRepository();
      final purchaseRepo = FakePurchaseRepository();

      await pumpScreen(
        tester,
        InwardEntryScreen(
          initialSupplier: testSupplier,
          item: testItem,
        ),
        user: staffUser,
        observations: obsRepo,
        purchases: purchaseRepo,
      );

      expect(find.text('Mars Petcare India'), findsOneWidget);
      expect(find.textContaining('Pedigree Adult Meat & Rice 10kg'), findsOneWidget);

      // Edit Purchase Rate & MRP & Qty & Expiry
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();

      await tester.enterText(find.widgetWithText(TextField, 'Purchase Rate (₹) *'), '925');
      await tester.enterText(find.widgetWithText(TextField, 'MRP (₹) *'), '1320');
      await tester.enterText(find.widgetWithText(TextField, 'Batch Number (Optional)'), 'MARS-B1');
      await tester.enterText(find.widgetWithText(TextField, 'Expiry Date *'), '25122026');
      await tester.pumpAndSettle();

      // Stage first item into supplier group
      await tester.tap(find.text('Add Item & Scan Next'));
      await tester.pumpAndSettle();

      // Grouped card appears under the supplier without firing any API call yet
      expect(purchaseRepo.createPoCalls, isEmpty);
      expect(obsRepo.submitCalls, isEmpty);
      expect(find.text('Mars Petcare India (1 item)'), findsOneWidget);
      expect(find.text('Qty: 3 • Rate: ₹925 • MRP: ₹1320'), findsOneWidget);
      expect(find.text('Generate Purchase Order (1 item)'), findsOneWidget);

      // Tap Edit on the grouped item to modify qty from 3 to 4
      await tester.tap(find.byTooltip('Edit item'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.add));
      await tester.pump();
      await tester.tap(find.text('Add Item & Scan Next'));
      await tester.pumpAndSettle();
      expect(find.text('Qty: 4 • Rate: ₹925 • MRP: ₹1320'), findsOneWidget);

      // Submit grouped PO
      await tester.tap(find.text('Generate Purchase Order (1 item)'));
      await tester.pumpAndSettle();

      expect(obsRepo.submitCalls, isEmpty);
      expect(purchaseRepo.createPoCalls, hasLength(1));
      final poCall = purchaseRepo.createPoCalls.single;
      expect(poCall['supplier_id'], '7');
      final items = poCall['items'] as List<Map<String, dynamic>>;
      expect(items, hasLength(1));
      expect(items.first['item_id'], 101);
      expect(items.first['qty'], 4);
      expect(items.first['cost_price'], 925.0);
      expect(items.first['mrp'], 1320.0);
      expect(items.first['batch_no'], 'MARS-B1');
      expect(items.first['exp_date'], '2026-12-25');
      expect(find.textContaining('ROUTE:/submission-confirmation'), findsOneWidget);
    });

    testWidgets('renders cleanly without overflow on narrow 320px screen', (tester) async {
      tester.view.physicalSize = const Size(640, 1280);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await pumpScreen(
        tester,
        InwardEntryScreen(
          initialSupplier: const SupplierModel(
            id: '7',
            name: 'ABK Imports & Veterinary Distributors Pvt. Ltd.',
          ),
          item: testItem,
        ),
        user: staffUser,
      );

      expect(find.text('Purchase Rate (₹) *'), findsOneWidget);
      expect(find.text('MRP (₹) *'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Clear button removes selected supplier and staged items', (tester) async {
      useTallViewport(tester);

      await pumpScreen(
        tester,
        InwardEntryScreen(
          initialSupplier: testSupplier,
          item: testItem,
        ),
        user: staffUser,
      );

      expect(find.text('Mars Petcare India'), findsOneWidget);
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      expect(find.text('Select Supplier (Create New PO)'), findsOneWidget);
      expect(find.text('Mars Petcare India'), findsNothing);
    });

    testWidgets('PO-Linked Inward submits to purchase-orders/{id}/inward with editable rate, MRP & expiry', (tester) async {
      useTallViewport(tester);
      final obsRepo = FakeObservationRepository();
      final purchaseRepo = FakePurchaseRepository();

      await pumpScreen(
        tester,
        InwardEntryScreen(
          initialPO: testPO,
          item: testItem,
        ),
        user: staffUser,
        observations: obsRepo,
        purchases: purchaseRepo,
      );

      expect(find.text('PO-Linked Mode'), findsOneWidget);
      expect(find.text('PO-2026-0042'), findsOneWidget);
      expect(find.textContaining('PO Match: Ordered 10 units in #PO-2026-0042'), findsOneWidget);

      await tester.tap(find.text('Match PO (10)'));
      await tester.pump();
      expect(find.textContaining('Exact Match with PO quantity (10 units)'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Expiry Date *'), '15082027');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add & Receive PO (1 item)'));
      await tester.pumpAndSettle();

      expect(obsRepo.submitCalls, isEmpty);
      expect(purchaseRepo.inwardPoCalls, hasLength(1));
      final call = purchaseRepo.inwardPoCalls.single;
      expect(call['po_id'], '501');
      final items = call['items'] as List<Map<String, dynamic>>;
      expect(items.single['po_item_id'], 1);
      expect(items.single['received_qty'], 10);
      expect(items.single['cost_price'], 880.0);
      expect(items.single['mrp'], 1250.0);
      expect(items.single['exp_date'], '2027-08-15');
    });

    testWidgets('Warns when an item is NOT in the selected Purchase Order', (tester) async {
      useTallViewport(tester);

      await pumpScreen(
        tester,
        InwardEntryScreen(
          initialPO: testPO,
          item: testExtraItem,
        ),
        user: staffUser,
      );

      expect(find.textContaining('Extra Item: Not listed in Purchase Order #PO-2026-0042'), findsOneWidget);
    });

    testWidgets('Real-time PO variance shows Shortage and Excess delivery alerts', (tester) async {
      useTallViewport(tester);

      await pumpScreen(
        tester,
        InwardEntryScreen(
          initialPO: testPO,
          item: testItem,
        ),
        user: staffUser,
      );

      await tester.tap(find.text('+5'));
      await tester.pump();
      expect(find.textContaining('Shortage: 5 units pending from supplier'), findsOneWidget);

      await tester.tap(find.text('+10'));
      await tester.pump();
      expect(find.textContaining('Excess Delivery: +5 extra units than ordered!'), findsOneWidget);
    });

    testWidgets('Tapping View PO Checklist opens sheet and selecting item loads it with cost & MRP', (tester) async {
      useTallViewport(tester);

      await pumpScreen(
        tester,
        const InwardEntryScreen(
          initialPO: testPO,
        ),
        user: staffUser,
      );

      await tester.tap(find.textContaining('View PO Checklist'));
      await tester.pumpAndSettle();

      expect(find.text('PO #PO-2026-0042 Items'), findsOneWidget);
      await tester.tap(find.text('Whiskas Ocean Fish 3kg'));
      await tester.pumpAndSettle();

      expect(find.text('Whiskas Ocean Fish 3kg'), findsOneWidget);
      expect(find.textContaining('PO Match: Ordered 15 units in #PO-2026-0042'), findsOneWidget);
    });
  });
}
