import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

double _n(dynamic v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
String _hm(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  return d == null ? '—' : fmtDateTime(d);
}

// ───────────── chi tiết đơn: lệnh xe & giao tại công trình ─────────────

class OrderLinksCard extends StatefulWidget {
  final int orderId;
  final int version;
  const OrderLinksCard({super.key, required this.orderId, required this.version});
  @override
  State<OrderLinksCard> createState() => _OrderLinksCardState();
}

class _OrderLinksCardState extends State<OrderLinksCard> {
  Map<String, dynamic>? _d;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(OrderLinksCard old) {
    super.didUpdateWidget(old);
    if (old.version != widget.version) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await SalesService.instance.links(widget.orderId);
      if (mounted) setState(() => _d = d);
    } catch (_) {
      if (mounted) setState(() => _d = null);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    if (_loading) return FxCard(child: Text('Đang tải lệnh xe, giao hàng…', style: t.small));
    final d = _d;
    if (d == null) return const SizedBox.shrink();
    final trips = (d['trips'] as List? ?? const []).whereType<Map>().toList();
    final del = (d['deliveries'] as List? ?? const []).whereType<Map>().toList();
    return FxCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Lệnh xe (${trips.length})', style: t.h3),
        SizedBox(height: 6.h),
        if (trips.isEmpty) Text('Chưa có lệnh xe của các xe đã điều trong khung giờ đổ', style: t.small),
        ...trips.map((x) => Padding(
              padding: EdgeInsets.symmetric(vertical: 3.h),
              child: Row(children: [
                Expanded(
                  child: Text('${x['vehicle_name'] ?? ''}${x['plate'] != null ? ' · ${x['plate']}' : ''} · lốt ${x['order_number']}',
                      style: t.body, overflow: TextOverflow.ellipsis),
                ),
                Text('${_hm(x['started_at'])} → ${x['ended_at'] != null ? _hm(x['ended_at']) : '…'}', style: t.small),
              ]),
            )),
        SizedBox(height: 10.h),
        Text('Giao tại công trình (${del.length})', style: t.h3),
        SizedBox(height: 6.h),
        if (del.isEmpty) Text('${d['deliveries_note'] ?? 'Chưa có'}', style: t.small),
        ...del.map((x) => Padding(
              padding: EdgeInsets.symmetric(vertical: 3.h),
              child: Row(children: [
                Expanded(child: Text('${x['vehicle_name'] ?? ''} · tới ${_hm(x['started_at'])}', style: t.body)),
                Text('${x['duration_min'] ?? '?'} phút · ${x['distance_m']} m', style: t.small),
                if (x['discharge'] == true) ...[SizedBox(width: 6.w), const FxPill(label: 'Xả', tone: FxTokens.green)],
              ]),
            )),
      ]),
    );
  }
}

// ───────────── báo cáo sản lượng ─────────────

class SalesReportTab extends StatefulWidget {
  const SalesReportTab({super.key});
  @override
  State<SalesReportTab> createState() => _SalesReportTabState();
}

class _SalesReportTabState extends State<SalesReportTab> with AutomaticKeepAliveClientMixin {
  DateTime _from = DateTime.now().subtract(const Duration(days: 29));
  DateTime _to = DateTime.now();
  String _group = 'day';
  Map<String, dynamic>? _d;
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = await SalesService.instance.report(from: ymd(_from), to: ymd(_to), group: _group);
      if (mounted) setState(() => (_d = d, _error = null));
    } catch (e) {
      if (mounted) setState(() => _error = SalesService.errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// "–" when no plant ticket matched (no data), not −100 %.
  String _diff(Map r) => r['diff_m3'] == null
      ? '–'
      : '${_n(r['diff_m3']) > 0 ? '+' : ''}${fmtNum(_n(r['diff_m3']))}${r['diff_pct'] != null ? ' (${fmtNum(_n(r['diff_pct']))}%)' : ''}';

  Color _diffTone(dynamic pct) {
    if (pct == null) return FxTokens.slate;
    final p = _n(pct).abs();
    return p >= 10 ? FxTokens.red : (p >= 5 ? FxTokens.amber : FxTokens.green);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = FxTokens.of(context);
    final tot = _d?['totals'] as Map?;
    final items = (_d?['items'] as List? ?? const []).whereType<Map>().toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 40.h),
        children: [
          SalesPickField(
            label: 'Khoảng ngày',
            value: '${ddmm(ymd(_from))} – ${ddmmyyyy(ymd(_to))}',
            icon: Icons.date_range_rounded,
            onTap: () async {
              final r = await showDateRangePicker(
                context: context,
                firstDate: DateTime(DateTime.now().year - 2),
                lastDate: DateTime(DateTime.now().year + 1),
                initialDateRange: DateTimeRange(start: _from, end: _to),
                locale: const Locale('vi'),
              );
              if (r != null) {
                setState(() {
                  _from = r.start;
                  _to = r.end;
                });
                _load();
              }
            },
          ),
          FxSegmented<String>(
            dense: true,
            segments: const [FxSegment('day', 'Ngày'), FxSegment('customer', 'Khách'), FxSegment('station', 'Trạm')],
            value: _group,
            onChanged: (v) {
              setState(() => _group = v);
              _load();
            },
          ),
          SizedBox(height: 10.h),
          if (_loading && _d == null)
            const SalesLoading()
          else if (_error != null && _d == null)
            FxEmpty(icon: Icons.error_outline_rounded, title: _error!)
          else ...[
            if (tot != null)
              FxCard(
                child: Wrap(spacing: 18.w, runSpacing: 10.h, children: [
                  _kpi(t, 'Đơn đã chốt', '${tot['orders']}'),
                  _kpi(t, 'KL chốt', fmtM3(_n(tot['confirmed_m3']))),
                  _kpi(t, 'Thực trộn', fmtM3(_n(tot['mixed_m3']))),
                  _kpi(t, 'Lệch', _diff(tot),
                      color: _diffTone(tot['diff_pct'])),
                  _kpi(t, 'Đã giao', fmtM3(_n(tot['delivered_m3']))),
                ]),
              ),
            if (items.isEmpty) const FxEmpty(icon: Icons.bar_chart_rounded, title: 'Chưa có đơn đã chốt'),
            ...items.map((r) => FxCard(
                  margin: EdgeInsets.only(bottom: 8.h),
                  padding: EdgeInsets.all(12.w),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(_group == 'day' ? dayLabel('${r['label']}') : '${r['label']}', style: t.h3)),
                      Text('${r['orders']} đơn', style: t.small),
                    ]),
                    SizedBox(height: 4.h),
                    Text('Chốt ${fmtM3(_n(r['confirmed_m3']))} · trộn ${fmtM3(_n(r['mixed_m3']))} · giao ${fmtM3(_n(r['delivered_m3']))}', style: t.body),
                    SizedBox(height: 2.h),
                    Text(
                      'Lệch ${_diff(r)}',
                      style: t.small.copyWith(color: t.ink(_diffTone(r['diff_pct']))),
                    ),
                  ]),
                )),
          ],
        ],
      ),
    );
  }

  Widget _kpi(FxTokens t, String label, String value, {Color? color}) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: t.tiny),
        Text(value, style: t.num(15.sp, color: color == null ? null : t.ink(color))),
      ]);
}

// ───────────── tài khoản khách tự đăng ký ─────────────

/// Opened from the "Khách đăng ký tài khoản app" notification.
class SalesPortalAccountsPage extends StatelessWidget {
  const SalesPortalAccountsPage({super.key});
  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(backgroundColor: t.bg, surfaceTintColor: Colors.transparent, title: Text('Tài khoản khách', style: t.h2)),
      body: const PortalAccountsView(),
    );
  }
}

class PortalAccountsView extends StatefulWidget {
  final ValueChanged<int>? onPending;
  const PortalAccountsView({super.key, this.onPending});
  @override
  State<PortalAccountsView> createState() => _PortalAccountsViewState();
}

class _PortalAccountsViewState extends State<PortalAccountsView> {
  final _api = SalesService.instance;
  String _status = 'pending';
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;

  static const _label = {'pending': 'Chờ duyệt', 'active': 'Đang dùng', 'locked': 'Đã khoá', 'rejected': 'Từ chối'};
  static final _compact = ButtonStyle(
    visualDensity: VisualDensity.compact,
    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14.w)),
    minimumSize: WidgetStatePropertyAll(Size(0, 34.h)),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
  static const _tone = {'pending': FxTokens.amber, 'active': FxTokens.green, 'locked': FxTokens.slate, 'rejected': FxTokens.red};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await _api.portalAccounts(status: _status == 'all' ? null : _status);
      widget.onPending?.call(r.pending);
      if (mounted) setState(() => _items = r.items);
    } catch (e) {
      if (mounted) showSalesSnack(context, SalesService.errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _approve(Map<String, dynamic> a) async {
    final matches = (a['phone_matches'] as List? ?? const []).whereType<Map>().toList();
    CustomerOption? picked = matches.isEmpty
        ? null
        : CustomerOption((matches.first['customer_id'] as num).toInt(), 'business', '${matches.first['customer_name']}', a['phone']?.toString(), const []);
    bool link = picked != null;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Duyệt ${a['full_name']}', style: FxTokens.of(ctx).h2),
            Text('${a['phone']}${a['address'] != null ? ' · ${a['address']}' : ''}', style: FxTokens.of(ctx).small),
            SizedBox(height: 12.h),
            SalesChoiceGroup<bool>(
              options: const [(false, 'Tạo khách mới'), (true, 'Gắn khách cũ')],
              value: link,
              onChanged: (v) => set(() => link = v),
            ),
            SizedBox(height: 10.h),
            if (link)
              SalesPickField(
                label: 'Khách hàng',
                value: picked?.name ?? 'Chọn khách hàng',
                icon: Icons.search_rounded,
                onTap: () async {
                  final c = await showModalBottomSheet<CustomerOption>(
                    context: ctx,
                    isScrollControlled: true,
                    useSafeArea: true,
                    showDragHandle: true,
                    builder: (_) => const _CustomerSearch(),
                  );
                  if (c != null) set(() => picked = c);
                },
              ),
            SizedBox(height: 6.h),
            FilledButton(
              onPressed: link && picked == null ? null : () => Navigator.pop(ctx, true),
              child: const Text('Duyệt'),
            ),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await _api.approveAccount((a['account_id'] as num).toInt(), customerId: link ? picked?.id : null);
      if (mounted) showSalesSnack(context, 'Đã duyệt tài khoản');
    } catch (e) {
      if (mounted) showSalesSnack(context, SalesService.errorText(e), error: true);
    }
    _load();
  }

  Future<void> _status2(Map<String, dynamic> a, String action) async {
    String? reason;
    if (action != 'unlock') {
      final c = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(action == 'reject' ? 'Từ chối tài khoản' : 'Khoá tài khoản'),
          content: TextField(controller: c, decoration: const InputDecoration(labelText: 'Lý do')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng')),
            FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('Xác nhận')),
          ],
        ),
      );
      if (reason == null || reason.isEmpty) return;
    }
    try {
      await _api.setAccountStatus((a['account_id'] as num).toInt(), action, reason: reason);
    } catch (e) {
      if (mounted) showSalesSnack(context, SalesService.errorText(e), error: true);
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(14.w, 0, 14.w, 40.h),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [..._label.keys, 'all']
                  .map((s) => Padding(
                        padding: EdgeInsets.only(right: 6.w),
                        child: ChoiceChip(
                          label: Text(_label[s] ?? 'Tất cả'),
                          selected: _status == s,
                          onSelected: (_) {
                            setState(() => _status = s);
                            _load();
                          },
                        ),
                      ))
                  .toList(),
            ),
          ),
          SizedBox(height: 8.h),
          if (_loading && _items.isEmpty) const SalesLoading(),
          if (!_loading && _items.isEmpty) const FxEmpty(icon: Icons.person_search_rounded, title: 'Không có tài khoản'),
          ..._items.map((a) {
            final st = '${a['status']}';
            final matches = (a['phone_matches'] as List? ?? const []).whereType<Map>().map((m) => m['customer_name']).join(', ');
            return FxCard(
              margin: EdgeInsets.only(bottom: 8.h),
              padding: EdgeInsets.all(12.w),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${a['full_name']}', style: t.h3)),
                  FxPill(label: _label[st] ?? st, tone: _tone[st] ?? FxTokens.slate, dot: true),
                ]),
                Text('${a['phone']} · ${a['customer_type'] == 'business' ? 'Doanh nghiệp' : 'Cá nhân'}${a['address'] != null ? ' · ${a['address']}' : ''}',
                    style: t.small),
                if (a['customer_name'] != null) Text('Khách hàng: ${a['customer_name']}', style: t.small),
                if (a['customer_name'] == null && matches.isNotEmpty)
                  Text('Trùng SĐT: $matches', style: t.small.copyWith(color: t.ink(FxTokens.amber))),
                if (a['status_reason'] != null) Text('${a['status_reason']}', style: t.small),
                Text('Đăng ký ${_hm(a['created_at'])}', style: t.tiny),
                SizedBox(height: 6.h),
                Wrap(spacing: 8.w, runSpacing: 6.h, children: [
                  if (st == 'pending' || st == 'rejected') FilledButton.tonal(style: _compact, onPressed: () => _approve(a), child: const Text('Duyệt')),
                  if (st == 'pending')
                    OutlinedButton(
                      style: _compact.merge(OutlinedButton.styleFrom(foregroundColor: FxTokens.red)),
                      onPressed: () => _status2(a, 'reject'),
                      child: const Text('Từ chối'),
                    ),
                  if (st == 'active') OutlinedButton(style: _compact, onPressed: () => _status2(a, 'lock'), child: const Text('Khoá')),
                  if (st == 'locked') OutlinedButton(style: _compact, onPressed: () => _status2(a, 'unlock'), child: const Text('Mở khoá')),
                ]),
              ]),
            );
          }),
        ],
      ),
    );
  }
}

class _CustomerSearch extends StatefulWidget {
  const _CustomerSearch();
  @override
  State<_CustomerSearch> createState() => _CustomerSearchState();
}

class _CustomerSearchState extends State<_CustomerSearch> {
  List<CustomerOption> _items = [];

  Future<void> _search(String q) async {
    try {
      final r = await SalesService.instance.customerOptions(q: q);
      if (mounted) setState(() => _items = r);
    } catch (_) {}
  }

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14.w, 0, 14.w, MediaQuery.of(context).viewInsets.bottom),
        child: Column(children: [
          FxSearchField(hint: 'Tên, SĐT', onChanged: _search),
          Expanded(
            child: ListView(
              children: _items
                  .map((c) => ListTile(
                        title: Text(c.name, style: t.body),
                        subtitle: c.phone == null ? null : Text(c.phone!, style: t.small),
                        onTap: () => Navigator.pop(context, c),
                      ))
                  .toList(),
            ),
          ),
        ]),
      ),
    );
  }
}

// ───────────── sắp xếp công việc: lịch đổ trong ngày ─────────────

/// Bottom sheet for the work arrangement screen: the day's concrete orders and what they need.
Future<void> showSalesDayPlan(BuildContext context, DateTime day) async {
  Map<String, dynamic> d;
  try {
    d = await SalesService.instance.dayPlan(ymd(day));
  } catch (e) {
    if (context.mounted) showSalesSnack(context, SalesService.errorText(e), error: true);
    return;
  }
  if (!context.mounted) return;
  final items = (d['items'] as List? ?? const []).whereType<Map>().toList();
  final tot = (d['totals'] as Map?) ?? const {};
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) {
      final t = FxTokens.of(ctx);
      return SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.75,
        child: ListView(padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 24.h), children: [
          Text('Lịch đổ bê tông · ${dayLabel(ymd(day))}', style: t.h2),
          SizedBox(height: 4.h),
          Text(
            '${tot['orders'] ?? 0} đơn · ${fmtM3(_n(tot['volume']))} · ~${tot['mixer_trips'] ?? 0} chuyến trộn · ${tot['pump_orders'] ?? 0} xe bơm'
            '${(tot['pump_orders'] ?? 0) > 0 ? ' (${tot['boom']} cần, ${tot['line']} dài)' : ''}',
            style: t.small,
          ),
          if ((tot['pumps_missing'] ?? 0) > 0)
            Padding(
              padding: EdgeInsets.only(top: 6.h),
              child: FxPill(label: '${tot['pumps_missing']} đơn chưa điều xe bơm', tone: FxTokens.orange),
            ),
          SizedBox(height: 10.h),
          if (items.isEmpty) const FxEmpty(icon: Icons.event_available_rounded, title: 'Không có lịch đổ'),
          ...items.map((i) => FxCard(
                margin: EdgeInsets.only(bottom: 8.h),
                padding: EdgeInsets.all(12.w),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Text('${i['pour_time'] ?? '--:--'}', style: t.num(14.sp)),
                    SizedBox(width: 8.w),
                    Expanded(child: Text('${i['customer_name']}', style: t.h3, overflow: TextOverflow.ellipsis)),
                    Text(fmtM3(i['volume'] == null ? null : _n(i['volume'])), style: t.body.copyWith(fontWeight: FontWeight.w700)),
                  ]),
                  Text(
                    [
                      i['site_name'],
                      '~${i['trips'] ?? '?'} chuyến',
                      '${kPumpLabel[i['pump_type']] ?? ''}${i['pump_length_m'] != null ? ' ${fmtNum(_n(i['pump_length_m']))}m' : ''}',
                      i['station_name'],
                    ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
                    style: t.small,
                  ),
                  if ((i['pumps'] as List?)?.isNotEmpty == true) Text('Xe bơm: ${(i['pumps'] as List).join(', ')}', style: t.small),
                  if (i['pump_type'] != 'none' && (i['pumps'] as List?)?.isEmpty == true)
                    Text('Chưa điều xe bơm', style: t.small.copyWith(color: t.ink(FxTokens.orange))),
                  if ((i['mixers'] as List?)?.isNotEmpty == true) Text('Xe trộn: ${(i['mixers'] as List).join(', ')}', style: t.small),
                  SizedBox(height: 4.h),
                  SalesStatusPill('${i['status']}'),
                ]),
              )),
        ]),
      );
    },
  );
}
