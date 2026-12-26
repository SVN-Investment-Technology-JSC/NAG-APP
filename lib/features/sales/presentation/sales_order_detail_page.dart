import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_mixing.dart';
import 'package:nguyenanh/features/sales/presentation/sales_extra.dart';
import 'package:nguyenanh/features/sales/presentation/sales_order_form_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

class _Action {
  final String label;
  final IconData icon;
  final bool primary;
  final bool danger;
  final Future<SalesOrder?> Function() run;
  const _Action(this.label, this.icon, this.run, {this.primary = false, this.danger = false});
}

/// One order: steps, warnings, every field, the actions the user's role allows, plant trips and the log.
class SalesOrderDetailPage extends StatefulWidget {
  final int orderId;
  final SalesPerms perms;
  const SalesOrderDetailPage({super.key, required this.orderId, required this.perms});

  @override
  State<SalesOrderDetailPage> createState() => _SalesOrderDetailPageState();
}

class _SalesOrderDetailPageState extends State<SalesOrderDetailPage> {
  final _api = SalesService.instance;
  SalesOrder? _o;
  SalesMeta? _meta;
  String? _error;
  bool _changed = false;

  SalesPerms get p => widget.perms;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([_api.order(widget.orderId), _api.meta()]);
      if (!mounted) return;
      setState(() {
        _o = r[0] as SalesOrder;
        _meta = r[1] as SalesMeta;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = SalesService.errorText(e, 'Không tải được đơn'));
    }
  }

  Future<void> _do(Future<SalesOrder?> Function() fn) async {
    final r = await fn();
    if (!mounted) return;
    if (r != null) {
      setState(() {
        _o = r;
        _changed = true;
      });
    } else {
      _load(); // cancelled, failed or 409: show the current state
    }
  }

  List<_Action> _actions(SalesOrder o) {
    final st = o.status;
    final meta = _meta!;
    final late = o.deadlineState == 'overdue';
    final a = <_Action>[];
    if (p.approve && ['new', 'proposed', 'postponed'].contains(st)) {
      a.add(_Action('Duyệt giờ', Icons.check_circle_rounded, () => salesApprove(context, o), primary: st == 'proposed'));
    }
    if (p.approve && st == 'approved') a.add(_Action('Đổi giờ', Icons.update_rounded, () => salesApprove(context, o)));
    if (p.propose && ['new', 'proposed', 'approved', 'postponed'].contains(st)) {
      a.add(_Action(st == 'postponed' ? 'Đặt lại lịch' : 'Đề xuất giờ', Icons.schedule_send_rounded, () => salesPropose(context, o),
          primary: st == 'new' && !p.approve));
    }
    if (p.confirm && st == 'approved' && (!late || p.confirmLate)) {
      a.add(_Action('Chốt KL, gửi SX', Icons.task_alt_rounded, () => salesConfirm(context, o, meta), primary: true));
    }
    // Vận hành trạm (mở từ thông báo lệnh trộn)
    if (p.operateMixing && o.mixIssuedAt != null && ['confirmed', 'in_progress'].contains(st)) {
      if (o.mixReceivedAt == null) {
        a.add(_Action('Nhận lệnh trộn', Icons.how_to_reg_rounded, () => salesQuick(context, () => _api.mixReceive(o.id), 'Đã nhận lệnh'),
            primary: true));
      } else if (o.mixDoneAt == null) {
        a.add(_Action('Trộn xong', Icons.task_alt_rounded, () => salesQuick(context, () => _api.mixDone(o.id), 'Đã báo trộn xong')));
      }
    }
    // Sản xuất: lịch trộn, phát lệnh
    if (p.issue && ['confirmed', 'in_progress'].contains(st)) {
      if (o.mixIssuedAt == null || o.mixChanges.isNotEmpty) {
        a.add(_Action(o.mixIssuedAt == null ? 'Phát lệnh trộn' : 'Phát lại lệnh trộn', Icons.send_rounded, () => salesMixIssue(context, o),
            primary: true));
      }
      a.add(_Action('Lịch trộn', Icons.schedule_rounded, () => salesMixPlan(context, o, meta)));
    }
    // QLCL
    if (p.qc && ['new', 'proposed', 'approved', 'confirmed', 'in_progress'].contains(st)) {
      final f = sheetFields(o, p, meta).firstWhere((x) => x.field == 'qc_note');
      a.add(_Action('Ghi chú cấp phối', Icons.science_outlined, () => salesEditCell(context, o, f, meta)));
    }
    if (p.operate && ['confirmed', 'in_progress'].contains(st) && o.productionAckAt == null && !p.issue) {
      a.add(_Action('SX tiếp nhận', Icons.how_to_reg_rounded, () => salesQuick(context, () => _api.ack(o.id), 'Đã tiếp nhận'), primary: true));
    }
    if (p.operate && st == 'confirmed') {
      a.add(_Action('Bắt đầu đổ', Icons.play_circle_rounded, () => salesQuick(context, () => _api.start(o.id), 'Đã bắt đầu')));
    }
    if (p.operate && ['confirmed', 'in_progress'].contains(st)) {
      a.add(_Action('Hoàn thành', Icons.flag_rounded, () => salesComplete(context, o), primary: st == 'in_progress'));
    }
    if (p.dispatch && ['new', 'proposed', 'approved', 'confirmed', 'in_progress'].contains(st)) {
      a.add(_Action('Điều xe', Icons.local_shipping_rounded, () => salesDispatch(context, o, meta)));
    }
    if (p.operate && ['approved', 'confirmed', 'in_progress'].contains(st)) {
      a.add(_Action('Trạm / ghi chú SX', Icons.factory_rounded, () => salesChangeStation(context, o, meta)));
    }
    if ((p.update && ['new', 'proposed', 'approved'].contains(st)) || (p.editConfirmed && ['confirmed', 'in_progress'].contains(st))) {
      a.add(_Action('Sửa', Icons.edit_rounded, () async {
        final r = await Navigator.of(context).push<SalesOrder>(
            MaterialPageRoute(builder: (_) => SalesOrderFormPage(perms: p, order: o)));
        return r;
      }));
    }
    if (p.approve && ['new', 'proposed'].contains(st)) {
      a.add(_Action('Từ chối', Icons.block_rounded, () => salesReject(context, o), danger: true));
    }
    if (p.cancel && (['new', 'proposed', 'approved'].contains(st) || (p.editConfirmed && st == 'confirmed'))) {
      a.add(_Action('Hoãn', Icons.pause_circle_rounded, () => salesPostpone(context, o)));
    }
    if (p.cancel && (['new', 'proposed', 'approved', 'postponed'].contains(st) || (p.editConfirmed && ['confirmed', 'in_progress'].contains(st)))) {
      a.add(_Action('Huỷ đơn', Icons.cancel_rounded, () => salesCancel(context, o), danger: true));
    }
    return a;
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final o = _o;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: t.bg,
        appBar: AppBar(
          backgroundColor: t.bg,
          surfaceTintColor: Colors.transparent,
          title: Text(o?.code ?? 'Đơn hàng', style: t.h2),
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded), tooltip: 'Tải lại')],
        ),
        body: o == null
            ? (_error != null ? FxEmpty(icon: Icons.error_outline_rounded, title: _error!) : const FxLoadingView())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: EdgeInsets.fromLTRB(14.w, 4.h, 14.w, 110.h),
                  children: _body(o, t),
                ),
              ),
        bottomNavigationBar: o == null || _meta == null ? null : _actionBar(o, t),
      ),
    );
  }

  Widget? _actionBar(SalesOrder o, FxTokens t) {
    final acts = _actions(o);
    if (acts.isEmpty) return null;
    final main = acts.where((a) => a.primary).take(1).toList();
    final first = main.isNotEmpty ? main.first : acts.first;
    final rest = acts.where((a) => a != first).toList();
    return Container(
      decoration: BoxDecoration(color: t.card, border: Border(top: BorderSide(color: t.border))),
      padding: EdgeInsets.fromLTRB(14.w, 10.h, 14.w, 10.h),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: first.danger ? FilledButton.styleFrom(backgroundColor: FxTokens.red) : null,
                onPressed: () => _do(first.run),
                icon: Icon(first.icon, size: 18),
                label: Text(first.label, overflow: TextOverflow.ellipsis),
              ),
            ),
            if (rest.isNotEmpty) ...[
              SizedBox(width: 10.w),
              OutlinedButton.icon(
                onPressed: () => _moreSheet(rest),
                icon: const Icon(Icons.more_horiz_rounded, size: 18),
                label: const Text('Thao tác'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _moreSheet(List<_Action> acts) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: EdgeInsets.only(bottom: 12.h),
        children: acts
            .map((a) => ListTile(
                  leading: Icon(a.icon, color: a.danger ? FxTokens.red : null),
                  title: Text(a.label, style: TextStyle(color: a.danger ? FxTokens.red : null)),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _do(a.run);
                  },
                ))
            .toList(),
      ),
    );
  }

  List<Widget> _body(SalesOrder o, FxTokens t) {
    final steps = ['new', 'proposed', 'approved', 'confirmed', 'in_progress', 'completed'];
    final stepIdx = steps.indexOf(o.status);
    return [
      FxCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(spacing: 6.w, runSpacing: 6.h, children: [
              SalesStatusPill(o.status),
              DeadlinePill(o),
              if (['confirmed', 'in_progress'].contains(o.status) && o.productionAckAt == null)
                const FxPill(label: 'SX chưa nhận', tone: FxTokens.amber, icon: Icons.notifications_active_rounded),
            ]),
            SizedBox(height: 10.h),
            Text(o.customerName, style: t.h1.copyWith(fontSize: 18.sp)),
            SizedBox(height: 2.h),
            Text('${timeOf(o)} · ${dayLabel(o.pourDate)}', style: t.body.copyWith(fontWeight: FontWeight.w600)),
            if (stepIdx >= 0) ...[
              SizedBox(height: 12.h),
              Row(
                children: List.generate(steps.length, (i) {
                  final done = i <= stepIdx;
                  return Expanded(
                    child: Container(
                      height: 4.h,
                      margin: EdgeInsets.only(right: i == steps.length - 1 ? 0 : 3.w),
                      decoration: BoxDecoration(
                        color: done ? (kSalesStatusColor[o.status] ?? FxTokens.blue) : t.track,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                }),
              ),
            ],
            if (o.statusReason != null) ...[
              SizedBox(height: 10.h),
              Text('Lý do: ${o.statusReason}', style: t.small),
            ],
          ],
        ),
      ),
      ...o.warnings.map((w) => FxBanner(text: w, tone: FxTokens.amber, icon: Icons.warning_amber_rounded)),
      FxCard(
        child: Column(children: [
          SalesInfoRow('Khách hàng', o.customerName),
          SalesInfoRow('SĐT', o.customerPhone,
              child: o.customerPhone == null ? null : _link(t, o.customerPhone!, () => launchUrl(Uri.parse('tel:${o.customerPhone}')))),
          SalesInfoRow('Công trình', o.siteName),
          if (o.siteAddress != null)
            SalesInfoRow('Địa chỉ', o.siteAddress,
                child: _link(t, o.siteAddress!, () {
                  final q = o.siteLat != null && o.siteLng != null ? '${o.siteLat},${o.siteLng}' : o.siteAddress!;
                  launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(q)}'),
                      mode: LaunchMode.externalApplication);
                })),
          if (o.siteContactName != null || o.siteContactPhone != null)
            SalesInfoRow('Người nhận', [o.siteContactName, o.siteContactPhone].whereType<String>().join(' · '),
                child: o.siteContactPhone == null
                    ? null
                    : _link(t, [o.siteContactName, o.siteContactPhone].whereType<String>().join(' · '),
                        () => launchUrl(Uri.parse('tel:${o.siteContactPhone}')))),
          SalesInfoRow('Kênh nhận', kChannelLabel[o.channel] ?? o.channel),
        ]),
      ),
      FxCard(
        child: Column(children: [
          SalesInfoRow('Ngày đổ', dayLabel(o.pourDate)),
          SalesInfoRow('Giờ đề xuất', o.proposedTime),
          SalesInfoRow('Giờ duyệt', o.approvedTime),
          if (o.confirmDeadline != null) SalesInfoRow('Hạn chốt KL', fmtDateTime(o.confirmDeadline)),
          SalesInfoRow('Mác', [[o.grade, o.strengthAge].whereType<String>().join(' '), if (o.slump != null) 'sụt ${o.slump}'].join(' · ')),
          SalesInfoRow('Hạng mục', o.pourItem),
          SalesInfoRow('KL dự kiến', fmtM3(o.estVolume)),
          SalesInfoRow('KL chốt', fmtM3(o.confirmedVolume)),
          if (o.actualVolume != null || (o.actual?.m3 ?? 0) > 0)
            SalesInfoRow('KL chốt cuối', o.actualVolume != null ? fmtM3(o.actualVolume) : 'Đã trộn ${fmtM3(o.actual!.m3)}'),
          if (o.estTrips != null) SalesInfoRow('Số chuyến', '≈ ${o.estTrips}'),
          SalesInfoRow('Bơm', '${o.pumpLabel}${o.pumpLengthM != null ? ' · ${fmtNum(o.pumpLengthM)} m' : ''}'),
          if (o.castingSample) const SalesInfoRow('Đúc mẫu', 'Có'),
          SalesInfoRow('Trạm trộn', o.stationName),
          SalesInfoRow('Xe bơm', o.pumpVehicles.map((v) => v.label).join(', ')),
          SalesInfoRow('Xe trộn', o.mixerVehicles.map((v) => v.label).join(', ')),
        ]),
      ),
      FxCard(
        child: Column(children: [
          SalesInfoRow('NV kinh doanh', o.salesUserName),
          SalesInfoRow('NV thị trường', o.marketUserName),
          SalesInfoRow('Người nhận lịch', o.createdByName),
          if (o.approvedByName != null) SalesInfoRow('Duyệt giờ', '${o.approvedByName} · ${fmtDateTime(o.approvedAt)}'),
          if (o.confirmedByName != null) SalesInfoRow('Chốt KL', '${o.confirmedByName} · ${fmtDateTime(o.confirmedAt)}'),
          if (o.productionAckAt != null) SalesInfoRow('SX tiếp nhận', '${o.productionAckByName ?? ''} · ${fmtDateTime(o.productionAckAt)}'),
          if (o.contractor != null) SalesInfoRow('Thầu', o.contractor),
          if (o.ward != null) SalesInfoRow('Xã phường', o.ward),
          if (o.unitPrice != null) SalesInfoRow('Đơn giá', '${NumberFormat('#,##0', 'vi_VN').format(o.unitPrice)} đ/m³'),
          if (o.note != null) SalesInfoRow('Ghi chú', o.note),
          if (o.productionNote != null) SalesInfoRow('Ghi chú SX', o.productionNote),
          if (o.qcNote != null)
            SalesInfoRow('Ghi chú cấp phối', o.qcNote,
                child: Text(o.qcNote!, style: t.body.copyWith(color: FxTokens.red, fontWeight: FontWeight.w700))),
          if (o.mixIssuedAt != null)
            SalesInfoRow(
              'Lệnh trộn',
              [
                o.stationName,
                if (o.mixTime != null) 'trộn ${timeText(o.mixTime)}',
                '${o.mixIssuedByName ?? ''} phát ${fmtDateTime(o.mixIssuedAt)}',
                o.mixReceivedAt != null ? '${o.mixReceivedByName ?? 'trạm'} nhận ${fmtDateTime(o.mixReceivedAt)}' : 'trạm chưa nhận',
                if (o.mixDoneAt != null) 'trộn xong ${fmtDateTime(o.mixDoneAt)}',
              ].whereType<String>().join(' · '),
            ),
          if (o.mixChanges.isNotEmpty)
            SalesInfoRow('Đổi sau phát lệnh', o.mixChanges.join('; '),
                child: Text(o.mixChanges.join('; '), style: t.body.copyWith(color: FxTokens.red))),
        ]),
      ),
      if (['approved', 'confirmed', 'in_progress', 'completed'].contains(o.status) &&
          o.mixerVehicles.length + o.pumpVehicles.length > 0)
        OrderLinksCard(orderId: o.id, version: o.version),
      if (o.actual != null && o.actual!.trips.isNotEmpty) _tripsCard(o.actual!, t),
      if (o.logs.isNotEmpty) _logCard(o, t),
    ];
  }

  Widget _link(FxTokens t, String text, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Text(text, style: t.body.copyWith(color: FxTokens.blue, fontWeight: FontWeight.w600)),
      );

  Widget _tripsCard(OrderActual a, FxTokens t) => FxCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Phiếu trộn (${a.count} chuyến · ${fmtM3(a.m3)})', style: t.h3),
            SizedBox(height: 8.h),
            ...a.trips.map((tr) => Padding(
                  padding: EdgeInsets.symmetric(vertical: 4.h),
                  child: Row(children: [
                    Expanded(
                      child: Text('${tr.truckPlate ?? '—'}${tr.driverName != null ? ' · ${tr.driverName}' : ''}',
                          style: t.body, overflow: TextOverflow.ellipsis),
                    ),
                    Text(fmtM3(tr.m3), style: t.body.copyWith(fontWeight: FontWeight.w700)),
                  ]),
                )),
          ],
        ),
      );

  String _val(dynamic v) {
    if (v == null || v.toString().isEmpty) return '—';
    final s = v.toString();
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return ddmmyyyy(s);
    return s;
  }

  Widget _logCard(SalesOrder o, FxTokens t) => FxCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Nhật ký', style: t.h3),
            SizedBox(height: 8.h),
            ...o.logs.map((l) {
              final statusText = l.toStatus != null && l.toStatus != l.fromStatus ? kSalesStatusLabel[l.toStatus] : null;
              final action = kActionLabel[l.action] ?? l.action;
              return Padding(
                padding: EdgeInsets.only(bottom: 10.h),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: EdgeInsets.only(top: 5.h, right: 10.w),
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: kSalesStatusColor[l.toStatus] ?? FxTokens.slate, shape: BoxShape.circle),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(TextSpan(children: [
                            TextSpan(text: action, style: const TextStyle(fontWeight: FontWeight.w700)),
                            if (statusText != null && statusText != action) TextSpan(text: ' → $statusText'),
                          ]), style: t.body),
                          Text('${l.userName ?? ''} · ${fmtDateTime(l.createdAt)}', style: t.tiny),
                          ...l.changes.map((c) => Text('${c.label}: ${_val(c.from)} → ${_val(c.to)}', style: t.small)),
                          if (l.reason != null) Text(l.reason!, style: t.small.copyWith(fontStyle: FontStyle.italic)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      );
}
