import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/data/sales_signals.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_order_detail_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_order_form_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_pump_alts.dart';
import 'package:nguyenanh/features/sales/presentation/sales_sheet_table.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

/// Lịch ngày (mẫu Excel của phòng kinh doanh), QLCL, lịch trộn và lệnh trộn — same API as the web
/// (SalesDaySheetPage / SalesMixingPage / SalesProductionBoard).

final _api = SalesService.instance;
const _sheetRed = Color(0xFFCC0000);
final _money = NumberFormat('#,##0', 'vi_VN');

/// "07:30" → "7h30", "07:00" → "7h".
String timeText(String? hhmm) {
  if (hhmm == null || !hhmm.contains(':')) return '';
  final p = hhmm.split(':');
  final h = int.tryParse(p[0]) ?? 0;
  final m = int.tryParse(p[1]) ?? 0;
  return '${h}h${m == 0 ? '' : m.toString().padLeft(2, '0')}';
}

/// "19/11 ÂM LỊCH"
String lunarText(DateTime d) {
  final l = solarToLunar(d.day, d.month, d.year);
  return '${l.day}/${l.month}${l.leap ? 'N' : ''} ÂM LỊCH';
}

String? _hhmm(TimeOfDay? t) => t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Lệnh trộn of an order as a short state ("Chưa phát lệnh", "Trạm đã nhận"…).
(String, Color)? mixState(SalesOrder o) {
  if (o.status == 'completed') return ('Hoàn thành', FxTokens.green);
  if (!o.isAfterConfirm) return null;
  if (o.mixIssuedAt == null) return ('Chưa phát lệnh', FxTokens.slate);
  if (o.mixChanges.isNotEmpty) return ('Đổi sau phát lệnh', FxTokens.red);
  if (o.mixDoneAt != null) return ('Trộn xong', FxTokens.green);
  if (o.mixReceivedAt != null) return ('Trạm đã nhận', FxTokens.blue);
  return ('Đã phát lệnh', FxTokens.amber);
}

// ───────────── ô của lịch ngày ─────────────

enum SheetKind { text, number, money, time, choice, user, yesNo }

/// One column of the sheet for one order: label, shown value, how to edit it and whether this user may.
class SheetField {
  final String field; // API field of PUT /sales/orders/:id/cell
  final String label;
  final String value;
  final SheetKind kind;
  final List<String> options;
  final bool canEdit;
  final bool hidden; // cột đỏ: nhập xong thì ẩn
  final dynamic current;
  const SheetField(
    this.field,
    this.label,
    this.value,
    this.kind, {
    this.options = const [],
    this.canEdit = false,
    this.hidden = false,
    this.current,
  });
}

List<SheetField> sheetFields(SalesOrder o, SalesPerms p, SalesMeta? meta) {
  final s = meta?.settings ?? const SalesSettings();
  final planning = o.isOpen;
  final after = o.isAfterConfirm;
  final kd = (planning && p.update) || (after && p.editConfirmed);
  final office = p.update && !const ['cancelled', 'rejected'].contains(o.status);
  final pumps = {...s.pumpOptions, ...?meta?.pumps.map((v) => v.name).whereType<String>()}.toList();
  List<String> withCurrent(List<String> list, String? cur) => {...list, ?cur}.toList();
  return [
    SheetField(
      'time',
      'Giờ',
      timeText(o.pourTime),
      SheetKind.time,
      current: o.pourTime,
      canEdit:
          (const ['new', 'proposed'].contains(o.status) && (p.propose || p.approve)) ||
          (o.status == 'approved' && p.approve) ||
          (after && p.editConfirmed),
    ),
    SheetField(
      'pump_option',
      'Bơm',
      o.pumpLabel,
      SheetKind.choice,
      options: withCurrent(pumps, o.pumpLabel),
      current: o.pumpLabel,
      canEdit: kd,
    ),
    SheetField('concrete_grade', 'Mác', o.grade, SheetKind.choice, options: withCurrent(s.grades, o.grade), current: o.grade, canEdit: kd),
    SheetField(
      'strength_age',
      'R',
      o.strengthAge ?? '',
      SheetKind.choice,
      options: withCurrent(s.strengthAges, o.strengthAge),
      current: o.strengthAge,
      canEdit: kd,
    ),
    SheetField('slump', 'Sụt', o.slump ?? '', SheetKind.choice, options: withCurrent(s.slumps, o.slump), current: o.slump, canEdit: kd),
    SheetField(
      'volume',
      o.confirmedVolume != null ? 'K lượng (chốt)' : 'K lượng (dự kiến)',
      fmtNum(o.volume),
      SheetKind.number,
      current: o.volume,
      canEdit: (planning && p.update) || (after && p.editConfirmed),
    ),
    SheetField('market_user_id', 'TT', o.marketUserName ?? '', SheetKind.user, current: o.marketUserId, canEdit: kd),
    SheetField(
      'pour_item',
      'Cấu kiện',
      o.pourItem ?? '',
      SheetKind.choice,
      options: withCurrent(s.pourItems, o.pourItem),
      current: o.pourItem,
      canEdit: kd,
    ),
    SheetField('note', 'Ghi chú', o.note ?? '', SheetKind.text, current: o.note, canEdit: kd),
    SheetField('qc_note', 'Ghi chú cấp phối', o.qcNote ?? '', SheetKind.text, current: o.qcNote, canEdit: p.qc && (planning || after)),
    SheetField('casting_sample', 'Đúc mẫu', o.castingSample ? 'CÓ' : 'KHÔNG', SheetKind.yesNo, current: o.castingSample, canEdit: kd),
    SheetField('contractor', 'Thầu', o.contractor ?? '', SheetKind.text, current: o.contractor, canEdit: office, hidden: true),
    SheetField('ward', 'Xã phường', o.ward ?? '', SheetKind.text, current: o.ward, canEdit: office, hidden: true),
    SheetField(
      'actual_volume',
      'KL chốt cuối',
      o.actualVolume == null ? '' : fmtNum(o.actualVolume),
      SheetKind.number,
      current: o.actualVolume,
      canEdit: o.isFirm && (p.operate || p.editConfirmed),
      hidden: true,
    ),
    SheetField(
      'unit_price',
      'Đơn giá',
      o.unitPrice == null ? '' : _money.format(o.unitPrice),
      SheetKind.money,
      current: o.unitPrice,
      canEdit: office && p.price,
      hidden: true,
    ),
  ];
}

const _reasonFields = {
  'time',
  'volume',
  'pump_option',
  'concrete_grade',
  'strength_age',
  'slump',
  'pour_item',
  'note',
  'market_user_id',
  'casting_sample',
};

/// Edits one cell; after confirmation the fields of "Sửa đơn" need a reason (as on the web).
Future<SalesOrder?> salesEditCell(BuildContext context, SalesOrder o, SheetField f, SalesMeta? meta) async {
  final needReason = _reasonFields.contains(f.field) && o.isAfterConfirm;
  final text = TextEditingController(
    text: f.kind == SheetKind.money
        ? (f.current == null ? '' : _money.format(f.current))
        : f.kind == SheetKind.number
        ? (f.current == null ? '' : fmtNum(f.current as double))
        : (f.current?.toString() ?? ''),
  );
  final reason = TextEditingController();
  String? time = f.kind == SheetKind.time ? f.current as String? : null;
  bool yes = f.current == true;
  int? userId = f.kind == SheetKind.user ? f.current as int? : null;

  dynamic valueOf() {
    switch (f.kind) {
      case SheetKind.time:
        return time;
      case SheetKind.number:
        return text.text.trim().isEmpty ? null : parseVolume(text.text);
      case SheetKind.money:
        final d = text.text.replaceAll(RegExp(r'\D'), '');
        return d.isEmpty ? null : int.parse(d);
      case SheetKind.yesNo:
        return yes;
      case SheetKind.user:
        return userId;
      default:
        return text.text.trim().isEmpty ? null : text.text.trim();
    }
  }

  return SalesSheet.show(
    context,
    SalesSheet(
      title: '${f.label} · ${o.customerName}',
      submitLabel: 'Lưu',
      validate: () {
        if (f.kind == SheetKind.number && text.text.trim().isNotEmpty && parseVolume(text.text) == null) return 'Số không hợp lệ';
        if (needReason && reason.text.trim().isEmpty) return 'Đơn đã chốt: nhập lý do';
        return null;
      },
      fields: (ctx, set) => [
        if (f.kind == SheetKind.time)
          SalesPickField(
            label: f.label,
            value: time == null ? 'Chọn giờ' : timeText(time),
            icon: Icons.schedule_rounded,
            onTap: () async {
              final picked = await pickSalesTime(ctx, time);
              if (picked != null) set(() => time = _hhmm(picked));
            },
          )
        else if (f.kind == SheetKind.yesNo)
          Padding(
            padding: EdgeInsets.only(bottom: 10.h),
            child: SalesChoiceGroup<bool>(
              options: const [(false, 'KHÔNG'), (true, 'CÓ')],
              value: yes,
              onChanged: (v) => set(() => yes = v),
            ),
          )
        else if (f.kind == SheetKind.user)
          Padding(
            padding: EdgeInsets.only(bottom: 10.h),
            child: DropdownButtonFormField<int?>(
              initialValue: userId,
              isExpanded: true,
              decoration: InputDecoration(labelText: f.label, border: const OutlineInputBorder(), isDense: true),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('—')),
                ...?meta?.users.map(
                  (u) => DropdownMenuItem<int?>(
                    value: u.id,
                    child: Text(u.name, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: (v) => set(() => userId = v),
            ),
          )
        else ...[
          if (f.kind == SheetKind.choice && f.options.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: 10.h),
              child: Wrap(
                spacing: 6.w,
                runSpacing: 6.h,
                children: f.options
                    .map((v) => ChoiceChip(label: Text(v), selected: text.text == v, onSelected: (_) => set(() => text.text = v)))
                    .toList(),
              ),
            ),
          salesTextField(
            text,
            f.label,
            maxLines: f.kind == SheetKind.text ? 3 : 1,
            keyboard: f.kind == SheetKind.number
                ? const TextInputType.numberWithOptions(decimal: true)
                : f.kind == SheetKind.money
                ? TextInputType.number
                : null,
            formatters: f.kind == SheetKind.money ? [_MoneyFormatter()] : null,
          ),
        ],
        if (needReason) salesTextField(reason, 'Lý do sửa', maxLines: 2),
      ],
      onSubmit: () => _api.cell(o.id, field: f.field, value: valueOf(), version: o.version, reason: needReason ? reason.text.trim() : null),
    ),
  );
}

/// "1250000" → "1.250.000" while typing.
class _MoneyFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final s = _money.format(int.parse(digits));
    return TextEditingValue(
      text: s,
      selection: TextSelection.collapsed(offset: s.length),
    );
  }
}

// ───────────── Lịch ngày ─────────────

class SalesDaySheetTab extends StatefulWidget {
  final SalesPerms perms;
  const SalesDaySheetTab({super.key, required this.perms});
  @override
  State<SalesDaySheetTab> createState() => _SalesDaySheetTabState();
}

class _SalesDaySheetTabState extends State<SalesDaySheetTab> with AutomaticKeepAliveClientMixin {
  DateTime _day = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  DaySheet? _sheet;
  SalesMeta? _meta;
  bool _loading = true;
  String? _error;
  bool _hidden = false;
  bool _closed = false;
  bool _table = true; // bảng theo file mẫu; "Thẻ" cho ai thích
  Timer? _poll;

  SalesPerms get p => widget.perms;

  @override
  bool get wantKeepAlive => true;

  Future<void> _fullScreen() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SalesSheetFullPage(
          title: 'LỊCH NGÀY ${DateFormat('dd/MM/yyyy').format(_day)} (${lunarText(_day)})',
          load: () => _api.daySheet(ymd(_day)),
          onTap: _openRow,
          showHidden: _hidden,
          showClosed: _closed,
          canSeePrice: p.price,
          pumpColors: _meta?.settings.pumpColors ?? const {},
        ),
      ),
    );
    if (mounted) _load(silent: true);
  }

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => _load(silent: true));
    SalesSignals.instance.addListener(_onSignal);
  }

  @override
  void dispose() {
    _poll?.cancel();
    SalesSignals.instance.removeListener(_onSignal);
    super.dispose();
  }

  void _onSignal() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    final day = ymd(_day);
    try {
      final r = await Future.wait([_api.daySheet(day), _api.meta()]);
      if (!mounted || day != ymd(_day)) return;
      setState(() {
        _sheet = r[0] as DaySheet;
        _meta = r[1] as SalesMeta;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SalesService.errorText(e, 'Không tải được lịch ngày');
        _loading = false;
      });
    }
  }

  void _go(DateTime d) {
    setState(() {
      _day = d;
      _sheet = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = FxTokens.of(context);
    final s = _sheet;
    return Scaffold(
      backgroundColor: t.bg,
      floatingActionButton: p.create
          ? FloatingActionButton.extended(
              heroTag: 'sales-create',
              onPressed: () async {
                final o = await Navigator.of(context).push<SalesOrder>(MaterialPageRoute(builder: (_) => SalesOrderFormPage(perms: p)));
                if (o == null || !mounted) return;
                _load(silent: true);
                final changed = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => SalesOrderDetailPage(orderId: o.id, perms: p),
                  ),
                );
                if (changed == true && mounted) _load(silent: true);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nhận lịch'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(12.w, 8.h, 12.w, 40.h),
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: 'LỊCH NGÀY ${DateFormat('dd/MM/yyyy').format(_day)} '),
                  TextSpan(
                    text: '(${lunarText(_day)})',
                    style: const TextStyle(color: _sheetRed),
                  ),
                ],
              ),
              style: t.h2.copyWith(fontWeight: FontWeight.w800),
            ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Ngày trước',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left_rounded),
                  onPressed: () => _go(_day.subtract(const Duration(days: 1))),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final d = await pickSalesDate(context, _day, allowPast: true);
                      if (d != null) _go(d);
                    },
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 8.h),
                      child: Text(dayLabel(ymd(_day)), textAlign: TextAlign.center, style: t.h3),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Ngày sau',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right_rounded),
                  onPressed: () => _go(_day.add(const Duration(days: 1))),
                ),
              ],
            ),
            if (s != null) _summary(t, s),
            SizedBox(height: 8.h),
            if (_loading && s == null)
              const SalesLoading()
            else if (_error != null && s == null)
              FxEmpty(icon: Icons.error_outline_rounded, title: _error!)
            else if (s != null && s.items.isEmpty)
              const FxEmpty(icon: Icons.event_busy_rounded, title: 'Chưa có lịch')
            else if (s != null && _table)
              SalesSheetTable(
                sheet: s,
                showHidden: _hidden,
                showClosed: _closed,
                canSeePrice: p.price,
                pumpColors: _meta?.settings.pumpColors ?? const {},
                onTap: _openRow,
              )
            else if (s != null) ...[
              ...s.firm.asMap().entries.map((e) => _row(t, e.value, e.key + 1)),
              _total(t, s),
              ...s.open.map((o) => _row(t, o, null)),
              if (_closed) ...s.closed.map((o) => _row(t, o, null, muted: true)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _summary(FxTokens t, DaySheet s) {
    final ok = s.issues.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8.w,
          runSpacing: 6.h,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            InkWell(
              onTap: ok ? null : () => _showIssues(s.issues),
              child: FxPill(
                label: ok ? 'Dữ liệu hợp lệ' : '${s.issues.length} lỗi dữ liệu',
                tone: ok ? FxTokens.green : FxTokens.red,
                icon: ok ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
              ),
            ),
            if (s.qcMissing > 0) FxPill(label: '${s.qcMissing} chờ QLCL', tone: FxTokens.red),
            if (s.notIssued > 0) FxPill(label: '${s.notIssued} chưa phát lệnh', tone: FxTokens.amber),
          ],
        ),
        SizedBox(height: 6.h),
        Text(
          'Chốt ${fmtM3(s.firmM3)} · chưa chốt ${fmtM3(s.openM3)}${s.plantM3 != null ? ' · trạm đã xuất ${fmtM3(s.plantM3)}' : ''}',
          style: t.small,
        ),
        SizedBox(height: 4.h),
        Wrap(
          spacing: 14.w,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SalesChoiceGroup<bool>(
              value: _table,
              onChanged: (v) => setState(() => _table = v),
              options: const [(true, 'Bảng'), (false, 'Thẻ')],
            ),
            if (_table)
              IconButton(
                tooltip: 'Toàn màn hình',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.fullscreen_rounded),
                onPressed: _fullScreen,
              ),
            _switch(t, 'Cột ẩn', _hidden, (v) => setState(() => _hidden = v)),
            if (s.closed.isNotEmpty) _switch(t, 'Hoãn / huỷ (${s.closed.length})', _closed, (v) => setState(() => _closed = v)),
          ],
        ),
      ],
    );
  }

  Widget _switch(FxTokens t, String label, bool v, ValueChanged<bool> onChanged) => InkWell(
    onTap: () => onChanged(!v),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.scale(
          scale: 0.8,
          child: Switch(value: v, onChanged: onChanged),
        ),
        Text(label, style: t.body),
      ],
    ),
  );

  void _showIssues(List<String> issues) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) {
        final t = FxTokens.of(ctx);
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
            children: [
              Text('Cần xem lại', style: t.h2),
              SizedBox(height: 8.h),
              ...issues.map(
                (x) => Padding(
                  padding: EdgeInsets.only(bottom: 6.h),
                  child: Text('• $x', style: t.body),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _total(FxTokens t, DaySheet s) => Container(
    margin: EdgeInsets.only(bottom: 8.h),
    padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
    decoration: BoxDecoration(color: const Color(0xFFCFE2F3), borderRadius: BorderRadius.circular(8.r)),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'TỔNG · ${s.firm.length} đơn đã chốt',
            style: t.h3.copyWith(color: const Color(0xFF0B5394)),
            overflow: TextOverflow.ellipsis,
          ),
        ),
        Text(fmtM3(s.firmM3), style: t.h3.copyWith(color: const Color(0xFF0B5394))),
        if (s.mixedM3 > 0) Text(' · xuất ${fmtNum(s.mixedM3)}', style: t.small),
      ],
    ),
  );

  Future<void> _openRow(SalesOrder o) async {
    final fields = sheetFields(o, p, _meta);
    final picked = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        final t = FxTokens.of(ctx);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.95,
          builder: (_, scroll) => ListView(
            controller: scroll,
            padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
            children: [
              Text(o.customerName, style: t.h2),
              Text([o.code, o.siteName].whereType<String>().join(' · '), style: t.small),
              SizedBox(height: 8.h),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(ctx).pop('detail'),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Mở chi tiết đơn'),
              ),
              SizedBox(height: 6.h),
              ...fields.map(
                (f) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(f.label, style: t.small.copyWith(color: f.hidden ? _sheetRed : null)),
                  subtitle: Text(
                    f.value.isEmpty ? '—' : f.value,
                    style: t.body.copyWith(
                      fontWeight: FontWeight.w600,
                      color: f.field == 'qc_note' && f.value.isNotEmpty ? _sheetRed : null,
                    ),
                  ),
                  trailing: f.canEdit ? const Icon(Icons.edit_outlined, size: 18) : null,
                  onTap: f.canEdit ? () => Navigator.of(ctx).pop(f) : null,
                ),
              ),
            ],
          ),
        );
      },
    );
    if (!mounted || picked == null) return;
    if (picked == 'detail') {
      final changed = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => SalesOrderDetailPage(orderId: o.id, perms: p),
        ),
      );
      if (changed == true) _load(silent: true);
      return;
    }
    if (picked is SheetField) {
      final saved = await salesEditCell(context, o, picked, _meta);
      if (saved != null) {
        if (mounted) showSalesSnack(context, 'Đã lưu');
        _load(silent: true);
      } else {
        _load(silent: true);
      }
    }
  }

  Widget _row(FxTokens t, SalesOrder o, int? index, {bool muted = false}) {
    final done = (o.actual?.count ?? 0) > 0 ? o.actual!.m3 : null;
    final want = o.volume;
    Color? progressColor;
    if (done != null && want != null) {
      progressColor = (done - want).abs() < 0.01 ? FxTokens.green : (done < want ? FxTokens.amber : FxTokens.red);
    }
    final ms = mixState(o);
    final tone = kSalesStatusColor[o.status] ?? FxTokens.slate;
    final small = t.small;
    return Opacity(
      opacity: muted ? 0.5 : 1,
      child: Container(
        margin: EdgeInsets.only(bottom: 8.h),
        decoration: BoxDecoration(
          color: t.card,
          borderRadius: BorderRadius.circular(FxTokens.rTile),
          border: Border(left: BorderSide(color: tone, width: 3)),
          boxShadow: t.shadow,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(FxTokens.rTile),
          onTap: () => _openRow(o),
          child: Padding(
            padding: EdgeInsets.fromLTRB(10.w, 8.h, 10.w, 8.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (index != null)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.h),
                        margin: EdgeInsets.only(right: 6.w),
                        decoration: BoxDecoration(color: const Color(0xFF0B5394), borderRadius: BorderRadius.circular(4.r)),
                        child: Text(
                          '$index',
                          style: t.small.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      )
                    else
                      Padding(
                        padding: EdgeInsets.only(right: 6.w),
                        child: SalesStatusPill(o.status),
                      ),
                    Text(o.pourTime == null ? 'Chưa có giờ' : timeText(o.pourTime), style: t.num(15.sp, color: t.ink(tone))),
                    SizedBox(width: 8.w),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: EdgeInsets.symmetric(horizontal: 4.w),
                          decoration: BoxDecoration(
                            color: pumpTone(_meta?.settings.pumpColors ?? const {}, pumpCellText(o))?.bg,
                            borderRadius: BorderRadius.circular(4.r),
                          ),
                          child: Text(
                            pumpCellText(o),
                            style: small.copyWith(color: pumpTone(_meta?.settings.pumpColors ?? const {}, pumpCellText(o))?.fg),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    Text(fmtM3(want), style: t.h3.copyWith(color: o.confirmedVolume == null ? t.textMuted : null)),
                  ],
                ),
                SizedBox(height: 4.h),
                Text(
                  o.customerName,
                  style: t.h3.copyWith(decoration: muted ? TextDecoration.lineThrough : null),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (o.siteName != null) Text(o.siteName!, style: small, maxLines: 2, overflow: TextOverflow.ellipsis),
                SizedBox(height: 2.h),
                Text(
                  [
                    [o.grade, o.strengthAge].whereType<String>().join(' '),
                    if (o.slump != null) 'sụt ${o.slump}',
                    o.pourItem,
                    if (o.marketUserName != null) 'TT: ${o.marketUserName}',
                  ].whereType<String>().where((x) => x.isNotEmpty).join(' · '),
                  style: t.body,
                ),
                if (o.note != null) Text(o.note!, style: small),
                if (o.qcNote != null)
                  Container(
                    margin: EdgeInsets.only(top: 4.h),
                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                    decoration: BoxDecoration(color: t.soft(_sheetRed), borderRadius: BorderRadius.circular(6.r)),
                    child: Text(
                      o.qcNote!,
                      style: t.body.copyWith(color: _sheetRed, fontWeight: FontWeight.w700),
                    ),
                  ),
                if (_hidden) ...[
                  SizedBox(height: 4.h),
                  Text(
                    [
                      o.code,
                      o.customerCode,
                      if (o.contractor != null) 'Thầu: ${o.contractor}',
                      if (o.ward != null) o.ward,
                      o.siteContactPhone ?? o.customerPhone,
                      if (o.actualVolume != null) 'chốt cuối ${fmtNum(o.actualVolume)}',
                      if (o.unitPrice != null) '${_money.format(o.unitPrice)} đ/m³',
                    ].whereType<String>().join(' · '),
                    style: small.copyWith(color: _sheetRed),
                  ),
                ],
                if (done != null || o.castingSample || ms != null) ...[
                  SizedBox(height: 6.h),
                  Wrap(
                    spacing: 6.w,
                    runSpacing: 4.h,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (done != null) FxPill(label: 'Tiến độ ${fmtNum(done)}', tone: progressColor ?? FxTokens.slate, solid: true),
                      if (o.castingSample) const FxPill(label: 'Đúc mẫu', tone: FxTokens.violet),
                      if (ms != null) FxPill(label: ms.$1, tone: ms.$2),
                    ],
                  ),
                ],
                if (o.trucks.isNotEmpty) ...[SizedBox(height: 4.h), Text(o.trucks, style: t.tiny)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ───────────── Lệnh trộn (vận hành trạm) ─────────────

class SalesMixingTab extends StatefulWidget {
  final SalesPerms perms;
  const SalesMixingTab({super.key, required this.perms});
  @override
  State<SalesMixingTab> createState() => _SalesMixingTabState();
}

class _SalesMixingTabState extends State<SalesMixingTab> with AutomaticKeepAliveClientMixin {
  DateTime _day = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  List<MixingStation>? _stations;
  bool _loading = true;
  String? _error;
  int? _busy;
  Timer? _poll;

  SalesPerms get p => widget.perms;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _load(silent: true));
    SalesSignals.instance.addListener(_onSignal);
  }

  @override
  void dispose() {
    _poll?.cancel();
    SalesSignals.instance.removeListener(_onSignal);
    super.dispose();
  }

  void _onSignal() => _load(silent: true);

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    final day = ymd(_day);
    try {
      final r = await _api.mixing(day);
      if (!mounted || day != ymd(_day)) return;
      setState(() {
        _stations = r.stations;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SalesService.errorText(e, 'Không tải được lệnh trộn');
        _loading = false;
      });
    }
  }

  void _go(DateTime d) {
    setState(() {
      _day = d;
      _stations = null;
    });
    _load();
  }

  int? _stationId;

  bool _done(SalesOrder o) => o.mixDoneAt != null || o.status == 'completed';
  bool _closed(SalesOrder o) => ['cancelled', 'postponed', 'rejected'].contains(o.status);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = FxTokens.of(context);
    final stations = _stations ?? const <MixingStation>[];
    MixingStation? station;
    if (stations.isNotEmpty) {
      station = stations.firstWhere((s) => s.id == _stationId, orElse: () => stations.first);
    }
    final list = station?.orders ?? const <SalesOrder>[];
    final todo = list.where((o) => !_done(o) && !_closed(o)).toList();
    final rest = [...list.where(_done), ...list.where((o) => _closed(o) && !_done(o))];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(12.w, 8.h, 12.w, 40.h),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Ngày trước',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () => _go(_day.subtract(const Duration(days: 1))),
              ),
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final d = await pickSalesDate(context, _day, allowPast: true);
                    if (d != null) _go(d);
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 8.h),
                    child: Text(dayLabel(ymd(_day)), textAlign: TextAlign.center, style: t.h3),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Ngày sau',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () => _go(_day.add(const Duration(days: 1))),
              ),
            ],
          ),
          if (stations.length > 1) ...[
            SalesChoiceGroup<int>(
              value: station!.id,
              onChanged: (v) => setState(() => _stationId = v),
              options: stations.map((s) {
                final left = s.orders.where((o) => !_done(o) && !_closed(o)).length;
                return (s.id, left > 0 ? '${s.name} ($left)' : s.name);
              }).toList(),
            ),
            SizedBox(height: 8.h),
          ],
          if (_loading && _stations == null)
            const SalesLoading()
          else if (_error != null && _stations == null)
            FxEmpty(icon: Icons.error_outline_rounded, title: _error!)
          else if (station == null || list.isEmpty)
            const FxEmpty(icon: Icons.blender_outlined, title: 'Chưa có lệnh trộn')
          else ...[
            Text(
              '${station.name}: chờ trộn ${todo.length} · ${fmtM3(todo.fold<double>(0, (a, o) => a + (o.volume ?? 0)))} · xong ${list.where(_done).length}',
              style: t.small,
            ),
            SizedBox(height: 8.h),
            for (var i = 0; i < todo.length; i++) _order(t, todo[i], i == 0),
            if (todo.isEmpty)
              Container(
                padding: EdgeInsets.symmetric(vertical: 14.h),
                decoration: BoxDecoration(color: t.soft(FxTokens.green), borderRadius: BorderRadius.circular(FxTokens.rTile)),
                child: Text(
                  'Đã trộn hết lệnh',
                  textAlign: TextAlign.center,
                  style: t.body.copyWith(color: FxTokens.green),
                ),
              ),
            if (rest.isNotEmpty) ...[
              SizedBox(height: 10.h),
              FxCard(
                padding: EdgeInsets.zero,
                child: Column(
                  children: rest
                      .map(
                        (o) => ListTile(
                          dense: true,
                          onTap: () => _open(o),
                          title: Text('${timeText(o.pourTime)} · ${o.customerName}', maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Text(
                            _done(o) ? '✓ ${fmtM3(o.volume)}' : (o.status == 'postponed' ? 'Hoãn' : 'Huỷ'),
                            style: t.small.copyWith(color: _done(o) ? FxTokens.green : FxTokens.red),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Future<void> _open(SalesOrder o) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SalesOrderDetailPage(orderId: o.id, perms: p),
      ),
    );
    if (changed == true) _load(silent: true);
  }

  Widget _order(FxTokens t, SalesOrder o, bool next) {
    return Container(
      margin: EdgeInsets.only(bottom: 10.h),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(FxTokens.rTile),
        border: Border.all(color: next ? FxTokens.blue : t.border, width: next ? 2 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(FxTokens.rTile),
        onTap: () => _open(o),
        child: Padding(
          padding: EdgeInsets.all(12.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (next) ...[const FxPill(label: 'Tiếp theo', tone: FxTokens.blue, solid: true), SizedBox(width: 8.w)],
                  Text(timeText(o.pourTime).isEmpty ? '--' : timeText(o.pourTime), style: t.num(22.sp)),
                  const Spacer(),
                  Text(fmtM3(o.volume), style: t.num(22.sp, color: FxTokens.blue)),
                ],
              ),
              SizedBox(height: 4.h),
              Text(
                [
                  [o.grade, o.strengthAge].whereType<String>().join(' '),
                  if (o.slump != null) 'sụt ${o.slump}',
                  o.pumpLabel,
                  if (o.castingSample) 'đúc mẫu',
                ].join(' · '),
                style: t.h3,
              ),
              if (o.qcNote != null)
                Container(
                  width: double.infinity,
                  margin: EdgeInsets.only(top: 6.h),
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 5.h),
                  decoration: BoxDecoration(color: t.soft(_sheetRed), borderRadius: BorderRadius.circular(6.r)),
                  child: Text(o.qcNote!, style: t.h3.copyWith(color: _sheetRed)),
                ),
              if (o.mixChanges.isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 4.h),
                  child: Text('Đổi: ${o.mixChanges.join('; ')}', style: t.small.copyWith(color: FxTokens.red)),
                ),
              SizedBox(height: 6.h),
              Text(
                o.customerName,
                style: t.body.copyWith(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (o.siteName != null) Text(o.siteName!, style: t.small, maxLines: 1, overflow: TextOverflow.ellipsis),
              SizedBox(height: 8.h),
              Row(
                children: [
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: o.code));
                      showSalesSnack(context, 'Đã chép ${o.code}');
                    },
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          o.code,
                          style: t.small.copyWith(fontWeight: FontWeight.w700, color: t.text),
                        ),
                        SizedBox(width: 4.w),
                        Icon(Icons.copy_rounded, size: 14.sp, color: t.textMuted),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (p.operateMixing)
                    FilledButton.icon(
                      onPressed: _busy == o.id
                          ? null
                          : () async {
                              setState(() => _busy = o.id);
                              await salesStationDone(context, o);
                              if (!mounted) return;
                              setState(() => _busy = null);
                              _load(silent: true);
                            },
                      icon: Icon(Icons.check_rounded, size: 18.sp),
                      label: const Text('Hoàn thành'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Trạm báo hoàn thành: đơn xong (khối lượng giữ theo kinh doanh).
Future<SalesOrder?> salesStationDone(BuildContext context, SalesOrder o) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Hoàn thành ${o.customerName}?'),
      content: Text('${o.grade} · ${fmtM3(o.volume)}'),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Đóng')),
        FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Hoàn thành')),
      ],
    ),
  );
  if (go != true || !context.mounted) return null;
  return salesQuick(context, () => _api.mixDone(o.id), 'Đã hoàn thành');
}

// ───────────── sản xuất: lịch trộn, phát lệnh, người vận hành ─────────────

/// Chốt lịch trộn: trạm, giờ trộn, thứ tự, ghi chú SX.
Future<SalesOrder?> salesMixPlan(BuildContext context, SalesOrder o, SalesMeta meta) {
  int? stationId = o.stationId;
  String? mixTime = o.mixTime;
  final seq = TextEditingController(text: o.mixSeq?.toString() ?? '');
  final note = TextEditingController(text: o.productionNote ?? '');
  return SalesSheet.show(
    context,
    SalesSheet(
      title: 'Lịch trộn · ${o.customerName}',
      submitLabel: 'Lưu',
      validate: () {
        final s = seq.text.trim();
        if (s.isNotEmpty && (int.tryParse(s) == null || int.parse(s) < 1)) return 'Thứ tự không hợp lệ';
        return null;
      },
      fields: (ctx, set) => [
        Padding(
          padding: EdgeInsets.only(bottom: 10.h),
          child: DropdownButtonFormField<int?>(
            initialValue: stationId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Trạm trộn', border: OutlineInputBorder(), isDense: true),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('Chưa chọn')),
              ...meta.stations.map((s) => DropdownMenuItem<int?>(value: s.id, child: Text(s.name))),
            ],
            onChanged: (v) => set(() => stationId = v),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: SalesPickField(
                label: 'Giờ trộn',
                value: mixTime == null ? 'Chọn giờ' : timeText(mixTime),
                icon: Icons.schedule_rounded,
                onTap: () async {
                  final picked = await pickSalesTime(ctx, mixTime ?? o.pourTime);
                  if (picked != null) set(() => mixTime = _hhmm(picked));
                },
              ),
            ),
            SizedBox(width: 10.w),
            SizedBox(
              width: 96.w,
              child: salesTextField(seq, 'Thứ tự', keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly]),
            ),
          ],
        ),
        salesTextField(note, 'Ghi chú sản xuất', maxLines: 3),
      ],
      onSubmit: () => _api.mixPlan(o.id, {
        'station_id': stationId,
        'mix_time': mixTime,
        'mix_seq': seq.text.trim().isEmpty ? null : int.parse(seq.text.trim()),
        'production_note': note.text.trim().isEmpty ? null : note.text.trim(),
        'version': o.version,
      }),
    ),
  );
}

/// Phát lệnh trộn: chọn trạm (đổi trạm = phát lại); QLCL chưa ghi chú cấp phối → hỏi lại trước.
Future<SalesOrder?> salesMixIssue(BuildContext context, SalesOrder o, SalesMeta meta) async {
  final stationId = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: meta.stations
            .map(
              (s) => ListTile(
                leading: Icon(s.id == o.stationId && o.mixIssuedAt != null ? Icons.radio_button_checked : Icons.factory_outlined),
                title: Text(s.name),
                onTap: () => Navigator.of(ctx).pop(s.id),
              ),
            )
            .toList(),
      ),
    ),
  );
  if (stationId == null || !context.mounted) return null;
  if (o.qcNote == null) {
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('QLCL chưa ghi chú cấp phối'),
        content: const Text('Vẫn phát lệnh?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Đóng')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Phát lệnh')),
        ],
      ),
    );
    if (go != true || !context.mounted) return null;
  }
  return salesQuick(context, () => _api.mixIssue(o.id, o.version, stationId: stationId), 'Đã phát lệnh');
}

/// "Người trực trạm": ai nhận lệnh trộn của trạm nào (trạm chưa gán ai: mọi người có quyền trạm đều nhận).
Future<void> showStationOperators(BuildContext context, SalesMeta meta) async {
  Map<int, List<int>> map;
  try {
    map = await _api.stationOperators();
  } catch (e) {
    if (context.mounted) showSalesSnack(context, SalesService.errorText(e), error: true);
    return;
  }
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final t = FxTokens.of(ctx);
        String names(List<int> ids) =>
            ids.isEmpty ? 'Chưa gán' : ids.map((id) => meta.users.where((u) => u.id == id).firstOrNull?.name ?? '#$id').join(', ');
        return ListView(
          shrinkWrap: true,
          padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
          children: [
            Text('Người trực trạm', style: t.h2),
            SizedBox(height: 8.h),
            ...meta.stations.map(
              (s) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(s.name, style: t.h3),
                subtitle: Text(names(map[s.id] ?? const []), style: t.small),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () async {
                  final ids = await _pickUsers(ctx, meta, map[s.id] ?? const [], s.name);
                  if (ids == null) return;
                  try {
                    await _api.setStationOperators(s.id, ids);
                    set(() => map[s.id] = ids);
                  } catch (e) {
                    if (ctx.mounted) showSalesSnack(ctx, SalesService.errorText(e), error: true);
                  }
                },
              ),
            ),
          ],
        );
      },
    ),
  );
}

Future<List<int>?> _pickUsers(BuildContext context, SalesMeta meta, List<int> initial, String title) {
  final picked = {...initial};
  var q = '';
  return showModalBottomSheet<List<int>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final t = FxTokens.of(ctx);
        final list = meta.users.where((u) => q.isEmpty || u.name.toLowerCase().contains(q.toLowerCase())).toList();
        return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.75,
            child: Column(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 8.h),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(title, style: t.h2),
                      SizedBox(height: 8.h),
                      TextField(
                        decoration: const InputDecoration(
                          hintText: 'Tìm tên',
                          prefixIcon: Icon(Icons.search_rounded),
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (v) => set(() => q = v),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    children: list
                        .map(
                          (u) => CheckboxListTile(
                            dense: true,
                            value: picked.contains(u.id),
                            title: Text(u.name),
                            onChanged: (v) => set(() => v == true ? picked.add(u.id) : picked.remove(u.id)),
                          ),
                        )
                        .toList(),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 12.h),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Đóng')),
                      ),
                      SizedBox(width: 10.w),
                      Expanded(
                        child: FilledButton(onPressed: () => Navigator.of(ctx).pop(picked.toList()), child: Text('Lưu (${picked.length})')),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
