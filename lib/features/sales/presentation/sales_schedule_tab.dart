import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/data/sales_signals.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_order_detail_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_order_form_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

enum _Quick { all, proposed, newOnes, overdue, dueSoon, unacked }

/// "Lịch đổ": orders of one day or 7 days, quick filters (chờ duyệt, quá hạn chốt…), status / station filters.
class SalesScheduleTab extends StatefulWidget {
  final SalesPerms perms;
  const SalesScheduleTab({super.key, required this.perms});

  @override
  State<SalesScheduleTab> createState() => SalesScheduleTabState();
}

class SalesScheduleTabState extends State<SalesScheduleTab> with AutomaticKeepAliveClientMixin {
  final _api = SalesService.instance;
  DateTime _day = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  bool _week = true;
  bool _openOnly = true;
  int? _stationId;
  bool _mine = false;
  String _q = '';
  _Quick _quick = _Quick.all;
  Timer? _debounce;
  Timer? _poll;

  List<SalesOrder> _orders = [];
  SalesSummary _summary = const SalesSummary();
  SalesMeta? _meta;
  bool _loading = true;
  String? _error;

  SalesPerms get p => widget.perms;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    load();
    _poll = Timer.periodic(const Duration(seconds: 60), (_) => load(silent: true));
    SalesSignals.instance.addListener(_onSignal);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _debounce?.cancel();
    SalesSignals.instance.removeListener(_onSignal);
    super.dispose();
  }

  void _onSignal() => load(silent: true);

  Future<void> load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    final to = _week ? _day.add(const Duration(days: 6)) : _day;
    try {
      final r = await Future.wait([
        _api.orders(
          from: ymd(_day),
          to: ymd(to),
          status: _openOnly ? kOpenStatuses : null,
          stationId: _stationId,
          q: _q,
          mine: _mine,
        ),
        _api.summary(),
        _api.meta(),
      ]);
      if (!mounted) return;
      setState(() {
        _orders = r[0] as List<SalesOrder>;
        _summary = r[1] as SalesSummary;
        _meta = r[2] as SalesMeta;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = SalesService.errorText(e, 'Không tải được lịch');
        _loading = false;
      });
    }
  }

  List<SalesOrder> get _shown {
    switch (_quick) {
      case _Quick.all:
        return _orders;
      case _Quick.newOnes:
        return _orders.where((o) => o.status == 'new').toList();
      case _Quick.unacked:
        return _orders.where((o) => o.status == 'confirmed' && o.productionAckAt == null).toList();
      case _Quick.proposed:
      case _Quick.overdue:
      case _Quick.dueSoon:
        // these look across every open order (summary.attention), not only the loaded days
        final ids = _orders.map((o) => o.id).toSet();
        final all = [..._orders, ..._summary.attention.where((o) => !ids.contains(o.id))];
        bool ok(SalesOrder o) => _quick == _Quick.proposed
            ? o.status == 'proposed'
            : o.deadlineState == (_quick == _Quick.overdue ? 'overdue' : 'due_soon');
        final r = all.where(ok).toList()..sort((a, b) => '${a.pourDate}${timeOf(a)}'.compareTo('${b.pourDate}${timeOf(b)}'));
        return r;
    }
  }

  Future<void> openOrder(int id) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => SalesOrderDetailPage(orderId: id, perms: p)),
    );
    if (changed == true) load(silent: true);
  }

  Future<void> _create() async {
    final o = await Navigator.of(context).push<SalesOrder>(
      MaterialPageRoute(builder: (_) => SalesOrderFormPage(perms: p, defaultDate: _week ? null : _day)),
    );
    if (o != null) {
      await load(silent: true);
      if (mounted) openOrder(o.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = FxTokens.of(context);
    final shown = _shown;
    final open = shown.where((o) => !['cancelled', 'rejected', 'postponed'].contains(o.status));
    final m3 = open.fold<double>(0, (s, o) => s + (o.volume ?? 0));

    return Scaffold(
      backgroundColor: t.bg,
      floatingActionButton: p.create
          ? FloatingActionButton.extended(
              heroTag: 'sales-create',
              onPressed: _create,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Nhận lịch'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(child: _header(t)),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(14.w, 2.h, 14.w, 6.h),
                child: Text('${open.length} đơn · ${fmtM3(m3)}', style: t.small),
              ),
            ),
            if (_loading && _orders.isEmpty)
              const SliverToBoxAdapter(child: SalesLoading())
            else if (_error != null && _orders.isEmpty)
              SliverFillRemaining(hasScrollBody: false, child: FxEmpty(icon: Icons.error_outline_rounded, title: _error!))
            else if (shown.isEmpty)
              const SliverFillRemaining(hasScrollBody: false, child: FxEmpty(icon: Icons.event_available_rounded, title: 'Không có đơn'))
            else
              SliverPadding(
                padding: EdgeInsets.fromLTRB(14.w, 0, 14.w, 96.h),
                sliver: SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (_, i) {
                    final o = shown[i];
                    final showDay = _week && (i == 0 || shown[i - 1].pourDate != o.pourDate);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (showDay)
                          Padding(
                            padding: EdgeInsets.fromLTRB(2.w, i == 0 ? 2.h : 10.h, 0, 6.h),
                            child: Text(dayLabel(o.pourDate), style: t.overline),
                          ),
                        SalesOrderCard(order: o, onTap: () => openOrder(o.id)),
                      ],
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(FxTokens t) {
    final quicks = <(_Quick, String, int?, Color)>[
      (_Quick.all, 'Tất cả', null, FxTokens.slate),
      (_Quick.proposed, 'Chờ duyệt', _summary.proposed, FxTokens.amber),
      (_Quick.newOnes, 'Chưa có giờ', _summary.newCount, FxTokens.slate),
      (_Quick.overdue, 'Quá hạn chốt', _summary.overdue, FxTokens.red),
      (_Quick.dueSoon, 'Sắp tới hạn', _summary.dueSoon, FxTokens.orange),
      (_Quick.unacked, 'SX chưa nhận', _summary.unacked, FxTokens.blue),
    ].where((q) => q.$1 == _Quick.all || (q.$3 ?? 0) > 0 || _quick == q.$1).toList();

    return Padding(
      padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // day navigation
          Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () {
                  setState(() => _day = _day.subtract(Duration(days: _week ? 7 : 1)));
                  load();
                },
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () async {
                    final d = await pickSalesDate(context, _day, allowPast: true);
                    if (d != null) {
                      setState(() => _day = d);
                      load();
                    }
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 6.h),
                    child: Text(
                      _week
                          ? '${ddmm(ymd(_day))} – ${ddmm(ymd(_day.add(const Duration(days: 6))))}'
                          : dayLabel(ymd(_day)),
                      textAlign: TextAlign.center,
                      style: t.h3,
                    ),
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () {
                  setState(() => _day = _day.add(Duration(days: _week ? 7 : 1)));
                  load();
                },
              ),
              SizedBox(
                width: 112.w,
                child: FxSegmented<bool>(
                  dense: true,
                  segments: const [FxSegment(false, 'Ngày'), FxSegment(true, '7 ngày')],
                  value: _week,
                  onChanged: (v) {
                    setState(() => _week = v);
                    load();
                  },
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          FxSearchField(
            hint: 'Khách, SĐT, mã đơn, công trình',
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 400), () {
                _q = v;
                load();
              });
            },
          ),
          SizedBox(height: 8.h),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ...quicks.map((q) => Padding(
                      padding: EdgeInsets.only(right: 6.w),
                      child: ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(q.$3 == null ? q.$2 : '${q.$2} ${q.$3}'),
                        selected: _quick == q.$1,
                        selectedColor: t.soft(q.$4),
                        labelStyle: TextStyle(
                          color: _quick == q.$1 || (q.$3 ?? 0) > 0 && q.$1 != _Quick.all ? t.ink(q.$4) : t.text,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.sp,
                        ),
                        onSelected: (_) => setState(() => _quick = _quick == q.$1 ? _Quick.all : q.$1),
                      ),
                    )),
                const SizedBox(width: 4),
                _filterButton(t),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterButton(FxTokens t) {
    final active = !_openOnly || _stationId != null || _mine;
    return ActionChip(
      visualDensity: VisualDensity.compact,
      avatar: Icon(Icons.tune_rounded, size: 16.sp, color: active ? FxTokens.blue : t.textMuted),
      label: Text(active ? 'Lọc •' : 'Lọc', style: TextStyle(fontSize: 12.sp)),
      onPressed: () async {
        final meta = _meta;
        await showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          useSafeArea: true,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, set) => Padding(
              padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 20.h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedButton<bool>(
                    segments: const [ButtonSegment(value: true, label: Text('Đang mở')), ButtonSegment(value: false, label: Text('Tất cả'))],
                    selected: {_openOnly},
                    onSelectionChanged: (v) => set(() => _openOnly = v.first),
                  ),
                  SizedBox(height: 12.h),
                  DropdownButtonFormField<int?>(
                    initialValue: _stationId,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Trạm trộn', border: OutlineInputBorder(), isDense: true),
                    items: [
                      const DropdownMenuItem<int?>(value: null, child: Text('Mọi trạm')),
                      ...?meta?.stations.map((s) => DropdownMenuItem<int?>(value: s.id, child: Text(s.name))),
                    ],
                    onChanged: (v) => set(() => _stationId = v),
                  ),
                  if (p.viewAll)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Chỉ đơn của tôi'),
                      value: _mine,
                      onChanged: (v) => set(() => _mine = v),
                    ),
                  SizedBox(height: 8.h),
                  FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Áp dụng')),
                ],
              ),
            ),
          ),
        );
        if (mounted) {
          setState(() {});
          load();
        }
      },
    );
  }
}

/// One order in a list: time, customer, volume, grade, station, status and deadline.
class SalesOrderCard extends StatelessWidget {
  final SalesOrder order;
  final VoidCallback onTap;
  final bool showDate;
  const SalesOrderCard({super.key, required this.order, required this.onTap, this.showDate = false});

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final o = order;
    final tone = kSalesStatusColor[o.status] ?? FxTokens.slate;
    return FxCard(
      margin: EdgeInsets.only(bottom: 8.h),
      padding: EdgeInsets.all(12.w),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 56.w,
            padding: EdgeInsets.symmetric(vertical: 6.h),
            decoration: BoxDecoration(color: t.soft(tone), borderRadius: BorderRadius.circular(10)),
            child: Column(children: [
              Text(timeOf(o), style: t.num(15.sp, color: t.ink(tone))),
              if (showDate) Text(ddmm(o.pourDate), style: t.tiny),
              if (o.approvedTime == null && o.proposedTime != null) Text('đề xuất', style: t.tiny),
            ]),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(o.customerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.h3),
                  ),
                  Text(fmtM3(o.volume), style: t.body.copyWith(fontWeight: FontWeight.w700)),
                ]),
                SizedBox(height: 2.h),
                Text(
                  [o.siteName, o.grade, if (o.pumpType != 'none') kPumpLabel[o.pumpType], o.stationName].whereType<String>().join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.small,
                ),
                SizedBox(height: 6.h),
                Wrap(spacing: 6.w, runSpacing: 4.h, children: [
                  SalesStatusPill(o.status),
                  DeadlinePill(o),
                  if (o.status == 'confirmed' && o.productionAckAt == null)
                    const FxPill(label: 'SX chưa nhận', tone: FxTokens.amber),
                  Text(o.code, style: t.tiny),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
