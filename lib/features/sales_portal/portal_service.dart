import 'package:dio/dio.dart';
import 'package:nguyenanh/core/network/api_client.dart';

/// Customer app ("Khách hàng đặt bê tông"): API /sales/portal/* of the backend.
/// The customer token is stored like the staff one ('access_token'), with user_role = 'customer'.

double? _d(dynamic v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse(v.toString()));
int? _i(dynamic v) => v == null ? null : (v is num ? v.toInt() : int.tryParse(v.toString()));
String? _s(dynamic v) => v == null || v.toString().isEmpty ? null : v.toString();

class PortalAccount {
  final int id;
  final String phone;
  final String fullName;
  final String status; // pending | active | rejected | locked
  final String statusLabel;
  final String? statusReason;
  final String? customerName;
  const PortalAccount(this.id, this.phone, this.fullName, this.status, this.statusLabel, this.statusReason, this.customerName);

  factory PortalAccount.fromJson(Map<String, dynamic> j) => PortalAccount(
        _i(j['account_id']) ?? 0,
        j['phone']?.toString() ?? '',
        j['full_name']?.toString() ?? '',
        j['status']?.toString() ?? 'pending',
        j['status_label']?.toString() ?? '',
        _s(j['status_reason']),
        _s(j['customer_name']),
      );

  bool get active => status == 'active';
}

class PortalSite {
  final int id;
  final String name;
  final String? address;
  const PortalSite(this.id, this.name, this.address);
  factory PortalSite.fromJson(Map<String, dynamic> j) => PortalSite(_i(j['site_id']) ?? 0, j['site_name']?.toString() ?? '', _s(j['address']));
}

class PortalTimelineItem {
  final String label;
  final String? reason;
  final bool byCustomer;
  final DateTime? at;
  const PortalTimelineItem(this.label, this.reason, this.byCustomer, this.at);
}

class PortalOrder {
  final int id;
  final String code;
  final String status;
  final String statusLabel;
  final String? statusReason;
  final String? siteName;
  final String? siteAddress;
  final String pourDate;
  final String? requestedTime;
  final String? approvedTime;
  final DateTime? confirmDeadline;
  final String grade;
  final String? slump;
  final String? pourItem;
  final double? estVolume;
  final double? confirmedVolume;
  final double? actualVolume;
  final int deliveredTrips;
  final String pumpType;
  final double? pumpLengthM;
  final List<String> mixerPlates;
  final List<String> pumpPlates;
  final String? salesContact;
  final String? note;
  final int version;
  final bool canCancel;
  final bool canUpdateVolume;
  final List<PortalTimelineItem> timeline;

  const PortalOrder({
    required this.id,
    required this.code,
    required this.status,
    required this.statusLabel,
    this.statusReason,
    this.siteName,
    this.siteAddress,
    required this.pourDate,
    this.requestedTime,
    this.approvedTime,
    this.confirmDeadline,
    required this.grade,
    this.slump,
    this.pourItem,
    this.estVolume,
    this.confirmedVolume,
    this.actualVolume,
    this.deliveredTrips = 0,
    this.pumpType = 'none',
    this.pumpLengthM,
    this.mixerPlates = const [],
    this.pumpPlates = const [],
    this.salesContact,
    this.note,
    required this.version,
    this.canCancel = false,
    this.canUpdateVolume = false,
    this.timeline = const [],
  });

  factory PortalOrder.fromJson(Map<String, dynamic> j) {
    List<String> strs(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : const [];
    final tl = j['timeline'];
    return PortalOrder(
      id: _i(j['sales_order_id']) ?? 0,
      code: j['order_code']?.toString() ?? '',
      status: j['status']?.toString() ?? 'new',
      statusLabel: j['status_label']?.toString() ?? '',
      statusReason: _s(j['status_reason']),
      siteName: _s(j['site_name']),
      siteAddress: _s(j['site_address']),
      pourDate: j['pour_date']?.toString() ?? '',
      requestedTime: _s(j['requested_time']),
      approvedTime: _s(j['approved_time']),
      confirmDeadline: DateTime.tryParse(j['confirm_deadline']?.toString() ?? '')?.toLocal(),
      grade: j['concrete_grade']?.toString() ?? '',
      slump: _s(j['slump']),
      pourItem: _s(j['pour_item']),
      estVolume: _d(j['est_volume']),
      confirmedVolume: _d(j['confirmed_volume']),
      actualVolume: _d(j['actual_volume']),
      deliveredTrips: _i(j['delivered_trips']) ?? 0,
      pumpType: j['pump_type']?.toString() ?? 'none',
      pumpLengthM: _d(j['pump_length_m']),
      mixerPlates: strs(j['mixer_plates']),
      pumpPlates: strs(j['pump_plates']),
      salesContact: _s(j['sales_contact']),
      note: _s(j['note']),
      version: _i(j['version']) ?? 0,
      canCancel: j['can_cancel'] == true,
      canUpdateVolume: j['can_update_volume'] == true,
      timeline: tl is List
          ? tl.whereType<Map>().map((e) => PortalTimelineItem(
                e['label']?.toString() ?? '',
                _s(e['reason']),
                e['by_customer'] == true,
                DateTime.tryParse(e['created_at']?.toString() ?? '')?.toLocal(),
              )).toList()
          : const [],
    );
  }

  String? get time => approvedTime ?? requestedTime;
  double? get volume => confirmedVolume ?? estVolume;
}

class PortalOptions {
  final List<String> grades, slumps, pourItems;
  final int confirmLeadMinutes;
  const PortalOptions(this.grades, this.slumps, this.pourItems, this.confirmLeadMinutes);
}

class PortalService {
  PortalService._();
  static final PortalService instance = PortalService._();
  Dio get _dio => ApiClient.dio;

  static dynamic _data(Response r) => r.data is Map && (r.data as Map).containsKey('data') ? r.data['data'] : r.data;
  static Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  static List<Map<String, dynamic>> _list(dynamic v) =>
      v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

  /// Vietnamese error from the server ("Số điện thoại đã đăng ký…").
  static String errorText(Object e, [String fallback = 'Có lỗi, thử lại']) {
    if (e is DioException) {
      final m = e.response?.data is Map ? (e.response!.data as Map)['message'] : null;
      if (m is String && m.isNotEmpty && !m.startsWith('ERR_')) return m;
      if (e.response?.statusCode == 409) return 'Đơn vừa được cập nhật, hãy tải lại';
      if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) {
        return 'Không kết nối được máy chủ';
      }
    }
    return fallback;
  }

  /// "0912 345 678" → true (the login form tries the customer login for phone numbers).
  static bool looksLikePhone(String s) => RegExp(r'^(\+?84|0)\d{9}$').hasMatch(s.replaceAll(RegExp(r'[\s.\-]'), ''));

  Future<({String token, PortalAccount account})> login(String phone, String password) async {
    final d = _map(_data(await _dio.post('/sales/portal/login', data: {'phone': phone, 'password': password})));
    return (token: d['accessToken'].toString(), account: PortalAccount.fromJson(_map(d['account'])));
  }

  Future<({String token, PortalAccount account})> register(Map<String, dynamic> body) async {
    final d = _map(_data(await _dio.post('/sales/portal/register', data: body)));
    return (token: d['accessToken'].toString(), account: PortalAccount.fromJson(_map(d['account'])));
  }

  Future<PortalAccount> me() async => PortalAccount.fromJson(_map(_data(await _dio.get('/sales/portal/me'))));

  Future<String> changePassword(String oldPw, String newPw) async =>
      _map(_data(await _dio.put('/sales/portal/password', data: {'old_password': oldPw, 'new_password': newPw})))['accessToken']
          .toString();

  Future<PortalOptions> options() async {
    final d = _map(_data(await _dio.get('/sales/portal/options')));
    List<String> s(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : const [];
    return PortalOptions(s(d['grades']), s(d['slumps']), s(d['pour_items']), _i(d['confirm_lead_minutes']) ?? 120);
  }

  Future<List<PortalSite>> sites() async => _list(_data(await _dio.get('/sales/portal/sites'))).map(PortalSite.fromJson).toList();

  Future<List<PortalOrder>> orders({bool history = false}) async =>
      _list(_data(await _dio.get('/sales/portal/orders', queryParameters: {'scope': history ? 'history' : 'open'})))
          .map(PortalOrder.fromJson)
          .toList();

  Future<PortalOrder> order(int id) async => PortalOrder.fromJson(_map(_data(await _dio.get('/sales/portal/orders/$id'))));

  Future<PortalOrder> create(Map<String, dynamic> body) async =>
      PortalOrder.fromJson(_map(_data(await _dio.post('/sales/portal/orders', data: body))));

  Future<PortalOrder> updateVolume(int id, double volume, int version) async => PortalOrder.fromJson(
      _map(_data(await _dio.put('/sales/portal/orders/$id/volume', data: {'est_volume': volume, 'version': version}))));

  Future<PortalOrder> cancel(int id, String reason, int version) async => PortalOrder.fromJson(
      _map(_data(await _dio.post('/sales/portal/orders/$id/cancel', data: {'reason': reason, 'version': version}))));
}
