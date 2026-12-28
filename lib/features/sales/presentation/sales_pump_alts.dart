import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

// ───────────── màu bơm ─────────────

const kPumpPresets = ['#FFFF00', '#00FF00', '#00FFFF', '#E69138', '#FF00FF', '#674EA7', '#FF0000', '#3C78D8', '#999999'];

/// Bảng màu như ô tô màu của Excel / Google Sheets: chạm là chọn.
const kPumpPalette = [
  ['#FF0000', '#FF9900', '#FFFF00', '#00FF00', '#00FFFF', '#4A86E8', '#0000FF', '#9900FF', '#FF00FF', '#999999'],
  ['#F4CCCC', '#FCE5CD', '#FFF2CC', '#D9EAD3', '#D0E0E3', '#C9DAF8', '#CFE2F3', '#D9D2E9', '#EAD1DC', '#EFEFEF'],
  ['#E06666', '#F6B26B', '#FFD966', '#93C47D', '#76A5AF', '#6D9EEB', '#6FA8DC', '#8E7CC3', '#C27BA0', '#B7B7B7'],
  ['#CC0000', '#E69138', '#F1C232', '#6AA84F', '#45818E', '#3C78D8', '#3D85C6', '#674EA7', '#A64D79', '#666666'],
  ['#990000', '#B45F06', '#BF9000', '#38761D', '#134F5C', '#1155CC', '#0B5394', '#351C75', '#741B47', '#434343'],
];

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
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _ColorSheet(name: name, initial: widget.colors[name]),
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

String _hexOf(Color c) =>
    '#${(c.r * 255).round().toRadixString(16).padLeft(2, '0')}${(c.g * 255).round().toRadixString(16).padLeft(2, '0')}${(c.b * 255).round().toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();

/// Free colour choice: hue / saturation / brightness sliders, a hex code, quick presets. Pops the hex, '' = no colour.
class _ColorSheet extends StatefulWidget {
  final String name;
  final String? initial;
  const _ColorSheet({required this.name, this.initial});
  @override
  State<_ColorSheet> createState() => _ColorSheetState();
}

class _ColorSheetState extends State<_ColorSheet> {
  late HSVColor _hsv = HSVColor.fromColor(hexColor(widget.initial) ?? const Color(0xFFFFFF00));
  bool _more = false;

  void _set(HSVColor v) => setState(() => _hsv = v);

  Widget _slider(String label, double value, double max, List<Color> track, ValueChanged<double> onChanged) {
    final t = FxTokens.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: 6.h),
      child: Row(
        children: [
          SizedBox(
            width: 56.w,
            child: Text(label, style: t.small),
          ),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  height: 12.h,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6.r),
                    gradient: LinearGradient(colors: track),
                  ),
                ),
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 0,
                    activeTrackColor: Colors.transparent,
                    inactiveTrackColor: Colors.transparent,
                    thumbColor: Colors.white,
                  ),
                  child: Slider(value: value, max: max, onChanged: onChanged),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final c = _hsv.toColor();
    final current = _hexOf(c);
    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('Màu cho ', style: t.body),
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
                  decoration: BoxDecoration(
                    color: c,
                    borderRadius: BorderRadius.circular(8.r),
                    border: Border.all(color: t.border),
                  ),
                  child: Text(
                    widget.name,
                    style: t.h3.copyWith(color: c.computeLuminance() > 0.45 ? const Color(0xFF111827) : Colors.white),
                  ),
                ),
              ],
            ),
            SizedBox(height: 12.h),
            // chạm một ô màu là chọn luôn
            for (final row in kPumpPalette)
              Padding(
                padding: EdgeInsets.only(bottom: 6.h),
                child: Row(
                  children: [
                    for (final hex in row)
                      Expanded(
                        child: GestureDetector(
                          onTap: () => Navigator.of(context).pop(hex),
                          child: Container(
                            height: 30.h,
                            margin: EdgeInsets.symmetric(horizontal: 2.w),
                            decoration: BoxDecoration(
                              color: hexColor(hex),
                              borderRadius: BorderRadius.circular(6.r),
                              border: Border.all(color: hex == current ? t.text : t.border, width: hex == current ? 2.5 : 1),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            SizedBox(height: 4.h),
            if (!_more)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _more = true),
                  icon: const Icon(Icons.tune_rounded, size: 18),
                  label: const Text('Màu khác'),
                ),
              )
            else ...[
              _slider('Màu', _hsv.hue, 360, [
                for (var h = 0; h <= 360; h += 60) HSVColor.fromAHSV(1, h.toDouble(), 1, 1).toColor(),
              ], (v) => _set(_hsv.withHue(v))),
              _slider('Đậm', _hsv.saturation, 1, [
                _hsv.withSaturation(0).toColor(),
                _hsv.withSaturation(1).toColor(),
              ], (v) => _set(_hsv.withSaturation(v))),
              _slider('Sáng', _hsv.value, 1, [Colors.black, _hsv.withValue(1).toColor()], (v) => _set(_hsv.withValue(v))),
            ],
            SizedBox(height: 8.h),
            Row(
              children: [
                TextButton(onPressed: () => Navigator.of(context).pop(''), child: const Text('Bỏ màu')),
                const Spacer(),
                if (_more) FilledButton(onPressed: () => Navigator.of(context).pop(current), child: const Text('Chọn')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
