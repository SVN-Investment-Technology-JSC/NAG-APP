import 'package:dio/dio.dart';
import 'package:nguyenanh/core/network/api_client.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';

/// API of the "Kinh doanh" module — same endpoints as src/services/sales.service.ts of the web.
/// Every check (permission, status, deadline, version) is done again by the server; errors carry a Vietnamese
/// message that [SalesService.errorText] extracts for display.
class SalesService {
  SalesService._();
  static final SalesService instance = SalesService._();

  Dio get _dio => ApiClient.dio;

  static dynamic _data(Response r) {
    final b = r.data;
    return b is Map && b.containsKey('data') ? b['data'] : b;
  }

  static Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  static List<Map<String, dynamic>> _items(dynamic v) {
    final l = v is Map ? v['items'] : v;
    return l is List ? l.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];
  }

  /// Readable error for a failed call ("Đơn vừa được người khác cập nhật…", "Bạn không có quyền…").
  static String errorText(Object e, [String fallback = 'Có lỗi, thử lại']) {
    if (e is DioException) {
      final m = e.response?.data is Map ? (e.response!.data as Map)['message'] : null;
      if (m is String && m.isNotEmpty && !m.startsWith('ERR_')) return m;
      final code = e.response?.statusCode;
      if (code == 403) return 'Bạn không có quyền thực hiện thao tác này';
      if (code == 404) return 'Không tìm thấy dữ liệu';
      if (code == 409) return 'Đơn vừa được người khác cập nhật, hãy tải lại rồi thao tác lại';
      if (e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.connectionError) {
        return 'Không kết nối được máy chủ';
      }
    }
    return fallback;
  }

  static bool isConflict(Object e) => e is DioException && e.response?.statusCode == 409;

  // ── meta ──
  SalesMeta? _meta;
  DateTime? _metaAt;

  Future<SalesMeta> meta({bool force = false}) async {
    if (!force && _meta != null && DateTime.now().difference(_metaAt!) < const Duration(seconds: 60)) return _meta!;
    final r = await _dio.get('/sales/meta');
    _meta = SalesMeta.fromJson(_map(_data(r)));
    _metaAt = DateTime.now();
    return _meta!;
  }

  Future<SalesSettings> updateSettings(SalesSettings s) async {
    final r = await _dio.put('/sales/settings', data: s.toJson());
    _meta = null;
    return SalesSettings.fromJson(_map(_data(r)));
  }

  // ── orders ──
  Future<List<SalesOrder>> orders({
    required String from,
    required String to,
    String? status,
    int? stationId,
    int? customerId,
    String? q,
    bool mine = false,
  }) async {
    final r = await _dio.get('/sales/orders', queryParameters: {
      'from': from,
      'to': to,
      if (status != null && status.isNotEmpty) 'status': status,
      'station_id': ?stationId,
      'customer_id': ?customerId,
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      if (mine) 'mine': true,
    });
    return _items(_data(r)).map(SalesOrder.fromJson).toList();
  }

  Future<SalesSummary> summary() async => SalesSummary.fromJson(_map(_data(await _dio.get('/sales/orders/summary'))));

  Future<SalesOrder> order(int id) async => SalesOrder.fromJson(_map(_data(await _dio.get('/sales/orders/$id'))));

  Future<SalesOrder> _post(String path, [Map<String, dynamic>? body]) async =>
      SalesOrder.fromJson(_map(_data(await _dio.post(path, data: body ?? const {}))));

  Future<SalesOrder> _put(String path, Map<String, dynamic> body) async =>
      SalesOrder.fromJson(_map(_data(await _dio.put(path, data: body))));

  Future<SalesOrder> createOrder(Map<String, dynamic> body) => _post('/sales/orders', body);
  Future<SalesOrder> updateOrder(int id, Map<String, dynamic> body) => _put('/sales/orders/$id', body);
  Future<SalesOrder> propose(int id, Map<String, dynamic> body) => _post('/sales/orders/$id/propose', body);
  Future<SalesOrder> approve(int id, Map<String, dynamic> body) => _post('/sales/orders/$id/approve', body);
  Future<SalesOrder> reject(int id, Map<String, dynamic> body) => _post('/sales/orders/$id/reject', body);
  Future<SalesOrder> confirm(int id, Map<String, dynamic> body) => _post('/sales/orders/$id/confirm', body);
  Future<SalesOrder> setVehicles(int id, Map<String, dynamic> body) => _put('/sales/orders/$id/vehicles', body);
  Future<SalesOrder> postpone(int id, Map<String, dynamic> body) => _post('/sales/orders/$id/postpone', body);
  Future<SalesOrder> cancel(int id, Map<String, dynamic> body) => _post('/sales/orders/$id/cancel', body);

  // ── production ──
  Future<List<ProductionStation>> production(String date) async {
    final d = _map(_data(await _dio.get('/sales/production', queryParameters: {'date': date})));
    final st = d['stations'];
    return st is List ? st.whereType<Map>().map((e) => ProductionStation.fromJson(Map<String, dynamic>.from(e))).toList() : [];
  }

  Future<SalesOrder> ack(int id) => _post('/sales/orders/$id/ack');
  Future<SalesOrder> start(int id) => _post('/sales/orders/$id/start');
  Future<SalesOrder> complete(int id, Map<String, dynamic> body) => _post('/sales/orders/$id/complete', body);
  Future<SalesOrder> updateProduction(int id, Map<String, dynamic> body) => _put('/sales/orders/$id/production', body);

  // ── customers & sites ──
  Future<({List<SalesCustomer> items, int total})> customers({String? q, String? type, int page = 1, int limit = 30}) async {
    final r = await _dio.get('/sales/customers', queryParameters: {
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      if (type != null && type.isNotEmpty) 'type': type,
      'page': page,
      'limit': limit,
    });
    final d = _map(_data(r));
    return (items: _items(d).map(SalesCustomer.fromJson).toList(), total: (d['total'] as num?)?.toInt() ?? 0);
  }

  Future<List<CustomerOption>> customerOptions({String? q, List<int>? ids}) async {
    final r = await _dio.get('/sales/customer-options', queryParameters: {
      if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      if (ids != null && ids.isNotEmpty) 'ids': ids.join(','),
    });
    return _items(_data(r)).map(CustomerOption.fromJson).toList();
  }

  Future<SalesCustomer> customer(int id) async => SalesCustomer.fromJson(_map(_data(await _dio.get('/sales/customers/$id'))));

  Future<SalesCustomer> createCustomer(Map<String, dynamic> body) async =>
      SalesCustomer.fromJson(_map(_data(await _dio.post('/sales/customers', data: body))));

  Future<SalesCustomer> updateCustomer(int id, Map<String, dynamic> body) async =>
      SalesCustomer.fromJson(_map(_data(await _dio.put('/sales/customers/$id', data: body))));

  Future<void> deleteCustomer(int id) => _dio.delete('/sales/customers/$id');

  Future<SalesSite> createSite(Map<String, dynamic> body) async =>
      SalesSite.fromJson(_map(_data(await _dio.post('/sales/sites', data: body))));

  Future<SalesSite> updateSite(int id, Map<String, dynamic> body) async =>
      SalesSite.fromJson(_map(_data(await _dio.put('/sales/sites/$id', data: body))));

  Future<void> deleteSite(int id) => _dio.delete('/sales/sites/$id');

  // ── links / report / day plan / customer accounts (raw maps: read-only views) ──
  Future<Map<String, dynamic>> links(int orderId) async =>
      _map(_data(await _dio.get('/sales/orders/$orderId/links', options: Options(receiveTimeout: const Duration(seconds: 45)))));

  /// Ai làm bước nào: roles + people per step, station operators.
  Future<Map<String, dynamic>> workflow() async => _map(_data(await _dio.get('/sales/workflow')));

  Future<Map<String, dynamic>> dayPlan(String date) async => _map(_data(await _dio.get('/sales/day-plan', queryParameters: {'date': date})));

  Future<Map<String, dynamic>> report({required String from, required String to, required String group}) async =>
      _map(_data(await _dio.get('/sales/report', queryParameters: {'from': from, 'to': to, 'group': group})));

  Future<({int pending, List<Map<String, dynamic>> items})> portalAccounts({String? status}) async {
    final d = _map(_data(await _dio.get('/sales/portal-accounts', queryParameters: {if (status != null) 'status': status})));
    return (pending: (d['pending'] as num?)?.toInt() ?? 0, items: _items(d));
  }

  Future<void> approveAccount(int id, {int? customerId, int? salesUserId}) =>
      _dio.post('/sales/portal-accounts/$id/approve', data: {'customer_id': ?customerId, 'sales_user_id': ?salesUserId});

  // ── lịch ngày, QLCL ──
  Future<DaySheet> daySheet(String date) async =>
      DaySheet.fromJson(_map(_data(await _dio.get('/sales/day-sheet', queryParameters: {'date': date}))));

  /// Sửa một ô của lịch ngày (field: time | volume | actual_volume | qc_note | contractor | ward | unit_price |
  /// pump_option | concrete_grade | strength_age | slump | pour_item | note | market_user_id | casting_sample).
  Future<SalesOrder> cell(int id, {required String field, required dynamic value, required int version, String? reason}) =>
      _put('/sales/orders/$id/cell', {'field': field, 'value': value, 'version': version, 'reason': ?reason});

  Future<SalesOrder> setQc(int id, String? note, int version) =>
      _put('/sales/orders/$id/qc', {'qc_note': note, 'version': version});

  // ── lịch trộn, lệnh trộn, vận hành trạm ──
  Future<SalesOrder> mixPlan(int id, Map<String, dynamic> body) => _put('/sales/orders/$id/mix-plan', body);
  Future<SalesOrder> mixIssue(int id, int version, {int? stationId}) =>
      _post('/sales/orders/$id/mix-issue', {'version': version, 'station_id': stationId});
  Future<SalesOrder> mixReceive(int id) => _post('/sales/orders/$id/mix-receive');
  Future<SalesOrder> mixDone(int id) => _post('/sales/orders/$id/mix-done');

  Future<({List<int> myStations, List<MixingStation> stations})> mixing(String date) async {
    final d = _map(_data(await _dio.get('/sales/mixing', queryParameters: {'date': date})));
    final mine = d['my_station_ids'];
    final st = d['stations'];
    return (
      myStations: mine is List ? mine.map((e) => (e as num).toInt()).toList() : <int>[],
      stations: st is List ? st.whereType<Map>().map((e) => MixingStation.fromJson(Map<String, dynamic>.from(e))).toList() : <MixingStation>[],
    );
  }

  /// station_id → user ids.
  Future<Map<int, List<int>>> stationOperators() async {
    final d = _data(await _dio.get('/sales/station-operators'));
    final out = <int, List<int>>{};
    if (d is List) {
      for (final e in d.whereType<Map>()) {
        final users = e['users'];
        out[(e['station_id'] as num).toInt()] =
            users is List ? users.whereType<Map>().map((u) => (u['user_id'] as num).toInt()).toList() : <int>[];
      }
    }
    return out;
  }

  Future<void> setStationOperators(int stationId, List<int> userIds) =>
      _dio.put('/sales/station-operators/$stationId', data: {'user_ids': userIds});

  Future<void> setAccountStatus(int id, String action, {String? reason}) =>
      _dio.post('/sales/portal-accounts/$id/$action', data: {'reason': ?reason});
}
