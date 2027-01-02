import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/presentation/sales_pump_alts.dart';

const _blue = Color(0xFF0B5394);
const _red = Color(0xFFCC0000);
const _gray = Color(0xFF666666);
const _paleRed = Color(0xFFF4CCCC);
const _paleBlue = Color(0xFFCFE2F3);
const _alert = Color(0xFFFF0000); // đã đặt lịch, chưa chốt KL
const _line = Color(0xFFB7B7B7);
final _money = NumberFormat('#,##0', 'vi_VN');
const double _rowH = 46;

/// "07:30" → "7h30", "07:00" → "7h" (như lịch giấy).
String _time(String? hhmm) {
  if (hhmm == null || hhmm.isEmpty) return '';
  final p = hhmm.split(':');
  final h = int.tryParse(p[0]) ?? 0;
  final m = p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0;
  return m == 0 ? '${h}h' : '${h}h${m.toString().padLeft(2, '0')}';
}

const double _headH = 36;

class _Col {
  final String title;
  final double w;
  final Color head;
  final bool hidden;
  final bool own; // ẩn, có nút bật / tắt riêng (KL chốt cuối)
  final bool pale;
  final TextAlign align;
  final String Function(SalesOrder o, int? index) text;
  final Color? Function(SalesOrder o)? tone;
  final ({Color bg, Color fg})? Function(SalesOrder o)? fill;
  const _Col(
    this.title,
    this.w,
    this.text, {
    this.head = _blue,
    this.hidden = false,
    this.own = false,
    this.pale = false,
    this.align = TextAlign.left,
    this.tone,
    this.fill,
  });
}

/// "Lịch đổ bê tông" theo file mẫu của chủ đầu tư: TT, giờ, khách hàng đứng yên; các cột còn lại kéo ngang.
/// Đơn đã đặt lịch (duyệt giờ) → dòng TỔNG → đơn chờ duyệt giờ → (hoãn / huỷ). Chạm một dòng để sửa / mở đơn.
class SalesSheetTable extends StatelessWidget {
  final DaySheet sheet;
  final bool showHidden;
  final bool showFinal;
  final bool showClosed;
  final bool canSeePrice;
  final Map<String, String> pumpColors;
  final ValueChanged<SalesOrder> onTap;
  const SalesSheetTable({
    super.key,
    required this.sheet,
    required this.onTap,
    this.showHidden = false,
    this.showFinal = false,
    this.showClosed = false,
    this.canSeePrice = false,
    this.pumpColors = const {},
  });

  static String _num(double? v) => v == null ? '' : NumberFormat('#,##0.##', 'vi_VN').format(v);

  List<_Col> get _left => [
    _Col('TT', 32, (o, i) => i == null ? '' : '$i', align: TextAlign.center),
    _Col(
      'Giờ',
      50,
      (o, i) => ['new', 'proposed'].contains(o.status) && o.proposedAlts.isNotEmpty
          ? '${_time(o.pourTime)}\n/${altsLabel(o.proposedAlts, o.pourDate)}'
          : _time(o.pourTime),
      align: TextAlign.center,
      fill: (o) => o.status == 'approved' ? (bg: _alert, fg: Colors.black) : null,
    ),
    _Col('Khách hàng', 132, (o, i) => o.customerName),
  ];

  List<_Col> get _right {
    final all = <_Col>[
      _Col('Mã đơn', 96, (o, i) => o.code, head: _red, hidden: true, pale: true),
      _Col('Bơm', 70, (o, i) => pumpCellText(o), align: TextAlign.center, fill: (o) => pumpTone(pumpColors, pumpCellText(o))),
      _Col('Mã KH', 64, (o, i) => o.customerCode, head: _red, hidden: true, pale: true),
      _Col('Thầu', 90, (o, i) => o.contractor ?? '', head: _red, hidden: true, pale: true),
      _Col('Xã phường', 90, (o, i) => o.ward ?? '', head: _red, hidden: true, pale: true),
      _Col('Địa điểm công trình', 150, (o, i) => o.siteName ?? ''),
      _Col('SĐT', 96, (o, i) => o.siteContactPhone ?? o.customerPhone ?? '', head: _red, hidden: true, pale: true),
      _Col('Mác', 54, (o, i) => o.grade, align: TextAlign.center),
      _Col('R', 40, (o, i) => o.strengthAge ?? '', align: TextAlign.center),
      _Col('Sụt', 50, (o, i) => o.slump ?? '', align: TextAlign.center),
      _Col('K lượng', 58, (o, i) => _num(o.volume), align: TextAlign.center),
      _Col('KL chốt cuối', 64, (o, i) => _num(o.actualVolume), hidden: true, own: true, align: TextAlign.center),
      if (canSeePrice)
        _Col(
          'Đơn giá',
          84,
          (o, i) => o.unitPrice == null ? '' : _money.format(o.unitPrice),
          head: _red,
          hidden: true,
          pale: true,
          align: TextAlign.right,
        ),
      _Col('TT', 100, (o, i) => o.marketUserName ?? ''),
      _Col('Cấu kiện', 80, (o, i) => o.pourItem ?? ''),
      _Col('Ghi chú', 140, (o, i) => o.note ?? ''),
      _Col('Cấp phối', 130, (o, i) => o.qcNote ?? '', head: _red, tone: (o) => o.qcNote == null ? null : _red),
      _Col('TIẾN ĐỘ', 60, (o, i) => (o.actual?.count ?? 0) > 0 ? _num(o.actual!.m3) : '', align: TextAlign.center),
      _Col('XE', 150, (o, i) => o.trucks),
      _Col('ĐÚC MẪU', 60, (o, i) => o.castingSample ? 'CÓ' : 'KHÔNG', head: _gray, align: TextAlign.center),
      _Col('Lệnh trộn', 96, (o, i) => mixStateLabel(o)),
    ];
    return all.where((c) => !c.hidden || (c.own ? showFinal : showHidden)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final booked = sheet.booked;
    final rows = <(SalesOrder?, int?, bool)>[
      for (var i = 0; i < booked.length; i++) (booked[i], i + 1, false),
      (null, null, false), // TỔNG
      for (final o in sheet.waiting) (o, null, false),
      if (showClosed)
        for (final o in sheet.closed) (o, null, true),
    ];
    final left = _left;
    final right = _right;
    final leftW = left.fold<double>(0, (s, c) => s + c.w);
    final volIdx = right.indexWhere((c) => c.title == 'K lượng');

    Widget head(_Col c) => Container(
      width: c.w,
      height: _headH,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(
        color: c.head,
        border: Border.all(color: _line, width: 0.5),
      ),
      child: Text(
        c.title,
        textAlign: TextAlign.center,
        maxLines: 2,
        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );

    Widget cell(_Col c, SalesOrder o, int? index, bool muted) {
      final tone = c.tone?.call(o);
      final fill = c.fill?.call(o);
      return Container(
        width: c.w,
        height: _rowH,
        alignment: c.align == TextAlign.center
            ? Alignment.center
            : c.align == TextAlign.right
            ? Alignment.centerRight
            : Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: fill?.bg ?? (c.pale ? _paleRed.withValues(alpha: 0.6) : t.card),
          border: Border.all(color: _line, width: 0.5),
        ),
        child: Text(
          c.text(o, index),
          textAlign: c.align,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            height: 1.25,
            color: fill?.fg ?? tone ?? t.text,
            fontWeight: tone != null ? FontWeight.w700 : FontWeight.w400,
            decoration: muted && c.title == 'Khách hàng' ? TextDecoration.lineThrough : null,
          ),
        ),
      );
    }

    Widget total(List<_Col> cols, {required bool isLeft}) => Row(
      children: [
        for (var i = 0; i < cols.length; i++)
          Container(
            width: cols[i].w,
            height: _rowH * 0.75,
            alignment: isLeft && i == cols.length - 1 ? Alignment.centerLeft : Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: _paleBlue,
              border: Border.all(color: _line, width: 0.5),
            ),
            child: Text(
              isLeft
                  ? (i == cols.length - 1 ? 'TỔNG' : '')
                  : i == volIdx
                  ? _num(sheet.bookedM3)
                  : (cols[i].title == 'TIẾN ĐỘ' && sheet.mixedM3 > 0 ? _num(sheet.mixedM3) : ''),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: _blue),
            ),
          ),
      ],
    );

    Widget line(List<_Col> cols, (SalesOrder?, int?, bool) r, {required bool isLeft}) {
      final o = r.$1;
      if (o == null) return total(cols, isLeft: isLeft);
      return Opacity(
        opacity: r.$3 ? 0.5 : 1,
        child: InkWell(
          onTap: () => onTap(o),
          child: Row(children: [for (final c in cols) cell(c, o, r.$2, r.$3)]),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: leftW,
          child: Column(
            children: [
              Row(children: left.map(head).toList()),
              for (final r in rows) line(left, r, isLeft: true),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: right.map(head).toList()),
                for (final r in rows) line(right, r, isLeft: false),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Lệnh trộn status text of a row (same wording as the web sheet).
String mixStateLabel(SalesOrder o) {
  if (o.status == 'completed') return 'Hoàn thành';
  if (!['confirmed', 'in_progress'].contains(o.status)) return '';
  if (o.mixIssuedAt == null) return 'Chưa phát lệnh';
  if (o.mixChanges.isNotEmpty) return 'Đổi sau phát lệnh';
  if (o.mixDoneAt != null) return 'Trộn xong';
  return '${o.stationName ?? 'Trạm'} · chờ trộn';
}

/// Full screen (landscape) view of the sheet; rows stay tappable.
class SalesSheetFullPage extends StatefulWidget {
  final String title;
  final Future<DaySheet> Function() load;
  final Future<void> Function(SalesOrder o) onTap;
  final bool showHidden;
  final bool showFinal;
  final bool showClosed;
  final bool canSeePrice;
  final Map<String, String> pumpColors;
  const SalesSheetFullPage({
    super.key,
    required this.title,
    required this.load,
    required this.onTap,
    this.showHidden = false,
    this.showFinal = false,
    this.showClosed = false,
    this.canSeePrice = false,
    this.pumpColors = const {},
  });

  @override
  State<SalesSheetFullPage> createState() => _SalesSheetFullPageState();
}

class _SalesSheetFullPageState extends State<SalesSheetFullPage> {
  DaySheet? _sheet;
  late bool _hidden = widget.showHidden;
  late bool _final = widget.showFinal;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _reload();
  }

  @override
  void dispose() {
    // back to the app's own orientation: portrait on iPhone, free on Android
    SystemChrome.setPreferredOrientations(
        defaultTargetPlatform == TargetPlatform.iOS ? [DeviceOrientation.portraitUp] : DeviceOrientation.values);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final s = await widget.load();
      if (mounted) setState(() => _sheet = s);
    } catch (_) {
      /* keep the last one */
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final s = _sheet;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        toolbarHeight: 44,
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(widget.title, style: t.h3),
        actions: [
          TextButton.icon(
            onPressed: () => setState(() => _final = !_final),
            icon: Icon(_final ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded, size: 18),
            label: const Text('KL chốt'),
          ),
          TextButton.icon(
            onPressed: () => setState(() => _hidden = !_hidden),
            icon: Icon(_hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 18),
            label: const Text('Cột ẩn'),
          ),
          IconButton(tooltip: 'Thoát', icon: const Icon(Icons.fullscreen_exit_rounded), onPressed: () => Navigator.of(context).pop()),
        ],
      ),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
                children: [
                  SalesSheetTable(
                    sheet: s,
                    showHidden: _hidden,
                    showFinal: _final,
                    showClosed: widget.showClosed,
                    canSeePrice: widget.canSeePrice,
                    pumpColors: widget.pumpColors,
                    onTap: (o) async {
                      await widget.onTap(o);
                      await _reload();
                    },
                  ),
                ],
              ),
            ),
    );
  }
}
