import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

// ───────────── màu bơm ─────────────

const kPumpPresets = ['#FFFF00', '#00FF00', '#00FFFF', '#E69138', '#FF00FF', '#674EA7', '#FF0000', '#3C78D8', '#999999'];

Color? hexColor(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(int.parse('FF${hex.substring(1)}', radix: 16));
}

/// What the "Bơm" cell shows: the assigned pump (B1, TH…) when the choice is generic ("Bơm cần"), else the choice.
String pumpCellText(SalesOrder o) {
  final names = o.pumpVehicles.map((v) => v.name ?? v.plate ?? '').where((x) => x.isNotEmpty).toList();
  if (names.isNotEmpty && RegExp(r'^bơm (cần|tĩnh|dài|ống)$', caseSensitive: false).hasMatch(o.pumpLabel)) {
    return names.join(', ');
  }
  return o.pumpLabel;
}

/// Background + readable text colour for a pump name; null = no colour set.
({Color bg, Color fg})? pumpTone(Map<String, String> colors, String name) {
  final c = hexColor(colors[name] ?? colors[name.split(',').first.trim()]);
  if (c == null) return null;
  return (bg: c, fg: c.computeLuminance() > 0.45 ? const Color(0xFF111827) : Colors.white);
}

/// Settings: one row per pump name, tap to pick a colour (edits [colors] in place).
class PumpColorsField extends StatefulWidget {
  final List<String> names;
  final Map<String, String> colors;
  const PumpColorsField({super.key, required this.names, required this.colors});
  @override
  State<PumpColorsField> createState() => _PumpColorsFieldState();
}

class _PumpColorsFieldState extends State<PumpColorsField> {
  Future<void> _pick(String name) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
          child: Wrap(
            spacing: 12.w,
            runSpacing: 12.h,
            children: [
              for (final hex in kPumpPresets)
                InkWell(
                  onTap: () => Navigator.of(ctx).pop(hex),
                  child: CircleAvatar(radius: 20.r, backgroundColor: hexColor(hex)),
                ),
              InkWell(
                onTap: () => Navigator.of(ctx).pop(''),
                child: CircleAvatar(radius: 20.r, child: const Icon(Icons.block_rounded)),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null) return;
    setState(() => picked.isEmpty ? widget.colors.remove(name) : widget.colors[name] = picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Màu bơm', style: t.small),
        SizedBox(height: 6.h),
        Wrap(
          spacing: 8.w,
          runSpacing: 8.h,
          children: [
            for (final n in widget.names)
              InkWell(
                onTap: () => _pick(n),
                child: Container(
                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                  decoration: BoxDecoration(
                    color: hexColor(widget.colors[n]) ?? t.cardAlt,
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(color: t.border),
                  ),
                  child: Text(n, style: t.body.copyWith(color: pumpTone(widget.colors, n)?.fg)),
                ),
              ),
          ],
        ),
        SizedBox(height: 12.h),
      ],
    );
  }
}

// ───────────── nhiều lựa chọn giờ / ngày ─────────────

/// "9h · 29/12 7h": the other options, the main day's ones without the date.
String altsLabel(List<({String date, String time})> alts, String mainDate) => alts
    .map((x) {
      final hm = x.time.split(':');
      final h = int.tryParse(hm.first) ?? 0;
      final m = hm.length > 1 ? int.tryParse(hm[1]) ?? 0 : 0;
      final t = m == 0 ? '${h}h' : '${h}h${m.toString().padLeft(2, '0')}';
      return x.date == mainDate ? t : '${ddmm(x.date)} $t';
    })
    .join(' · ');

/// "Hoặc <ngày> <giờ>" rows + "Thêm giờ / ngày khác" (edits [slots] in place, at most 6).
class AltSlotsField extends StatefulWidget {
  final List<({String date, String time})> slots;
  final DateTime Function() mainDate;
  const AltSlotsField({super.key, required this.slots, required this.mainDate});
  @override
  State<AltSlotsField> createState() => _AltSlotsFieldState();
}

class _AltSlotsFieldState extends State<AltSlotsField> {
  Future<void> _add() async {
    final d = await pickSalesDate(context, widget.mainDate());
    if (d == null || !mounted) return;
    final tm = await pickSalesTime(context, null);
    if (tm == null) return;
    final time = '${tm.hour.toString().padLeft(2, '0')}:${tm.minute.toString().padLeft(2, '0')}';
    final slot = (date: ymd(d), time: time);
    if (widget.slots.any((x) => x.date == slot.date && x.time == slot.time)) return;
    setState(() {
      widget.slots.add(slot);
      widget.slots.sort((a, b) => '${a.date} ${a.time}'.compareTo('${b.date} ${b.time}'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in widget.slots)
            Row(
              children: [
                Text('Hoặc  ', style: t.small),
                Expanded(child: Text('${dayLabel(s.date)} · ${s.time}', style: t.body)),
                IconButton(
                  tooltip: 'Bỏ lựa chọn',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () => setState(() => widget.slots.remove(s)),
                ),
              ],
            ),
          if (widget.slots.length < 6)
            TextButton.icon(onPressed: _add, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Thêm giờ / ngày khác')),
        ],
      ),
    );
  }
}

List<Map<String, String>> altsJson(List<({String date, String time})> slots) => slots.map((x) => {'date': x.date, 'time': x.time}).toList();
