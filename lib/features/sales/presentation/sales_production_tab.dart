import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/data/sales_signals.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_mixing.dart';
import 'package:nguyenanh/features/sales/presentation/sales_order_detail_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

/// "Lịch sản xuất": one day, grouped by mixing station; production acks, starts, completes and moves orders.
class SalesProductionTab extends StatefulWidget {
  final SalesPerms perms;
  const SalesProductionTab({super.key, required this.perms});

  @override
  State<SalesProductionTab> createState() => _SalesProductionTabState();
}

class _SalesProductionTabState extends State<SalesProductionTab> with AutomaticKeepAliveClientMixin {
  final _api = SalesService.instance;
  DateTime _day = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  List<ProductionStation> _stations = [];
  SalesMeta? _meta;
  bool _loading = true;
  String? _error;
  Timer? _poll;

  SalesPerms get p => widget.perms;

  @override
  bool get wantKeepAlive => true;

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
    try {
      final r = await Future.wait([_api.production(ymd(_day)), _api.meta()]);
      if (!mounted) return;
      setState(() {
        _stations = r[0] as List<ProductionStation>;
        _meta = r[1] as SalesMeta;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SalesService.errorText(e, 'Không tải được lịch sản xuất');
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<SalesOrder?> Function() fn) async {
    await fn();
    if (mounted) _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = FxTokens.of(context);
    // orders without a station first: production must pick one
    final stations = [
      ..._stations.where((s) => s.id == null && s.orders.isNotEmpty),
      ..._stations.where((s) => s.id != null),
    ];
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 40.h),
        children: [
          Row(children: [
            IconButton(
              tooltip: 'Ngày trước',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () {
                setState(() => _day = _day.subtract(const Duration(days: 1)));
                _load();
              },
            ),
            Expanded(
              child: InkWell(
                onTap: () async {
                  final d = await pickSalesDate(context, _day, allowPast: true);
                  if (d != null) {
                    setState(() => _day = d);
                    _load();
                  }
                },
                child: Text(dayLabel(ymd(_day)), textAlign: TextAlign.center, style: t.h3),
              ),
            ),
            IconButton(
              tooltip: 'Ngày sau',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () {
                setState(() => _day = _day.add(const Duration(days: 1)));
                _load();
              },
            ),
          ]),
          if (p.issue && _meta != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => showStationOperators(context, _meta!),
                icon: Icon(Icons.group_outlined, size: 18.sp),
                label: const Text('Người vận hành'),
              ),
            ),
          SizedBox(height: 6.h),
          if (_loading && _stations.isEmpty)
            const SalesLoading()
          else if (_error != null && _stations.isEmpty)
            FxEmpty(icon: Icons.error_outline_rounded, title: _error!)
          else if (stations.every((s) => s.orders.isEmpty))
            const FxEmpty(icon: Icons.factory_outlined, title: 'Không có đơn cần sản xuất')
          else
            ...stations.map((s) => _station(t, s)),
        ],
      ),
    );
  }

  Widget _station(FxTokens t, ProductionStation s) {
    final st = kStationStatus[s.status];
    return FxCard(
      padding: EdgeInsets.all(12.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.factory_rounded, size: 18.sp, color: s.id == null ? FxTokens.amber : FxTokens.blue),
            SizedBox(width: 8.w),
            Expanded(child: Text(s.name, style: t.h3)),
            if (st != null) FxPill(label: st.$1, tone: st.$2, dot: true),
          ]),
          SizedBox(height: 6.h),
          Text(
            'Chốt ${fmtM3(s.plannedM3)}${s.pendingM3 > 0 ? ' · chờ chốt ${fmtM3(s.pendingM3)}' : ''} · đã trộn ${fmtM3(s.actualM3)}',
            style: t.small,
          ),
          SizedBox(height: 8.h),
          if (s.orders.isEmpty) Text('Chưa có đơn', style: t.small),
          ...s.orders.map((o) => _order(t, o)),
        ],
      ),
    );
  }

  Widget _order(FxTokens t, SalesOrder o) {
    final meta = _meta;
    final compact = ButtonStyle(
      visualDensity: VisualDensity.compact,
      padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14.w)),
      minimumSize: WidgetStatePropertyAll(Size(0, 34.h)),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
    final buttons = <Widget>[];
    if (p.issue && meta != null && o.isAfterConfirm) {
      final changed = o.mixChanges.isNotEmpty;
      if (o.mixIssuedAt == null || changed) {
        buttons.add(FilledButton.icon(
          style: changed ? compact.copyWith(backgroundColor: const WidgetStatePropertyAll(FxTokens.red)) : compact,
          onPressed: () => _run(() => salesMixIssue(context, o)),
          icon: Icon(Icons.send_rounded, size: 16.sp),
          label: Text(changed ? 'Phát lại' : 'Phát lệnh'),
        ));
      }
      buttons.add(OutlinedButton(
        style: compact,
        onPressed: () => _run(() => salesMixPlan(context, o, meta)),
        child: const Text('Lịch trộn'),
      ));
    }
    if (p.operate && meta != null) {
      if (['confirmed', 'in_progress'].contains(o.status) && o.productionAckAt == null && !p.issue) {
        buttons.add(FilledButton.tonal(
          style: compact,
          onPressed: () => _run(() => salesQuick(context, () => _api.ack(o.id), 'Đã tiếp nhận')),
          child: const Text('Tiếp nhận'),
        ));
      }
      if (o.status == 'confirmed') {
        buttons.add(OutlinedButton(
          style: compact,
          onPressed: () => _run(() => salesQuick(context, () => _api.start(o.id), 'Đã bắt đầu')),
          child: const Text('Bắt đầu'),
        ));
      }
      if (['confirmed', 'in_progress'].contains(o.status)) {
        buttons.add(OutlinedButton(style: compact, onPressed: () => _run(() => salesComplete(context, o)), child: const Text('Hoàn thành')));
      }
      if (['approved', 'confirmed', 'in_progress'].contains(o.status) && !(p.issue && o.isAfterConfirm)) {
        buttons.add(IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: 'Đổi trạm',
          onPressed: () => _run(() => salesChangeStation(context, o, meta)),
          icon: const Icon(Icons.swap_horiz_rounded),
        ));
      }
    }
    final tone = kSalesStatusColor[o.status] ?? FxTokens.slate;
    return Container(
      margin: EdgeInsets.only(bottom: 8.h),
      decoration: BoxDecoration(
        color: t.cardAlt,
        borderRadius: BorderRadius.circular(FxTokens.rTile),
        border: Border(left: BorderSide(color: tone, width: 3)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(FxTokens.rTile),
        onTap: () async {
          final changed = await Navigator.of(context).push<bool>(
            MaterialPageRoute(builder: (_) => SalesOrderDetailPage(orderId: o.id, perms: p)),
          );
          if (changed == true) _load(silent: true);
        },
        child: Padding(
          padding: EdgeInsets.all(10.w),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text(timeOf(o), style: t.num(14.sp, color: t.ink(tone))),
                SizedBox(width: 8.w),
                Expanded(child: Text(o.customerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.h3)),
                Text(fmtM3(o.confirmedVolume ?? o.estVolume), style: t.body.copyWith(fontWeight: FontWeight.w700)),
              ]),
              SizedBox(height: 2.h),
              Text(
                [
                  o.grade,
                  o.strengthAge,
                  o.slump,
                  o.pumpLabel,
                  if (o.castingSample) 'đúc mẫu',
                  if (o.mixerVehicles.isNotEmpty) '${o.mixerVehicles.length} xe trộn',
                  if ((o.actual?.m3 ?? 0) > 0) 'đã trộn ${fmtNum(o.actual!.m3)}',
                ].whereType<String>().join(' · '),
                style: t.small,
              ),
              if (o.qcNote != null)
                Container(
                  margin: EdgeInsets.only(top: 4.h),
                  padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                  decoration: BoxDecoration(color: t.soft(FxTokens.red), borderRadius: BorderRadius.circular(6.r)),
                  child: Text(o.qcNote!, style: t.small.copyWith(color: FxTokens.red, fontWeight: FontWeight.w700)),
                ),
              if (o.mixTime != null || o.mixSeq != null || o.mixIssuedAt != null) ...[
                SizedBox(height: 4.h),
                Text(
                  [
                    if (o.mixSeq != null) 'Thứ tự ${o.mixSeq}',
                    if (o.mixTime != null) 'trộn ${timeText(o.mixTime)}',
                    if (o.mixIssuedAt != null) 'phát ${fmtDateTime(o.mixIssuedAt)}',
                    if (o.mixReceivedAt != null) '${o.mixReceivedByName ?? 'trạm'} nhận ${fmtDateTime(o.mixReceivedAt)}',
                    if (o.mixDoneAt != null) 'trộn xong',
                  ].join(' · '),
                  style: t.small,
                ),
              ],
              if (o.mixChanges.isNotEmpty)
                Text('Đổi sau khi phát: ${o.mixChanges.join('; ')}', style: t.small.copyWith(color: FxTokens.red)),
              SizedBox(height: 6.h),
              Wrap(spacing: 6.w, runSpacing: 4.h, children: [
                SalesStatusPill(o.status),
                if (mixState(o) != null) FxPill(label: mixState(o)!.$1, tone: mixState(o)!.$2),
                if (['confirmed', 'in_progress'].contains(o.status) && o.productionAckAt == null && !p.issue)
                  const FxPill(label: 'Chưa nhận', tone: FxTokens.amber, solid: true),
              ]),
              if (buttons.isNotEmpty) ...[
                SizedBox(height: 8.h),
                Wrap(spacing: 8.w, runSpacing: 6.h, crossAxisAlignment: WrapCrossAlignment.center, children: buttons),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
