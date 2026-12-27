import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/models/reference_models.dart';
import 'purchase_lookup_model.dart';
import 'purchase_order_model.dart';

class PurchaseRepository {
  PurchaseRepository(this._apiClient);

  final ApiClient _apiClient;

  Future<PurchaseLookupModel> lookupItem(String code, {String? branchId}) async {
    final response = await _apiClient.request(
      ApiConstants.purchaseItemLookup(Uri.encodeComponent(code)),
      queryParameters: {
        if (branchId != null) 'branch_id': branchId,
      },
    );

    final raw = response.data;
    final data = raw is Map && raw['data'] != null ? raw['data'] as Map<String, dynamic> : raw as Map<String, dynamic>;
    return PurchaseLookupModel.fromJson(data);
  }

  Future<List<SupplierModel>> suppliers({String? search}) async {
    final response = await _apiClient.request(
      ApiConstants.suppliers,
      queryParameters: {
        if (search != null && search.isNotEmpty) 'search': search,
      },
    );

    final raw = response.data;
    final list = raw is Map && raw['data'] != null
        ? raw['data'] as List
        : (raw is List ? raw : []);
    return list
        .map((e) => SupplierModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<PurchaseOrderModel>> purchaseOrders({
    String? supplierId,
    String? search,
    String? branchId,
    String? status,
  }) async {
    final response = await _apiClient.request(
      ApiConstants.purchaseOrders,
      queryParameters: {
        if (supplierId != null) 'supplier_id': supplierId,
        if (search != null && search.isNotEmpty) 'search': search,
        if (branchId != null) 'branch_id': branchId,
        if (status != null) 'status': status,
      },
    );

    final raw = response.data;
    final list = raw is Map && raw['data'] != null
        ? raw['data'] as List
        : (raw is List ? raw : []);
    return list
        .map((e) => PurchaseOrderModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<PurchaseOrderModel> purchaseOrderDetail(String id) async {
    final response = await _apiClient.request(
      ApiConstants.purchaseOrderDetail(id),
    );

    final raw = response.data;
    final data = raw is Map && raw['data'] != null
        ? raw['data'] as Map<String, dynamic>
        : raw as Map<String, dynamic>;
    return PurchaseOrderModel.fromJson(data);
  }

  Future<PurchaseOrderModel> createPurchaseOrder({
    required String supplierId,
    String? branchId,
    String? poDate,
    String? remarks,
    required List<Map<String, dynamic>> items,
  }) async {
    final response = await _apiClient.request(
      ApiConstants.purchaseOrders,
      method: 'POST',
      data: {
        'supplier_id': int.tryParse(supplierId) ?? supplierId,
        if (branchId != null) 'branch_id': int.tryParse(branchId) ?? branchId,
        if (poDate != null && poDate.isNotEmpty) 'po_date': poDate,
        if (remarks != null && remarks.trim().isNotEmpty)
          'remarks': remarks.trim(),
        'items': items,
      },
    );

    final raw = response.data;
    final data = raw is Map && raw['data'] != null
        ? raw['data'] as Map<String, dynamic>
        : raw as Map<String, dynamic>;
    return PurchaseOrderModel.fromJson(data);
  }

  Future<Map<String, dynamic>> inwardPurchaseOrder({
    required String poId,
    String? remarks,
    String? supplierChallanNo,
    required List<Map<String, dynamic>> items,
  }) async {
    final response = await _apiClient.request(
      ApiConstants.purchaseOrderInward(poId),
      method: 'POST',
      data: {
        if (supplierChallanNo != null && supplierChallanNo.trim().isNotEmpty)
          'supplier_challan_no': supplierChallanNo.trim(),
        if (remarks != null && remarks.trim().isNotEmpty)
          'remarks': remarks.trim(),
        'items': items,
      },
    );

    final raw = response.data;
    return raw is Map<String, dynamic> ? raw : <String, dynamic>{};
  }
}
