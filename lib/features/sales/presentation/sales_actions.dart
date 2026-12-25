import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

/// Order actions of the flow (bottom sheets). Each returns the updated order, or null when cancelled / failed
/// (the error is shown in the sheet; a 409 closes it and asks the caller to reload).

String? _hhmm(TimeOfDay? t) => t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
TimeOfDay? _tod(String? s) {
  if (s == null || !s.contains(':')) return null;
  final p = s.split(':');
  return TimeOfDay(hour: int.tryParse(p[0]) ?? 0, minute: int.tryParse(p[1]) ?? 0);
}

Future<DateTime?> pickSalesDate(BuildContext context, DateTime initial, {bool allowPast = false}) {
  final today = DateTime.now();
  final first = allowPast ? DateTime(today.year - 1) : DateTime(today.year, today.month, today.day);
  return showDatePicker(
    context: context,
    initialDate: initial.isBefore(first) ? first : initial,
    firstDate: first,
    lastDate: DateTime(today.year + 2),
    locale: const Locale('vi'),
  );
}

Future<TimeOfDay?> pickSalesTime(BuildContext context, String? initial) => showTimePicker(
      context: context,
      initialTime: _tod(initial) ?? const TimeOfDay(hour: 7, minute: 0),
      builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!),
    );

/// Shell of every action sheet: title, scrollable fields, error line, [Huỷ] [submit].
class SalesSheet extends StatefulWidget {
  final String title;
  final String submitLabel;
  final bool danger;
  final List<Widget> Function(BuildContext context, void Function(VoidCallback) setState) fields;
  final Future<SalesOrder> Function() onSubmit;
  final String? Function()? validate;

  const SalesSheet({
    super.key,
    required this.title,
    required this.submitLabel,
    required this.fields,
    required this.onSubmit,
    this.validate,
    this.danger = false,
  });

  static Future<SalesOrder?> show(BuildContext context, SalesSheet sheet) => showModalBottomSheet<SalesOrder>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder: (_) => sheet,
      );

  @override
  State<SalesSheet> createState() => _SalesSheetState();
}

class _SalesSheetState extends State<SalesSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    final v = widget.validate?.call();
    if (v != null) {
      setState(() => _error = v);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final o = await widget.onSubmit();
      if (mounted) Navigator.of(context).pop(o);
    } catch (e) {
      if (!mounted) return;
      if (SalesService.isConflict(e)) {
        Navigator.of(context).pop();
        showSalesSnack(context, SalesService.errorText(e), error: true);
        return;
      }
      setState(() {
        _busy = false;
        _error = SalesService.errorText(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.title, style: t.h2),
            SizedBox(height: 12.h),
            ...widget.fields(context, setState),
            if (_error != null) ...[
              SizedBox(height: 8.h),
              Text(_error!, style: TextStyle(color: FxTokens.red, fontSize: 12.5.sp)),
            ],
            SizedBox(height: 14.h),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Đóng')),
                ),
                SizedBox(width: 10.w),
                Expanded(
                  child: FilledButton(
                    style: widget.danger ? FilledButton.styleFrom(backgroundColor: FxTokens.red) : null,
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? SizedBox(width: 18.w, height: 18.w, child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text(widget.submitLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Tappable field that shows a value and opens a picker.
class SalesPickField extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;
  const SalesPickField({super.key, required this.label, required this.value, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: 10.h),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: InputDecorator(
            decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true, suffixIcon: Icon(icon, size: 18)),
            child: Text(value),
          ),
        ),
      );
}

Widget salesTextField(TextEditingController c, String label,
        {int maxLines = 1, TextInputType? keyboard, String? hint, List<TextInputFormatter>? formatters}) =>
    Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: TextField(
        controller: c,
        maxLines: maxLines,
        minLines: 1,
        keyboardType: keyboard,
        inputFormatters: formatters,
        decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder(), isDense: true),
      ),
    );

final _decimal = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];
double? parseVolume(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

// ───────────── actions ─────────────

final _api = SalesService.instance;

Future<SalesOrder?> salesPropose(BuildContext context, SalesOrder o) {
  var date = parseYmd(o.pourDate);
  String? time = o.proposedTime ?? o.approvedTime;
  final note = TextEditingController();
  return SalesSheet.show(
    context,
    SalesSheet(
      title: o.status == 'postponed' ? 'Đặt lại lịch' : 'Đề xuất giờ đổ',
      submitLabel: 'Gửi KD duyệt',
      validate: () => time == null ? 'Chọn giờ đổ' : null,
      fields: (ctx, set) => [
        SalesPickField(
          label: 'Ngày đổ',
          value: dayLabel(ymd(date)),
          icon: Icons.event_rounded,
          onTap: () async {
            final d = await pickSalesDate(ctx, date);
            if (d != null) set(() => date = d);
          },
        ),
        SalesPickField(
          label: 'Giờ đề xuất',
          value: time ?? 'Chọn giờ',
          icon: Icons.schedule_rounded,
          onTap: () async {
            final t = await pickSalesTime(ctx, time);
            if (t != null) set(() => time = _hhmm(t));
          },
        ),
        salesTextField(note, 'Ghi chú', maxLines: 3),
      ],
      onSubmit: () => _api.propose(o.id, {
        'pour_date': ymd(date),
        'proposed_time': time,
        if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
        'version': o.version,
      }),
    ),
  );
}

Future<SalesOrder?> salesApprove(BuildContext context, SalesOrder o) {
  var date = parseYmd(o.pourDate);
  String? time = o.approvedTime ?? o.proposedTime;
  final note = TextEditingController();
  return SalesSheet.show(
    context,
    SalesSheet(
      title: o.status == 'approved' ? 'Đổi giờ đổ' : 'Duyệt giờ đổ',
      submitLabel: o.status == 'approved' ? 'Đổi giờ' : 'Duyệt',
      validate: () => time == null ? 'Chọn giờ đổ' : null,
      fields: (ctx, set) => [
        if (o.proposedTime != null)
          Padding(
            padding: EdgeInsets.only(bottom: 10.h),
            child: Text('Thị trường đề xuất: ${o.proposedTime} ${ddmm(o.pourDate)}', style: FxTokens.of(ctx).small),
          ),
        SalesPickField(
          label: 'Ngày đổ',
          value: dayLabel(ymd(date)),
          icon: Icons.event_rounded,
          onTap: () async {
            final d = await pickSalesDate(ctx, date);
            if (d != null) set(() => date = d);
          },
        ),
        SalesPickField(
          label: 'Giờ đổ',
          value: time ?? 'Chọn giờ',
          icon: Icons.schedule_rounded,
          onTap: () async {
            final t = await pickSalesTime(ctx, time);
            if (t != null) set(() => time = _hhmm(t));
          },
        ),
        salesTextField(note, 'Ghi chú', maxLines: 3),
      ],
      onSubmit: () => _api.approve(o.id, {
        'pour_date': ymd(date),
        'approved_time': time,
        if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
        'version': o.version,
      }),
    ),
  );
}

Future<SalesOrder?> _reasonAction(BuildContext context, SalesOrder o,
    {required String title, required String submit, required String label, bool danger = false,
    required Future<SalesOrder> Function(String reason) call}) {
  final reason = TextEditingController();
  return SalesSheet.show(
    context,
    SalesSheet(
      title: title,
      submitLabel: submit,
      danger: danger,
      validate: () => reason.text.trim().isEmpty ? 'Nhập $label' : null,
      fields: (ctx, set) => [salesTextField(reason, label, maxLines: 3)],
      onSubmit: () => call(reason.text.trim()),
    ),
  );
}

Future<SalesOrder?> salesReject(BuildContext context, SalesOrder o) => _reasonAction(context, o,
    title: 'Từ chối đơn ${o.code}',
    submit: 'Từ chối',
    label: 'lý do từ chối',
    danger: true,
    call: (r) => _api.reject(o.id, {'reason': r, 'version': o.version}));

Future<SalesOrder?> salesPostpone(BuildContext context, SalesOrder o) => _reasonAction(context, o,
    title: 'Hoãn đơn ${o.code}',
    submit: 'Hoãn',
    label: 'lý do hoãn',
    call: (r) => _api.postpone(o.id, {'reason': r, 'version': o.version}));

Future<SalesOrder?> salesCancel(BuildContext context, SalesOrder o) => _reasonAction(context, o,
    title: 'Huỷ đơn ${o.code}',
    submit: 'Huỷ đơn',
    label: 'lý do huỷ',
    danger: true,
    call: (r) => _api.cancel(o.id, {'reason': r, 'version': o.version}));

Future<SalesOrder?> salesConfirm(BuildContext context, SalesOrder o, SalesMeta meta) {
  final vol = TextEditingController(text: o.volume != null ? fmtNum(o.volume).replaceAll('.', '') : '');
  final note = TextEditingController();
  int? stationId = o.stationId;
  final late = o.deadlineState == 'overdue';
  return SalesSheet.show(
    context,
    SalesSheet(
      title: 'Chốt khối lượng, gửi sản xuất',
      submitLabel: 'Chốt',
      validate: () {
        final v = parseVolume(vol.text);
        if (v == null || v < 0.5) return 'Nhập khối lượng chốt';
        if (late && note.text.trim().isEmpty) return 'Đã quá hạn chốt: nhập lý do';
        return null;
      },
      fields: (ctx, set) => [
        if (late)
          Padding(
            padding: EdgeInsets.only(bottom: 10.h),
            child: Text('Đã quá hạn chốt — cần lý do.', style: TextStyle(color: FxTokens.red, fontSize: 12.5.sp)),
          ),
        salesTextField(vol, 'Khối lượng chốt (m³)', keyboard: const TextInputType.numberWithOptions(decimal: true), formatters: _decimal),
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
        salesTextField(note, late ? 'Lý do chốt sau hạn' : 'Ghi chú', maxLines: 3),
      ],
      onSubmit: () => _api.confirm(o.id, {
        'confirmed_volume': parseVolume(vol.text),
        'station_id': stationId,
        if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
        'version': o.version,
      }),
    ),
  );
}

Future<SalesOrder?> salesDispatch(BuildContext context, SalesOrder o, SalesMeta meta) {
  final pumps = o.pumpVehicles.map((v) => v.id).toSet();
  final mixers = o.mixerVehicles.map((v) => v.id).toSet();
  Widget group(BuildContext ctx, String title, List<SalesVehicle> list, Set<int> sel, void Function(VoidCallback) set) {
    final t = FxTokens.of(ctx);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: t.h3),
        SizedBox(height: 6.h),
        if (list.isEmpty) Text('Không có xe', style: t.small),
        Wrap(
          spacing: 6.w,
          runSpacing: 6.h,
          children: list
              .map((v) => FilterChip(
                    label: Text(v.label.isEmpty ? '#${v.id}' : v.label),
                    selected: sel.contains(v.id),
                    onSelected: (on) => set(() => on ? sel.add(v.id) : sel.remove(v.id)),
                  ))
              .toList(),
        ),
        SizedBox(height: 12.h),
      ],
    );
  }

  final est = o.volume != null ? (o.volume! / meta.settings.mixerCapacityM3).ceil() : null;
  return SalesSheet.show(
    context,
    SalesSheet(
      title: 'Điều xe · ${o.code}',
      submitLabel: 'Lưu',
      fields: (ctx, set) => [
        if (est != null)
          Padding(
            padding: EdgeInsets.only(bottom: 10.h),
            child: Text('${fmtM3(o.volume)} ≈ $est chuyến xe trộn', style: FxTokens.of(ctx).small),
          ),
        if (o.pumpType != 'none') group(ctx, 'Xe bơm', meta.pumps, pumps, set),
        group(ctx, 'Xe trộn', meta.mixers, mixers, set),
      ],
      onSubmit: () => _api.setVehicles(o.id, {
        'pump_ids': pumps.toList(),
        'mixer_ids': mixers.toList(),
        'version': o.version,
      }),
    ),
  );
}

Future<SalesOrder?> salesComplete(BuildContext context, SalesOrder o) {
  final initial = o.actual?.m3 != null && o.actual!.m3 > 0 ? o.actual!.m3 : o.confirmedVolume;
  final vol = TextEditingController(text: initial == null ? '' : fmtNum(initial).replaceAll('.', ''));
  final note = TextEditingController();
  return SalesSheet.show(
    context,
    SalesSheet(
      title: 'Hoàn thành · ${o.code}',
      submitLabel: 'Hoàn thành',
      validate: () => parseVolume(vol.text) == null ? 'Nhập khối lượng thực tế' : null,
      fields: (ctx, set) => [
        if (o.actual != null && o.actual!.count > 0)
          Padding(
            padding: EdgeInsets.only(bottom: 10.h),
            child: Text('Trạm trộn ghi nhận ${o.actual!.count} chuyến · ${fmtM3(o.actual!.m3)}', style: FxTokens.of(ctx).small),
          ),
        salesTextField(vol, 'Khối lượng thực tế (m³)', keyboard: const TextInputType.numberWithOptions(decimal: true), formatters: _decimal),
        salesTextField(note, 'Ghi chú', maxLines: 3),
      ],
      onSubmit: () => _api.complete(o.id, {
        'actual_volume': parseVolume(vol.text),
        if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
      }),
    ),
  );
}

Future<SalesOrder?> salesChangeStation(BuildContext context, SalesOrder o, SalesMeta meta) {
  int? stationId = o.stationId;
  final note = TextEditingController(text: o.productionNote ?? '');
  return SalesSheet.show(
    context,
    SalesSheet(
      title: 'Trạm & ghi chú SX · ${o.code}',
      submitLabel: 'Lưu',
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
        salesTextField(note, 'Ghi chú sản xuất', maxLines: 3),
      ],
      onSubmit: () => _api.updateProduction(o.id, {
        'station_id': stationId,
        'production_note': note.text.trim().isEmpty ? null : note.text.trim(),
        'version': o.version,
      }),
    ),
  );
}

Future<SalesOrder?> salesQuick(BuildContext context, Future<SalesOrder> Function() call, String done) async {
  try {
    final o = await call();
    if (context.mounted) showSalesSnack(context, done);
    return o;
  } catch (e) {
    if (context.mounted) showSalesSnack(context, SalesService.errorText(e), error: true);
    return null;
  }
}
