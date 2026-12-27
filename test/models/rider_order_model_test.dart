import 'package:flutter_test/flutter_test.dart';
import 'package:urban_pets_verify/features/rider/data/rider_order_model.dart';
import 'package:urban_pets_verify/features/rider/data/vehicle_model.dart';

void main() {
  group('RiderOrderModel JSON parsing & computed fields', () {
    test('parses full Laravel API order payload with delivery address', () {
      final json = {
        'id': 2282,
        'invoice_no': '38559',
        'invoice_date': '2026-09-15',
        'delivery_date': '2026-09-15',
        'status': 'out_for_delivery',
        'status_label': 'Out for Delivery',
        'total_amount': '2200.00',
        'payment_status': 'cash',
        'payment_note': 'Collect on arrival',
        'starting_km': 1420.5,
        'ending_km': null,
        'km_travelled': null,
        'notes': 'Call before reaching',
        'delivery_note': 'Leave at guard room',
        'customer': {
          'id': 390,
          'full_name': 'TARANG ROGHELIA',
          'mobile_number': '9825901508',
          'area': 'Satellite',
          'pet_name': 'Bruno (Golden Retriever)',
        },
        'delivery_address': {
          'id': 12,
          'street_address': '302, Sukirti Annexe, Nr. Prernatirth Bunglows',
          'postcode': '380015',
          'google_map_link': 'https://maps.google.com/?q=23.0225,72.5714',
        },
        'branch': {
          'id': 2,
          'title': 'Satellite',
        },
        'vehicle': {
          'id': 5,
          'registration_number': 'GJ-01-AB-1234',
        },
      };

      final order = RiderOrderModel.fromJson(json);

      expect(order.id, 2282);
      expect(order.invoiceNo, '38559');
      expect(order.customerName, 'TARANG ROGHELIA');
      expect(order.customerPhone, '9825901508');
      expect(order.totalAmount, 2200.00);
      expect(order.status, 'out_for_delivery');
      expect(order.statusLabel, 'Out for Delivery');
      expect(order.isOutForDelivery, isTrue);
      expect(order.isAssigned, isFalse);
      expect(order.isDelivered, isFalse);
      expect(order.isCashCollected, isTrue);
      expect(order.isCashOnDelivery, isFalse);
      expect(order.isPaidOnline, isFalse);
      expect(order.notes, 'Call before reaching');
      expect(order.deliveryNote, 'Leave at guard room');
      expect(order.petName, 'Bruno (Golden Retriever)');
      expect(order.startingKm, 1420.5);
      expect(order.endingKm, isNull);
      expect(order.vehicleRegistration, 'GJ-01-AB-1234');
      expect(order.branchTitle, 'Satellite');
      expect(order.googleMapLink, 'https://maps.google.com/?q=23.0225,72.5714');
      expect(
        order.fullAddress,
        '302, Sukirti Annexe, Nr. Prernatirth Bunglows, Satellite, 380015',
      );
    });

    test('tolerates missing address and fallback to customer street address', () {
      final json = {
        'id': 101,
        'invoice_no': 'INV-101',
        'status': 'assigned',
        'status_label': 'Assigned',
        'total_amount': 550,
        'payment_status': 'online',
        'customer': {
          'full_name': 'Mehul Patel',
          'mobile_number': '9988776655',
          'street_address': 'Shop 4, Galaxy Mall',
          'area': 'Motera',
        },
      };

      final order = RiderOrderModel.fromJson(json);

      expect(order.id, 101);
      expect(order.customerName, 'Mehul Patel');
      expect(order.isAssigned, isTrue);
      expect(order.isPaidOnline, isTrue);
      expect(order.isCashOnDelivery, isFalse);
      expect(order.streetAddress, 'Shop 4, Galaxy Mall');
      expect(order.fullAddress, 'Shop 4, Galaxy Mall, Motera');
      expect(order.googleMapLink, isNull);
    });

    test('calculates kmTravelled and round-trips to json', () {
      final order = RiderOrderModel(
        id: 50,
        invoiceNo: 'BILL-50',
        status: 'delivered',
        statusLabel: 'Delivered',
        totalAmount: 1800.0,
        paymentStatus: 'online',
        startingKm: 1500.0,
        endingKm: 1512.5,
        kmTravelled: 12.5,
        customerName: 'Priya Shah',
        customerPhone: '9898000000',
        streetAddress: 'Bunglow 10, Palm Greens',
        area: 'Bopal',
      );

      expect(order.isDelivered, isTrue);
      expect(order.kmTravelled, 12.5);

      final json = order.toJson();
      expect(json['id'], 50);
      expect(json['invoice_no'], 'BILL-50');
      expect(json['status'], 'delivered');
      expect(json['starting_km'], 1500.0);
      expect(json['ending_km'], 1512.5);
    });

    test('maps POS payment modes (upi, cash, card, pending, split, cod) accurately', () {
      const codActive = RiderOrderModel(
        id: 60,
        invoiceNo: 'BILL-60',
        status: 'out_for_delivery',
        statusLabel: 'Out for Delivery',
        totalAmount: 1275.0,
        paymentStatus: 'cod',
        customerName: 'Jayshree',
        customerPhone: '9427034706',
      );
      expect(codActive.isCashCollected, isFalse);
      expect(codActive.isCod, isTrue);

      final completedCod = codActive.copyWith(
        status: 'completed',
        statusLabel: 'Completed',
      );
      expect(completedCod.isDelivered, isTrue);
      expect(completedCod.isCashCollected, isTrue);
      expect(completedCod.isPaidOnline, isFalse);

      const posCash = RiderOrderModel(
        id: 61,
        invoiceNo: 'BILL-61',
        status: 'assigned',
        statusLabel: 'Assigned',
        totalAmount: 500.0,
        paymentStatus: 'cash',
        customerName: 'POS Cash',
        customerPhone: '9000000001',
      );
      expect(posCash.isCashCollected, isTrue);

      const posUpi = RiderOrderModel(
        id: 62,
        invoiceNo: 'BILL-62',
        status: 'assigned',
        statusLabel: 'Assigned',
        totalAmount: 500.0,
        paymentStatus: 'upi',
        customerName: 'POS UPI',
        customerPhone: '9000000002',
      );
      expect(posUpi.isUpi, isTrue);
      expect(posUpi.isPaidOnline, isTrue);

      const posCard = RiderOrderModel(
        id: 63,
        invoiceNo: 'BILL-63',
        status: 'assigned',
        statusLabel: 'Assigned',
        totalAmount: 500.0,
        paymentStatus: 'card',
        customerName: 'POS Card',
        customerPhone: '9000000003',
      );
      expect(posCard.isCard, isTrue);
      expect(posCard.isPaidOnline, isTrue);

      const posCredit = RiderOrderModel(
        id: 64,
        invoiceNo: 'BILL-64',
        status: 'assigned',
        statusLabel: 'Assigned',
        totalAmount: 500.0,
        paymentStatus: 'pending',
        customerName: 'POS Credit',
        customerPhone: '9000000004',
      );
      expect(posCredit.isPaymentPending, isTrue);
      expect(posCredit.isCashCollected, isFalse);

      const posSplit = RiderOrderModel(
        id: 65,
        invoiceNo: 'BILL-65',
        status: 'assigned',
        statusLabel: 'Assigned',
        totalAmount: 1275.0,
        paymentStatus: 'split',
        paymentNote: 'Cash ₹500 + UPI ₹775',
        customerName: 'POS Split',
        customerPhone: '9000000005',
      );
      expect(posSplit.isSplit, isTrue);
      expect(posSplit.paymentNote, 'Cash ₹500 + UPI ₹775');
    });

    test('parses branch id and title on RiderOrderModel and VehicleModel', () {
      final order = RiderOrderModel.fromJson({
        'id': 77,
        'invoice_no': 'BILL-77',
        'status': 'assigned',
        'status_label': 'Assigned',
        'total_amount': 500,
        'payment_status': 'cash',
        'branch': {'id': 2, 'title': 'Motera'},
      });
      expect(order.branchId, 2);
      expect(order.branchTitle, 'Motera');

      final moteraVehicle = VehicleModel.fromJson({
        'id': 11,
        'registration_number': 'GJ01MOT111',
        'make': 'Honda',
        'model': 'Activa',
        'status': 'active',
        'branch': {'id': 2, 'title': 'Motera'},
      });
      final satelliteVehicle = VehicleModel.fromJson({
        'id': 12,
        'registration_number': 'GJ01SAT222',
        'make': 'TVS',
        'model': 'Jupiter',
        'status': 'active',
        'branch': {'id': 3, 'title': 'Satellite'},
      });

      expect(moteraVehicle.branchId, 2);
      expect(moteraVehicle.branchTitle, 'Motera');
      expect(moteraVehicle.matchesBranch(targetBranchId: 2), isTrue);
      expect(moteraVehicle.matchesBranch(targetBranchId: 3), isFalse);
      expect(
        satelliteVehicle.matchesBranch(targetBranchTitle: 'satellite'),
        isTrue,
      );
    });
  });
}

