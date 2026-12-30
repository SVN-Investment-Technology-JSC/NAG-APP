import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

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

  String _tab = 'todo';

  bool _todo(SalesOrder o) =>
      (o.status == 'confirmed' && o.mixIssuedAt == null) || (o.mixIssuedAt != null && o.mixChanges.isNotEmpty && o.mixDoneAt == null);
  bool _mixing(SalesOrder o) =>
      o.mixIssuedAt != null && o.mixDoneAt == null && ['confirmed', 'in_progress'].contains(o.status) && o.mixChanges.isEmpty;
  bool _done(SalesOrder o) => o.status == 'completed';
  double _vol(SalesOrder o) => o.confirmedVolume ?? o.estVolume ?? 0;

  Future<void> _issue(SalesOrder o, ProductionStation st) async {
    if (o.qcNote == null) {
      final go = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('QLCL chưa ghi chú cấp phối'),
          content: const Text('Vẫn phát lệnh?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Đóng')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Phát lệnh')),
          ],
        ),
      );
      if (go != true) return;
    }
    if (!mounted) return;
    await _run(() => salesQuick(context, () => _api.mixIssue(o.id, o.version, stationId: st.id), 'Đã phát lệnh cho ${st.name}'));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = FxTokens.of(context);
    final stations = _stations.where((s) => s.id != null).toList();
    final orders = _stations.expand((s) => s.orders).toList()
      ..sort((a, b) => '${a.pourTime ?? '99'}-${a.id}'.compareTo('${b.pourTime ?? '99'}-${b.id}'));
    final counts = {'todo': orders.where(_todo).length, 'mixing': orders.where(_mixing).length, 'done': orders.where(_done).length};
    final shown = orders
        .where(
          (o) => _tab == 'todo'
              ? _todo(o)
              : _tab == 'mixing'
              ? _mixing(o)
              : _tab == 'done'
              ? _done(o)
              : true,
        )
        .toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 40.h),
        children: [
          Row(
            children: [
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
              if (p.issue && _meta != null)
                IconButton(
                  tooltip: 'Người trực trạm',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.group_outlined),
                  onPressed: () => showStationOperators(context, _meta!),
                ),
            ],
          ),
          if (stations.isNotEmpty) ...[
            SizedBox(height: 4.h),
            Row(
              children: [
                for (final s in stations) ...[Expanded(child: _load1(t, s, orders)), if (s != stations.last) SizedBox(width: 6.w)],
              ],
            ),
          ],
          SizedBox(height: 10.h),
          SalesChoiceGroup<String>(
            value: _tab,
            onChanged: (v) => setState(() => _tab = v),
            options: [
              ('todo', 'Chờ phát (${counts['todo']})'),
              ('mixing', 'Đang trộn (${counts['mixing']})'),
              ('done', 'Xong (${counts['done']})'),
              ('all', 'Tất cả'),
            ],
          ),
          SizedBox(height: 10.h),
          if (_loading && _stations.isEmpty)
            const SalesLoading()
          else if (_error != null && _stations.isEmpty)
            FxEmpty(icon: Icons.error_outline_rounded, title: _error!)
          else if (shown.isEmpty)
            const FxEmpty(icon: Icons.factory_outlined, title: 'Không có đơn')
          else
            ...shown.map((o) => _order(t, o, stations)),
        ],
      ),
    );
  }

  Widget _load1(FxTokens t, ProductionStation s, List<SalesOrder> all) {
    final list = all.where((o) => o.stationId == s.id && o.mixIssuedAt != null).toList();
    final left = list.where((o) => o.mixDoneAt == null && o.status != 'completed').length;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(FxTokens.rTile),
        border: Border.all(color: t.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: t.body.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            '${list.length} đơn · ${fmtM3(list.fold<double>(0, (a, o) => a + _vol(o)))}${left > 0 ? ' · còn $left' : ''}',
            maxLines: 2,
            style: t.small,
          ),
        ],
      ),
    );
  }

  Widget _order(FxTokens t, SalesOrder o, List<ProductionStation> stations) {
    final changed = o.mixIssuedAt != null && o.mixChanges.isNotEmpty && o.mixDoneAt == null;
    final muted = _done(o) || o.status == 'approved';
    Widget state;
    if (o.status == 'approved') {
      state = Text('Chờ chốt KL', style: t.small);
    } else if (_done(o)) {
      state = Row(
        children: [
          Icon(Icons.check_rounded, size: 16.sp, color: FxTokens.green),
          SizedBox(width: 4.w),
          Text(
            '${o.stationName ?? ''}${o.mixDoneAt != null ? ' · ${DateFormat("HH:mm").format(o.mixDoneAt!)}' : ''}',
            style: t.small.copyWith(color: FxTokens.green),
          ),
        ],
      );
    } else if (!p.issue) {
      state = Text(o.mixIssuedAt != null ? '${o.stationName ?? ''} · chờ trộn' : 'Chưa phát lệnh', style: t.small);
    } else if (o.mixIssuedAt != null && !changed) {
      state = Row(
        children: [
          FxPill(label: '${o.stationName ?? ''} · chờ trộn', tone: FxTokens.blue),
          const Spacer(),
          PopupMenuButton<ProductionStation>(
            tooltip: 'Đổi trạm',
            onSelected: (st) => _issue(o, st),
            itemBuilder: (_) => stations
                .where((st) => st.id != o.stationId)
                .map((st) => PopupMenuItem(value: st, child: Text('Chuyển ${st.name}')))
                .toList(),
            child: Padding(
              padding: EdgeInsets.all(6.w),
              child: Text('Đổi', style: t.small),
            ),
          ),
        ],
      );
    } else {
      state = Row(
        children: [
          for (final st in stations) ...[
            Expanded(
              child: FilledButton.tonal(
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 4.w)),
                  minimumSize: WidgetStatePropertyAll(Size(0, 38.h)),
                ),
                onPressed: st.status == 'stopped' ? null : () => _issue(o, st),
                child: Text(st.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
            if (st != stations.last) SizedBox(width: 6.w),
          ],
        ],
      );
    }
    return Opacity(
      opacity: muted ? 0.6 : 1,
      child: Container(
        margin: EdgeInsets.only(bottom: 8.h),
        decoration: BoxDecoration(
          color: t.card,
          borderRadius: BorderRadius.circular(FxTokens.rTile),
          border: Border.all(color: changed ? FxTokens.red : t.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(FxTokens.rTile),
          onTap: () async {
            final r = await Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => SalesOrderDetailPage(orderId: o.id, perms: p),
              ),
            );
            if (r == true) _load(silent: true);
          },
          child: Padding(
            padding: EdgeInsets.all(10.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(timeOf(o), style: t.num(16.sp)),
                    const Spacer(),
                    Text(fmtM3(_vol(o)), style: t.num(16.sp)),
                  ],
                ),
                SizedBox(height: 2.h),
                Text(o.customerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.h3),
                if (o.siteName != null) Text(o.siteName!, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.small),
                SizedBox(height: 2.h),
                Text(
                  [o.grade, o.strengthAge, o.slump, o.pumpLabel, if (o.castingSample) 'đúc mẫu'].whereType<String>().join(' · '),
                  style: t.small,
                ),
                if (o.qcNote != null)
                  Container(
                    margin: EdgeInsets.only(top: 4.h),
                    padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                    decoration: BoxDecoration(color: t.soft(FxTokens.red), borderRadius: BorderRadius.circular(6.r)),
                    child: Text(
                      o.qcNote!,
                      style: t.small.copyWith(color: FxTokens.red, fontWeight: FontWeight.w700),
                    ),
                  ),
                if (changed) Text('Đổi: ${o.mixChanges.join('; ')}', style: t.small.copyWith(color: FxTokens.red)),
                SizedBox(height: 8.h),
                state,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
