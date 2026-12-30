/// Models of the "Kinh doanh" module (đơn hàng & lịch đổ bê tông).
/// Same shapes as src/types/sales.ts of the web frontend (API /sales/*).
library;

double? _d(dynamic v) => v == null ? null : (v is num ? v.toDouble() : double.tryParse(v.toString()));
int? _i(dynamic v) => v == null ? null : (v is num ? v.toInt() : int.tryParse(v.toString()));
String? _s(dynamic v) => v == null ? null : (v.toString().isEmpty ? null : v.toString());
List<Map<String, dynamic>> _list(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];
List<String> _strings(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : <String>[];

class SalesSettings {
  final int confirmLeadMinutes;
  final int confirmWarnMinutes;
  final double mixerCapacityM3;
  final List<String> grades;
  final List<String> slumps;
  final List<String> pourItems;
  final List<String> strengthAges;
  final List<String> pumpOptions;
  /// Màu ô Bơm theo tên: {'B1': '#FFFF00'}.
  final Map<String, String> pumpColors;
  /// Người duyệt mặc định (nhiều người) cho khách chưa chọn riêng; rỗng = mọi người có quyền duyệt.
  final List<int> approverIds;

  const SalesSettings({
    this.confirmLeadMinutes = 120,
    this.confirmWarnMinutes = 60,
    this.mixerCapacityM3 = 10,
    this.grades = const [],
    this.slumps = const [],
    this.pourItems = const [],
    this.strengthAges = const ['R3', 'R7', 'R14', 'R28'],
    this.pumpOptions = const ['Xả', 'Bơm cần', 'Bơm tĩnh'],
    this.pumpColors = const {},
    this.approverIds = const [],
  });

  factory SalesSettings.fromJson(Map<String, dynamic> j) => SalesSettings(
        confirmLeadMinutes: _i(j['confirm_lead_minutes']) ?? 120,
        confirmWarnMinutes: _i(j['confirm_warn_minutes']) ?? 60,
        mixerCapacityM3: _d(j['mixer_capacity_m3']) ?? 10,
        grades: _strings(j['grades']),
        slumps: _strings(j['slumps']),
        pourItems: _strings(j['pour_items']),
        strengthAges: j['strength_ages'] is List ? _strings(j['strength_ages']) : const ['R3', 'R7', 'R14', 'R28'],
        pumpOptions: j['pump_options'] is List ? _strings(j['pump_options']) : const ['Xả', 'Bơm cần', 'Bơm tĩnh'],
        pumpColors: j['pump_colors'] is Map
            ? (j['pump_colors'] as Map).map((k, v) => MapEntry(k.toString(), v.toString()))
            : const {},
        approverIds: (j['approver_ids'] is List ? (j['approver_ids'] as List).map(_i).whereType<int>().toList() : const <int>[]),
      );

  Map<String, dynamic> toJson() => {
        'confirm_lead_minutes': confirmLeadMinutes,
        'confirm_warn_minutes': confirmWarnMinutes,
        'mixer_capacity_m3': mixerCapacityM3,
        'grades': grades,
        'slumps': slumps,
        'pour_items': pourItems,
        'strength_ages': strengthAges,
        'pump_options': pumpOptions,
        'pump_colors': pumpColors,
        'approver_ids': approverIds,
      };
}

class SalesStation {
  final int id;
  final String name;
  final String? status;
  const SalesStation(this.id, this.name, this.status);
}

class SalesVehicle {
  final int id;
  final String? name;
  final String? plate;
  final String kind; // pump | mixer | other
  const SalesVehicle(this.id, this.name, this.plate, this.kind);
  String get label => [name, plate].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
}

class SalesUser {
  final int id;
  final String name;
  const SalesUser(this.id, this.name);
}

class SalesMeta {
  final SalesSettings settings;
  final List<SalesStation> stations;
  final List<SalesVehicle> vehicles;
  final List<SalesUser> users;
  /// Người chọn được làm người duyệt (quyền duyệt giờ / chốt khối lượng).
  final List<SalesUser> approvers;

  const SalesMeta({
    required this.settings,
    this.stations = const [],
    this.vehicles = const [],
    this.users = const [],
    this.approvers = const [],
  });

  factory SalesMeta.fromJson(Map<String, dynamic> j) => SalesMeta(
        settings: SalesSettings.fromJson(Map<String, dynamic>.from(j['settings'] ?? {})),
        stations: _list(j['stations'])
            .map((e) => SalesStation(_i(e['station_id']) ?? 0, e['station_name']?.toString() ?? '', _s(e['station_status'])))
            .toList(),
        vehicles: _list(j['vehicles'])
            .map((e) => SalesVehicle(_i(e['vehicle_id']) ?? 0, _s(e['vehicle_name']), _s(e['plate']), e['kind']?.toString() ?? 'other'))
            .toList(),
        users: _list(j['users']).map((e) => SalesUser(_i(e['user_id']) ?? 0, e['user_full_name']?.toString() ?? '')).toList(),
        approvers: _list(j['approvers']).map((e) => SalesUser(_i(e['user_id']) ?? 0, e['user_full_name']?.toString() ?? '')).toList(),
      );

  List<SalesVehicle> get pumps => vehicles.where((v) => v.kind == 'pump').toList();
  List<SalesVehicle> get mixers => vehicles.where((v) => v.kind == 'mixer').toList();
}

class SalesSite {
  final int id;
  final int customerId;
  final String name;
  final String? address;
  final double? lat;
  final double? lng;
  final String? contactName;
  final String? contactPhone;
  final String? note;
  final bool isActive;
  final int? orderCount;

  const SalesSite({
    required this.id,
    required this.customerId,
    required this.name,
    this.address,
    this.lat,
    this.lng,
    this.contactName,
    this.contactPhone,
    this.note,
    this.isActive = true,
    this.orderCount,
  });

  factory SalesSite.fromJson(Map<String, dynamic> j) => SalesSite(
        id: _i(j['site_id']) ?? 0,
        customerId: _i(j['customer_id']) ?? 0,
        name: j['site_name']?.toString() ?? '',
        address: _s(j['address']),
        lat: _d(j['lat']),
        lng: _d(j['lng']),
        contactName: _s(j['contact_name']),
        contactPhone: _s(j['contact_phone']),
        note: _s(j['note']),
        isActive: j['is_active'] != false,
        orderCount: _i(j['order_count']),
      );
}

class SalesCustomer {
  final int id;
  final String type; // business | individual
  final String name;
  final String? phone;
  final String? taxCode;
  final String? address;
  final String? contactName;
  final String? note;
  final int? salesUserId;
  final String? salesUserName;
  /// Người duyệt riêng của khách (nhiều người); rỗng = người duyệt mặc định.
  final List<int> approverIds;
  final bool isActive;
  final int siteCount;
  final int openOrders;
  final String? lastPourDate;
  final List<SalesSite> sites;
  final int? statOrders;
  final double? statDeliveredM3;

  const SalesCustomer({
    required this.id,
    required this.type,
    required this.name,
    this.phone,
    this.taxCode,
    this.address,
    this.contactName,
    this.note,
    this.salesUserId,
    this.salesUserName,
    this.approverIds = const [],
    this.isActive = true,
    this.siteCount = 0,
    this.openOrders = 0,
    this.lastPourDate,
    this.sites = const [],
    this.statOrders,
    this.statDeliveredM3,
  });

  factory SalesCustomer.fromJson(Map<String, dynamic> j) {
    final stats = j['stats'] is Map ? Map<String, dynamic>.from(j['stats']) : const <String, dynamic>{};
    final sites = _list(j['sites']).map(SalesSite.fromJson).toList();
    return SalesCustomer(
      id: _i(j['customer_id']) ?? 0,
      type: j['customer_type']?.toString() ?? 'business',
      name: j['customer_name']?.toString() ?? '',
      phone: _s(j['phone']),
      taxCode: _s(j['tax_code']),
      address: _s(j['address']),
      contactName: _s(j['contact_name']),
      note: _s(j['note']),
      salesUserId: _i(j['sales_user_id']),
      salesUserName: _s(j['sales_user_name']),
      approverIds: (j['approver_ids'] is List ? (j['approver_ids'] as List).map(_i).whereType<int>().toList() : const <int>[]),
      isActive: j['is_active'] != false,
      siteCount: _i(j['site_count']) ?? sites.length,
      openOrders: _i(j['open_orders']) ?? _i(stats['open_orders']) ?? 0,
      lastPourDate: _s(j['last_pour_date']),
      sites: sites,
      statOrders: _i(stats['orders']),
      statDeliveredM3: _d(stats['delivered_m3']),
    );
  }
}

class OrderVehicle {
  final int id;
  final String role; // pump | mixer
  final String? name;
  final String? plate;
  const OrderVehicle(this.id, this.role, this.name, this.plate);
  factory OrderVehicle.fromJson(Map<String, dynamic> j) =>
      OrderVehicle(_i(j['vehicle_id']) ?? 0, j['role']?.toString() ?? 'mixer', _s(j['name']), _s(j['plate']));
  String get label => [name, plate].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
}

class PlantTrip {
  final String tripNo;
  final String? truckPlate;
  final String? driverName;
  final double? m3;
  final String? recipeCode;
  final String? dateMix;

  /// "[691-06:30]": xe (3 số cuối biển) và giờ rời trạm.
  final String? tag;
  const PlantTrip({required this.tripNo, this.truckPlate, this.driverName, this.m3, this.recipeCode, this.dateMix, this.tag});
  factory PlantTrip.fromJson(Map<String, dynamic> j) => PlantTrip(
        tripNo: j['trip_no']?.toString() ?? '',
        truckPlate: _s(j['truck_plate']),
        driverName: _s(j['driver_name']),
        m3: _d(j['m3']),
        recipeCode: _s(j['recipe_code']),
        dateMix: _s(j['date_mix']),
        tag: _s(j['tag']),
      );
}

class OrderActual {
  final int count;
  final double m3;
  final List<PlantTrip> trips;
  const OrderActual(this.count, this.m3, this.trips);
  static OrderActual? fromJson(dynamic v) {
    if (v is! Map) return null;
    final j = Map<String, dynamic>.from(v);
    return OrderActual(_i(j['count']) ?? 0, _d(j['m3']) ?? 0, _list(j['trips']).map(PlantTrip.fromJson).toList());
  }
}

class OrderLogChange {
  final String label;
  final dynamic from;
  final dynamic to;
  final String field;
  const OrderLogChange(this.label, this.from, this.to, {this.field = ''});
}

/// Tên trên lịch sử = tên cột của bảng lịch đổ.
const _logLabel = {
  'pour_item': 'Cấu kiện',
  'qc_note': 'Cấp phối',
  'actual_volume': 'KL chốt cuối',
  'market_user_id': 'Thị trường',
  'slump': 'Sụt',
  'proposed_alts': 'Giờ khác',
};
const _timeFields = {'proposed_time', 'approved_time', 'mix_time', 'proposed_alts'};

/// "05:00" → "5h", "07:30" → "7h30", như trên bảng.
String logHours(String s) => s.replaceAllMapped(RegExp(r'\b0?(\d{1,2}):(\d{2})\b'), (m) {
      final h = int.parse(m[1]!);
      return m[2] == '00' ? '${h}h' : '${h}h${m[2]}';
    });

/// Lịch sử dễ đọc: bỏ dòng tự suy ra (chọn B1 → "Loại bơm"), bỏ "Giờ duyệt → trống" khi đề xuất lại, giờ viết 7h30.
List<OrderLogChange> _readable(String action, List<Map<String, dynamic>> raw) {
  final fields = raw.map((c) => c['field']?.toString() ?? '').toSet();
  dynamic hours(String f, dynamic v) => _timeFields.contains(f) && v is String ? logHours(v) : v;
  return [
    for (final c in raw)
      if (!(fields.contains('pump_option') && (c['field'] == 'pump_type' || c['field'] == 'pump_length_m')) &&
          !((action == 'propose' || action == 'reopen') && c['field'] == 'approved_time' && c['to'] == null))
        OrderLogChange(
          _logLabel[c['field']] ?? c['label']?.toString() ?? c['field']?.toString() ?? '',
          hours(c['field']?.toString() ?? '', c['from']),
          hours(c['field']?.toString() ?? '', c['to']),
          field: c['field']?.toString() ?? '',
        ),
  ];
}

class OrderLog {
  final int id;
  final String action;
  final String? fromStatus;
  final String? toStatus;
  final List<OrderLogChange> changes;
  final String? reason;
  final DateTime? createdAt;
  final String? userName;

  const OrderLog({
    required this.id,
    required this.action,
    this.fromStatus,
    this.toStatus,
    this.changes = const [],
    this.reason,
    this.createdAt,
    this.userName,
  });

  factory OrderLog.fromJson(Map<String, dynamic> j) => OrderLog(
        id: _i(j['sales_order_log_id']) ?? 0,
        action: j['action']?.toString() ?? '',
        fromStatus: _s(j['from_status']),
        toStatus: _s(j['to_status']),
        changes: _readable(j['action']?.toString() ?? '', _list(j['changes'])),
        reason: _s(j['reason']) == null
            ? null
            : logHours(_s(j['reason'])!).replaceFirst(RegExp(r'^Chọn lựa chọn '), 'Chọn giờ '),
        createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '')?.toLocal(),
        userName: _s(j['user_name']),
      );
}

class SalesOrder {
  final Map<String, dynamic> raw;
  final int id;
  final String code;
  final String status;
  final String? statusReason;
  final String channel;
  final int customerId;
  final String customerName;
  final String customerType;
  final String? customerPhone;
  final int? siteId;
  final String? siteName;
  final String? siteAddress;
  final double? siteLat;
  final double? siteLng;
  final String? siteContactName;
  final String? siteContactPhone;
  final String pourDate; // YYYY-MM-DD
  final String? proposedTime; // HH:mm
  final String? approvedTime;
  final String? pourTime;
  final DateTime? confirmDeadline;
  final String? deadlineState; // no_time | overdue | due_soon | ok
  final int? stationId;
  final String? stationName;
  final String? stationStatus;
  final String grade;
  final String? slump;
  final String? pourItem;
  final double? estVolume;
  final double? confirmedVolume;
  final double? actualVolume;
  final int? estTrips;
  final String pumpType;
  final double? pumpLengthM;
  final List<OrderVehicle> pumpVehicles;
  final List<OrderVehicle> mixerVehicles;
  final int? salesUserId;
  final String? salesUserName;
  final int? marketUserId;
  final String? marketUserName;
  final String? note;
  final String? productionNote;
  final String? approvedByName;
  final DateTime? approvedAt;
  final String? confirmedByName;
  final DateTime? confirmedAt;
  final DateTime? productionAckAt;
  final String? productionAckByName;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? createdByName;
  final DateTime? createdAt;
  final int version;
  final OrderActual? actual;
  final List<OrderLog> logs;
  final List<String> warnings;

  SalesOrder({
    required this.raw,
    required this.id,
    required this.code,
    required this.status,
    this.statusReason,
    required this.channel,
    required this.customerId,
    required this.customerName,
    required this.customerType,
    this.customerPhone,
    this.siteId,
    this.siteName,
    this.siteAddress,
    this.siteLat,
    this.siteLng,
    this.siteContactName,
    this.siteContactPhone,
    required this.pourDate,
    this.proposedTime,
    this.approvedTime,
    this.pourTime,
    this.confirmDeadline,
    this.deadlineState,
    this.stationId,
    this.stationName,
    this.stationStatus,
    required this.grade,
    this.slump,
    this.pourItem,
    this.estVolume,
    this.confirmedVolume,
    this.actualVolume,
    this.estTrips,
    required this.pumpType,
    this.pumpLengthM,
    this.pumpVehicles = const [],
    this.mixerVehicles = const [],
    this.salesUserId,
    this.salesUserName,
    this.marketUserId,
    this.marketUserName,
    this.note,
    this.productionNote,
    this.approvedByName,
    this.approvedAt,
    this.confirmedByName,
    this.confirmedAt,
    this.productionAckAt,
    this.productionAckByName,
    this.startedAt,
    this.completedAt,
    this.createdByName,
    this.createdAt,
    required this.version,
    this.actual,
    this.logs = const [],
    this.warnings = const [],
  });

  static DateTime? _t(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

  factory SalesOrder.fromJson(Map<String, dynamic> j) => SalesOrder(
        raw: j,
        id: _i(j['sales_order_id']) ?? 0,
        code: j['order_code']?.toString() ?? '',
        status: j['status']?.toString() ?? 'new',
        statusReason: _s(j['status_reason']),
        channel: j['channel']?.toString() ?? 'phone',
        customerId: _i(j['customer_id']) ?? 0,
        customerName: j['customer_name']?.toString() ?? '',
        customerType: j['customer_type']?.toString() ?? 'business',
        customerPhone: _s(j['customer_phone']),
        siteId: _i(j['site_id']),
        siteName: _s(j['site_name']),
        siteAddress: _s(j['site_address']),
        siteLat: _d(j['site_lat']),
        siteLng: _d(j['site_lng']),
        siteContactName: _s(j['site_contact_name']),
        siteContactPhone: _s(j['site_contact_phone']),
        pourDate: j['pour_date']?.toString() ?? '',
        proposedTime: _s(j['proposed_time']),
        approvedTime: _s(j['approved_time']),
        pourTime: _s(j['pour_time']),
        confirmDeadline: _t(j['confirm_deadline']),
        deadlineState: _s(j['deadline_state']),
        stationId: _i(j['station_id']),
        stationName: _s(j['station_name']),
        stationStatus: _s(j['station_status']),
        grade: j['concrete_grade']?.toString() ?? '',
        slump: _s(j['slump']),
        pourItem: _s(j['pour_item']),
        estVolume: _d(j['est_volume']),
        confirmedVolume: _d(j['confirmed_volume']),
        actualVolume: _d(j['actual_volume']),
        estTrips: _i(j['est_trips']),
        pumpType: j['pump_type']?.toString() ?? 'none',
        pumpLengthM: _d(j['pump_length_m']),
        pumpVehicles: _list(j['pump_vehicles']).map(OrderVehicle.fromJson).toList(),
        mixerVehicles: _list(j['mixer_vehicles']).map(OrderVehicle.fromJson).toList(),
        salesUserId: _i(j['sales_user_id']),
        salesUserName: _s(j['sales_user_name']),
        marketUserId: _i(j['market_user_id']),
        marketUserName: _s(j['market_user_name']),
        note: _s(j['note']),
        productionNote: _s(j['production_note']),
        approvedByName: _s(j['approved_by_name']),
        approvedAt: _t(j['approved_at']),
        confirmedByName: _s(j['confirmed_by_name']),
        confirmedAt: _t(j['confirmed_at']),
        productionAckAt: _t(j['production_ack_at']),
        productionAckByName: _s(j['production_ack_by_name']),
        startedAt: _t(j['started_at']),
        completedAt: _t(j['completed_at']),
        createdByName: _s(j['created_by_name']),
        createdAt: _t(j['created_at']),
        version: _i(j['version']) ?? 0,
        actual: OrderActual.fromJson(j['actual']),
        logs: _list(j['logs']).map(OrderLog.fromJson).toList(),
        warnings: _strings(j['warnings']),
      );

  /// Volume to show: confirmed, else estimated.
  double? get volume => confirmedVolume ?? estVolume;
  bool get isClosed => const ['completed', 'cancelled', 'rejected'].contains(status);

  // ── lịch ngày (mẫu Excel) ──
  String? get contractor => _s(raw['contractor']);
  String? get ward => _s(raw['ward']);

  /// null khi không có quyền "Xem đơn giá".
  double? get unitPrice => _d(raw['unit_price']);
  String? get strengthAge => _s(raw['strength_age']);
  String? get pumpOption => _s(raw['pump_option']);
  String get pumpLabel => _s(raw['pump_label']) ?? (pumpType == 'none' ? 'Xả' : pumpType == 'line' ? 'Bơm tĩnh' : 'Bơm cần');
  bool get castingSample => raw['casting_sample'] == true;
  String get customerCode => _s(raw['customer_code']) ?? '';
  String get trucks => _s(raw['trucks']) ?? '';

  // ── QLCL ──
  String? get qcNote => _s(raw['qc_note']);
  String? get qcByName => _s(raw['qc_by_name']);
  DateTime? get qcAt => _t(raw['qc_at']);

  // ── lịch trộn / lệnh trộn ──
  String? get mixTime => _s(raw['mix_time']);
  int? get mixSeq => _i(raw['mix_seq']);
  DateTime? get mixIssuedAt => _t(raw['mix_issued_at']);
  String? get mixIssuedByName => _s(raw['mix_issued_by_name']);
  DateTime? get mixReceivedAt => _t(raw['mix_received_at']);
  String? get mixReceivedByName => _s(raw['mix_received_by_name']);
  DateTime? get mixDoneAt => _t(raw['mix_done_at']);
  String? get mixDoneByName => _s(raw['mix_done_by_name']);
  String? get completedByName => _s(raw['completed_by_name']);

  /// Other time / day options thị trường offered besides the main one.
  List<({String date, String time})> get proposedAlts => _list(raw['proposed_alts'])
      .map((m) => (date: m['date']?.toString() ?? '', time: m['time']?.toString() ?? ''))
      .where((x) => x.date.isNotEmpty && x.time.isNotEmpty)
      .toList();

  /// Thay đổi sau khi phát lệnh trộn ("KL: 5 → 6").
  List<String> get mixChanges => _strings(raw['mix_changes']);

  /// Người duyệt của đơn (chi tiết đơn): riêng của khách → mặc định → mọi người có quyền ("all").
  List<String> get approverNames => _list(raw['approvers']).map((e) => e['name']?.toString() ?? '').where((n) => n.isNotEmpty).toList();
  String get approversFrom => raw['approvers_from']?.toString() ?? 'all';

  bool get isFirm => const ['confirmed', 'in_progress', 'completed'].contains(status);
  /// Đã đặt lịch (KD duyệt giờ trở đi): trên dòng TỔNG, có số TT; chưa chốt KL thì ô Giờ đỏ.
  bool get isBooked => status == 'approved' || isFirm;
  /// Chờ duyệt giờ: dưới dòng TỔNG.
  bool get isWaiting => const ['new', 'proposed'].contains(status);
  bool get isOpen => const ['new', 'proposed', 'approved'].contains(status);
  bool get isAfterConfirm => const ['confirmed', 'in_progress'].contains(status);
}

/// Lịch ngày: như file Excel của phòng kinh doanh (đơn đã chốt trên dòng TỔNG, chưa chốt ở dưới).
class DaySheet {
  final String date;
  final List<SalesOrder> items;
  final double? plantM3;
  final double firmM3;
  final double openM3;
  final double mixedM3;
  final int qcMissing;
  final int notIssued;
  final List<String> issues;
  const DaySheet({
    required this.date,
    this.items = const [],
    this.plantM3,
    this.firmM3 = 0,
    this.openM3 = 0,
    this.mixedM3 = 0,
    this.qcMissing = 0,
    this.notIssued = 0,
    this.issues = const [],
  });

  factory DaySheet.fromJson(Map<String, dynamic> j) {
    final t = j['totals'] is Map ? Map<String, dynamic>.from(j['totals']) : <String, dynamic>{};
    final plant = j['plant'] is Map ? Map<String, dynamic>.from(j['plant']) : null;
    return DaySheet(
      date: j['date']?.toString() ?? '',
      items: _list(j['items']).map(SalesOrder.fromJson).toList(),
      plantM3: plant == null ? null : _d(plant['m3']),
      firmM3: _d(t['firm_m3']) ?? 0,
      openM3: _d(t['open_m3']) ?? 0,
      mixedM3: _d(t['mixed_m3']) ?? 0,
      qcMissing: _i(t['qc_missing']) ?? 0,
      notIssued: _i(t['not_issued']) ?? 0,
      issues: _strings(j['issues']),
    );
  }

  List<SalesOrder> get firm => items.where((o) => o.isFirm).toList();
  List<SalesOrder> get booked => items.where((o) => o.isBooked).toList();
  List<SalesOrder> get waiting => items.where((o) => o.isWaiting).toList();
  double get bookedM3 => booked.fold(0, (t, o) => t + (o.volume ?? 0));
  List<SalesOrder> get open => items.where((o) => o.isOpen).toList();
  List<SalesOrder> get closed => items.where((o) => !o.isBooked && !o.isWaiting).toList();
}

class MixingStation {
  final int id;
  final String name;
  final String? status;
  final List<SalesOrder> orders;
  final int waiting;
  const MixingStation({required this.id, required this.name, this.status, this.orders = const [], this.waiting = 0});
  factory MixingStation.fromJson(Map<String, dynamic> j) => MixingStation(
        id: _i(j['station_id']) ?? 0,
        name: j['station_name']?.toString() ?? '',
        status: _s(j['station_status']),
        orders: _list(j['orders']).map(SalesOrder.fromJson).toList(),
        waiting: _i(j['waiting']) ?? 0,
      );
}

class SalesSummary {
  final int newCount;
  final int proposed;
  final int overdue;
  final int dueSoon;
  final int unacked;
  final List<SalesOrder> attention;
  const SalesSummary({this.newCount = 0, this.proposed = 0, this.overdue = 0, this.dueSoon = 0, this.unacked = 0, this.attention = const []});

  factory SalesSummary.fromJson(Map<String, dynamic> j) => SalesSummary(
        newCount: _i(j['new']) ?? 0,
        proposed: _i(j['proposed']) ?? 0,
        overdue: _i(j['overdue']) ?? 0,
        dueSoon: _i(j['due_soon']) ?? 0,
        unacked: _i(j['unacked']) ?? 0,
        attention: _list(j['attention']).map(SalesOrder.fromJson).toList(),
      );

  int get total => newCount + proposed + overdue + dueSoon + unacked;
}

class ProductionStation {
  final int? id;
  final String name;
  final String? status;
  final List<SalesOrder> orders;
  final double plannedM3;
  final double pendingM3;
  final double actualM3;
  const ProductionStation({this.id, required this.name, this.status, this.orders = const [], this.plannedM3 = 0, this.pendingM3 = 0, this.actualM3 = 0});

  factory ProductionStation.fromJson(Map<String, dynamic> j) => ProductionStation(
        id: _i(j['station_id']),
        name: j['station_name']?.toString() ?? '',
        status: _s(j['station_status']),
        orders: _list(j['orders']).map(SalesOrder.fromJson).toList(),
        plannedM3: _d(j['planned_m3']) ?? 0,
        pendingM3: _d(j['pending_m3']) ?? 0,
        actualM3: _d(j['actual_m3']) ?? 0,
      );
}

class CustomerOption {
  final int id;
  final String type;
  final String name;
  final String? phone;
  final List<SalesSite> sites;
  const CustomerOption(this.id, this.type, this.name, this.phone, this.sites);
  factory CustomerOption.fromJson(Map<String, dynamic> j) => CustomerOption(
        _i(j['customer_id']) ?? 0,
        j['customer_type']?.toString() ?? 'business',
        j['customer_name']?.toString() ?? '',
        _s(j['phone']),
        _list(j['sites']).map(SalesSite.fromJson).toList(),
      );
}
