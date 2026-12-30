import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/user_manage/data/services/user_manage_service.dart';

// ───────────── permissions (same keys as the web "Phân quyền" → Kinh doanh) ─────────────

class SalesPerms {
  final bool viewSchedule, viewAll, create, update, propose, approve, confirm, confirmLate, editConfirmed, dispatch, cancel, settings;
  final bool viewProduction, operate, issue;
  final bool viewCustomers, createCustomer, updateCustomer, deleteCustomer, approveAccount;
  final bool viewReport;
  final bool viewDaySheet, price, qc;
  final bool viewMixing, operateMixing;

  const SalesPerms({
    this.viewSchedule = false,
    this.viewAll = false,
    this.create = false,
    this.update = false,
    this.propose = false,
    this.approve = false,
    this.confirm = false,
    this.confirmLate = false,
    this.editConfirmed = false,
    this.dispatch = false,
    this.cancel = false,
    this.settings = false,
    this.viewProduction = false,
    this.operate = false,
    this.issue = false,
    this.viewCustomers = false,
    this.createCustomer = false,
    this.updateCustomer = false,
    this.deleteCustomer = false,
    this.approveAccount = false,
    this.viewReport = false,
    this.viewDaySheet = false,
    this.price = false,
    this.qc = false,
    this.viewMixing = false,
    this.operateMixing = false,
  });

  static const schedule = '/sales/schedule';
  static const production = '/sales/production';
  static const customers = '/sales/customers';
  static const report = '/sales/report';
  static const daySheet = '/sales/day-sheet';
  static const mixing = '/sales/mixing';

  bool get any => viewSchedule || viewProduction || viewCustomers || viewReport || viewDaySheet || viewMixing;

  static SalesPerms fromList(String role, List<String> perms) {
    final admin = role == 'admin';
    bool k(String page, String action) => admin || perms.contains('${page}__$action');
    return SalesPerms(
      viewSchedule: k(schedule, 'view'),
      viewAll: k(schedule, 'view_all'),
      create: k(schedule, 'create'),
      update: k(schedule, 'update'),
      propose: k(schedule, 'propose_time'),
      approve: k(schedule, 'approve'),
      confirm: k(schedule, 'confirm'),
      confirmLate: k(schedule, 'confirm_late'),
      editConfirmed: k(schedule, 'edit_confirmed'),
      dispatch: k(schedule, 'dispatch'),
      cancel: k(schedule, 'cancel'),
      settings: k(schedule, 'settings'),
      viewProduction: k(production, 'view'),
      operate: k(production, 'operate'),
      issue: k(production, 'issue'),
      viewCustomers: k(customers, 'view'),
      createCustomer: k(customers, 'create'),
      updateCustomer: k(customers, 'update'),
      deleteCustomer: k(customers, 'delete'),
      approveAccount: k(customers, 'approve_account'),
      viewReport: k(report, 'view'),
      viewDaySheet: k(daySheet, 'view'),
      price: k(daySheet, 'price'),
      qc: k(daySheet, 'qc'),
      viewMixing: k(mixing, 'view'),
      operateMixing: k(mixing, 'operate'),
    );
  }

  static Future<SalesPerms> load() async {
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString('user_role') ?? '';
    if (role == 'admin') return fromList(role, const []);
    final perms = await UserManageService().getPermissions();
    return fromList(role, perms[role] ?? const []);
  }
}

// ───────────── labels & colours ─────────────

const Map<String, String> kSalesStatusLabel = {
  'new': 'Mới nhận lịch',
  'proposed': 'Chờ duyệt giờ',
  'approved': 'Chờ chốt KL',
  'confirmed': 'Đã chốt, gửi SX',
  'in_progress': 'Đang đổ',
  'completed': 'Hoàn thành',
  'postponed': 'Hoãn',
  'cancelled': 'Huỷ',
  'rejected': 'Từ chối',
};

const Map<String, Color> kSalesStatusColor = {
  'new': FxTokens.slate,
  'proposed': FxTokens.amber,
  'approved': FxTokens.blue,
  'confirmed': FxTokens.indigo,
  'in_progress': FxTokens.violet,
  'completed': FxTokens.green,
  'postponed': FxTokens.orange,
  'cancelled': FxTokens.red,
  'rejected': FxTokens.red,
};

const Map<String, String> kPumpLabel = {'none': 'Không bơm', 'boom': 'Bơm cần', 'line': 'Bơm dài'};
const Map<String, String> kChannelLabel = {
  'line': 'LINE',
  'phone': 'Điện thoại',
  'zalo': 'Zalo',
  'direct': 'Trực tiếp',
  'app': 'App đặt hàng',
  'other': 'Khác',
};
const Map<String, (String, Color)> kStationStatus = {
  'operating': ('Đang chạy', FxTokens.green),
  'stopped': ('Dừng', FxTokens.slate),
  'incident': ('Sự cố', FxTokens.red),
};
const Map<String, String> kActionLabel = {
  'create': 'Nhận lịch',
  'update': 'Sửa đơn',
  'edit_confirmed': 'Sửa đơn đã chốt',
  'propose': 'Đề xuất giờ',
  'reopen': 'Đặt lại lịch',
  'approve': 'Duyệt giờ',
  'reschedule': 'Đổi giờ',
  'reject': 'Từ chối',
  'confirm': 'Chốt KL, gửi SX',
  'dispatch': 'Điều xe',
  'ack': 'SX tiếp nhận',
  'start': 'Bắt đầu đổ',
  'complete': 'Hoàn thành',
  'update_info': 'Sửa thông tin',
  'qc_update': 'Sửa cấp phối',
  'final_volume': 'KL chốt cuối',
  'mix_plan': 'Chốt lịch trộn',
  'mix_issue': 'Phát lệnh trộn',
  'mix_reissue': 'Phát lại lệnh trộn',
  'mix_receive': 'Trạm nhận lệnh',
  'mix_done': 'Trạm trộn xong',
  'production_update': 'SX cập nhật',
  'postpone': 'Hoãn',
  'cancel': 'Huỷ',
  'customer_update': 'Khách báo KL',
};

/// Statuses shown by the "Đang mở" filter (default).
const String kOpenStatuses = 'new,proposed,approved,confirmed,in_progress,postponed';

// ───────────── formatting ─────────────

final _m3 = NumberFormat('#,##0.#', 'vi_VN');
String fmtM3(double? v) => v == null ? '—' : '${_m3.format(v)} m³';
String fmtNum(double? v) => v == null ? '—' : _m3.format(v);

String ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
DateTime parseYmd(String s) => DateTime.tryParse(s) ?? DateTime.now();
String ddmm(String ymdStr) => ymdStr.length >= 10 ? '${ymdStr.substring(8, 10)}/${ymdStr.substring(5, 7)}' : ymdStr;
String ddmmyyyy(String? ymdStr) =>
    ymdStr == null || ymdStr.length < 10 ? '—' : '${ymdStr.substring(8, 10)}/${ymdStr.substring(5, 7)}/${ymdStr.substring(0, 4)}';
String fmtDateTime(DateTime? d) => d == null ? '—' : DateFormat('HH:mm dd/MM').format(d);

const _weekday = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

/// "T5 25/12 · 6/11 AL"
String dayLabel(String ymdStr) {
  final d = parseYmd(ymdStr);
  final l = solarToLunar(d.day, d.month, d.year);
  return '${_weekday[d.weekday - 1]} ${ddmm(ymdStr)} · ${l.day}/${l.month}${l.leap ? 'N' : ''} AL';
}

String lunarShort(DateTime d) {
  final l = solarToLunar(d.day, d.month, d.year);
  return '${l.day}/${l.month}${l.leap ? 'N' : ''} AL';
}

String timeOf(SalesOrder o) => o.approvedTime ?? o.proposedTime ?? '--:--';

// ───────────── lunar calendar (Hồ Ngọc Đức, UTC+7) — port of src/utils/lunar.ts ─────────────

class LunarDate {
  final int day, month, year;
  final bool leap;
  const LunarDate(this.day, this.month, this.year, this.leap);
}

int _int(double v) => v.floor();

int _jdFromDate(int dd, int mm, int yy) {
  final a = _int((14 - mm) / 12);
  final y = yy + 4800 - a;
  final m = mm + 12 * a - 3;
  var jd = dd + _int((153 * m + 2) / 5) + 365 * y + _int(y / 4) - _int(y / 100) + _int(y / 400) - 32045;
  if (jd < 2299161) jd = dd + _int((153 * m + 2) / 5) + 365 * y + _int(y / 4) - 32083;
  return jd;
}

int _newMoonDay(int k, double tz) {
  final t = k / 1236.85, t2 = t * t, t3 = t2 * t, dr = math.pi / 180;
  var jd1 = 2415020.75933 + 29.53058868 * k + 0.0001178 * t2 - 0.000000155 * t3;
  jd1 += 0.00033 * math.sin((166.56 + 132.87 * t - 0.009173 * t2) * dr);
  final m = 359.2242 + 29.10535608 * k - 0.0000333 * t2 - 0.00000347 * t3;
  final mp = 306.0253 + 385.81691806 * k + 0.0107306 * t2 + 0.00001236 * t3;
  final f = 21.2964 + 390.67050646 * k - 0.0016528 * t2 - 0.00000239 * t3;
  final c1 = (0.1734 - 0.000393 * t) * math.sin(m * dr) +
      0.0021 * math.sin(2 * dr * m) -
      0.4068 * math.sin(mp * dr) +
      0.0161 * math.sin(2 * dr * mp) -
      0.0004 * math.sin(3 * dr * mp) +
      0.0104 * math.sin(2 * dr * f) -
      0.0051 * math.sin((m + mp) * dr) -
      0.0074 * math.sin((m - mp) * dr) +
      0.0004 * math.sin((2 * f + m) * dr) -
      0.0004 * math.sin((2 * f - m) * dr) -
      0.0006 * math.sin((2 * f + mp) * dr) +
      0.001 * math.sin((2 * f - mp) * dr) +
      0.0005 * math.sin((2 * mp + m) * dr);
  final deltaT = t < -11
      ? 0.001 + 0.000839 * t + 0.0002261 * t2 - 0.00000845 * t3 - 0.000000081 * t * t3
      : -0.000278 + 0.000265 * t + 0.000262 * t2;
  return _int(jd1 + c1 - deltaT + 0.5 + tz / 24);
}

int _sunLongitude(int jdn, double tz) {
  final t = (jdn - 2451545.5 - tz / 24) / 36525, t2 = t * t, dr = math.pi / 180;
  final m = 357.5291 + 35999.0503 * t - 0.0001559 * t2 - 0.00000048 * t * t2;
  final l0 = 280.46645 + 36000.76983 * t + 0.0003032 * t2;
  var dl = (1.9146 - 0.004817 * t - 0.000014 * t2) * math.sin(dr * m);
  dl += (0.019993 - 0.000101 * t) * math.sin(2 * dr * m) + 0.00029 * math.sin(3 * dr * m);
  var l = (l0 + dl) * dr;
  l -= math.pi * 2 * _int(l / (math.pi * 2));
  return _int(l / math.pi * 6);
}

int _lunarMonth11(int yy, double tz) {
  final off = _jdFromDate(31, 12, yy) - 2415021;
  final k = _int(off / 29.530588853);
  var nm = _newMoonDay(k, tz);
  if (_sunLongitude(nm, tz) >= 9) nm = _newMoonDay(k - 1, tz);
  return nm;
}

int _leapMonthOffset(int a11, double tz) {
  final k = _int((a11 - 2415021.076998695) / 29.530588853 + 0.5);
  var last = 0, i = 1;
  var arc = _sunLongitude(_newMoonDay(k + i, tz), tz);
  do {
    last = arc;
    i++;
    arc = _sunLongitude(_newMoonDay(k + i, tz), tz);
  } while (arc != last && i < 14);
  return i - 1;
}

LunarDate solarToLunar(int dd, int mm, int yy, [double tz = 7]) {
  final dayNumber = _jdFromDate(dd, mm, yy);
  final k = _int((dayNumber - 2415021.076998695) / 29.530588853);
  var monthStart = _newMoonDay(k + 1, tz);
  if (monthStart > dayNumber) monthStart = _newMoonDay(k, tz);
  var a11 = _lunarMonth11(yy, tz);
  var b11 = a11;
  int lunarYear;
  if (a11 >= monthStart) {
    lunarYear = yy;
    a11 = _lunarMonth11(yy - 1, tz);
  } else {
    lunarYear = yy + 1;
    b11 = _lunarMonth11(yy + 1, tz);
  }
  final lunarDay = dayNumber - monthStart + 1;
  final diff = _int((monthStart - a11) / 29);
  var leap = false;
  var lunarMonth = diff + 11;
  if (b11 - a11 > 365) {
    final leapDiff = _leapMonthOffset(a11, tz);
    if (diff >= leapDiff) {
      lunarMonth = diff + 10;
      if (diff == leapDiff) leap = true;
    }
  }
  if (lunarMonth > 12) lunarMonth -= 12;
  if (lunarMonth >= 11 && diff < 4) lunarYear -= 1;
  return LunarDate(lunarDay, lunarMonth, lunarYear, leap);
}

// ───────────── small widgets ─────────────

class SalesStatusPill extends StatelessWidget {
  final String status;
  const SalesStatusPill(this.status, {super.key});
  @override
  Widget build(BuildContext context) =>
      FxPill(label: kSalesStatusLabel[status] ?? status, tone: kSalesStatusColor[status] ?? FxTokens.slate, dot: true);
}

/// "Quá hạn chốt" / "Còn 45 phút" / "Chưa có giờ" for orders waiting for confirmation.
class DeadlinePill extends StatelessWidget {
  final SalesOrder order;
  const DeadlinePill(this.order, {super.key});
  @override
  Widget build(BuildContext context) {
    final s = order.deadlineState;
    if (s == null || s == 'ok') return const SizedBox.shrink();
    if (s == 'no_time') return const FxPill(label: 'Chưa có giờ', tone: FxTokens.slate, icon: Icons.schedule_rounded);
    if (s == 'overdue') return const FxPill(label: 'Quá hạn chốt', tone: FxTokens.red, icon: Icons.alarm_off_rounded, solid: true);
    final left = order.confirmDeadline?.difference(DateTime.now()).inMinutes;
    return FxPill(label: left == null ? 'Sắp tới hạn' : 'Còn ${left < 1 ? 1 : left} phút', tone: FxTokens.amber, icon: Icons.alarm_rounded);
  }
}

void showSalesSnack(BuildContext context, String text, {bool error = false}) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: error ? FxTokens.red : null,
    behavior: SnackBarBehavior.floating,
  ));
}

/// Label + value line in a detail card.
/// Chọn nhiều người (vd người duyệt): chạm để mở danh sách tích chọn.
class SalesUsersField extends StatefulWidget {
  final String label;
  final String emptyText;
  final List<SalesUser> options;
  final List<int> value;
  final ValueChanged<List<int>>? onChanged; // null = chỉ xem
  const SalesUsersField({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    this.emptyText = 'Chưa chọn',
    this.onChanged,
  });
  @override
  State<SalesUsersField> createState() => _SalesUsersFieldState();
}

class _SalesUsersFieldState extends State<SalesUsersField> {
  late List<int> _value = [...widget.value];

  @override
  void didUpdateWidget(SalesUsersField old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _value = [...widget.value];
  }

  Future<void> _pick() async {
    final picked = <int>{..._value};
    final r = await showModalBottomSheet<List<int>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          final t = FxTokens.of(ctx);
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 6.h), child: Text(widget.label, style: t.h2)),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final u in widget.options)
                        CheckboxListTile(
                          dense: true,
                          value: picked.contains(u.id),
                          title: Text(u.name),
                          onChanged: (v) => set(() => v == true ? picked.add(u.id) : picked.remove(u.id)),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 12.h),
                  child: Row(children: [
                    TextButton(onPressed: () => set(picked.clear), child: const Text('Bỏ hết')),
                    const Spacer(),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop([
                        for (final u in widget.options)
                          if (picked.contains(u.id)) u.id,
                      ]),
                      child: Text(picked.isEmpty ? 'Xong' : 'Xong (${picked.length})'),
                    ),
                  ]),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (r == null || !mounted) return;
    setState(() => _value = r);
    widget.onChanged?.call(r);
  }

  @override
  Widget build(BuildContext context) {
    final names = [
      for (final u in widget.options)
        if (_value.contains(u.id)) u.name,
    ];
    return InkWell(
      onTap: widget.onChanged == null ? null : _pick,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: widget.label,
          border: const OutlineInputBorder(),
          isDense: true,
          suffixIcon: widget.onChanged == null ? null : const Icon(Icons.arrow_drop_down_rounded),
        ),
        child: Text(names.isEmpty ? widget.emptyText : names.join(', ')),
      ),
    );
  }
}

class SalesInfoRow extends StatelessWidget {
  final String label;
  final String? value;
  final Widget? child;
  const SalesInfoRow(this.label, this.value, {super.key, this.child});
  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 5.h),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 104.w, child: Text(label, style: t.small)),
          Expanded(child: child ?? Text(value == null || value!.isEmpty ? '—' : value!, style: t.body)),
        ],
      ),
    );
  }
}

/// Loading state that can sit inside a list (FxLoadingView is itself a ListView).
class SalesLoading extends StatelessWidget {
  const SalesLoading({super.key});
  @override
  Widget build(BuildContext context) =>
      Padding(padding: EdgeInsets.symmetric(vertical: 48.h), child: const Center(child: CircularProgressIndicator()));
}

/// Single choice as chips that wrap to the next line (never breaks words on a narrow phone with large text,
/// unlike SegmentedButton).
class SalesChoiceGroup<T> extends StatelessWidget {
  final List<(T, String)> options;
  final T value;
  final ValueChanged<T>? onChanged;
  const SalesChoiceGroup({super.key, required this.options, required this.value, this.onChanged});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8.w,
        runSpacing: 6.h,
        children: options
            .map((o) => ChoiceChip(
                  label: Text(o.$2),
                  selected: o.$1 == value,
                  onSelected: onChanged == null ? null : (_) => onChanged!(o.$1),
                ))
            .toList(),
      );
}
