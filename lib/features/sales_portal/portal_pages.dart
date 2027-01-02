import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:nguyenanh/core/push/fleet_push.dart';
import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/core/update/app_update_watcher.dart';
import 'package:nguyenanh/features/sales/data/sales_signals.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';
import 'package:nguyenanh/features/sales_portal/portal_service.dart';
import 'package:nguyenanh/features/setup/presentation/v2/selection_page_v2.dart';

const kPortalRole = 'customer';

const Map<String, Color> _statusColor = {
  'new': FxTokens.slate,
  'proposed': FxTokens.amber,
  'approved': FxTokens.blue,
  'confirmed': FxTokens.indigo,
  'in_progress': FxTokens.violet,
  'completed': FxTokens.green,
  'postponed': FxTokens.orange,
  'cancelled': FxTokens.red,
  'rejected': FxTokens.red,
};

/// Save the customer session and open the customer home (replacing the whole stack).
Future<void> openPortalSession(BuildContext context, String token, PortalAccount account) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString('access_token', token);
  await prefs.setString('user_role', kPortalRole);
  await prefs.setString('user_full_name', account.fullName);
  await prefs.setBool('is_logged_in', true);
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const PortalHomePage()), (_) => false);
}

Future<void> portalLogout(BuildContext context) async {
  await FleetPush.instance.unregister(portal: true);
  final prefs = await SharedPreferences.getInstance();
  for (final k in ['access_token', 'user_role', 'user_full_name', 'user_id']) {
    await prefs.remove(k);
  }
  await prefs.setBool('is_logged_in', false);
  if (!context.mounted) return;
  Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const SelectionPageV2()), (_) => false);
}

// ───────────── đăng ký ─────────────

class PortalRegisterPage extends StatefulWidget {
  final String? phone;
  const PortalRegisterPage({super.key, this.phone});
  @override
  State<PortalRegisterPage> createState() => _PortalRegisterPageState();
}

class _PortalRegisterPageState extends State<PortalRegisterPage> {
  late final _phone = TextEditingController(text: widget.phone ?? '');
  final _name = TextEditingController();
  final _address = TextEditingController();
  final _pw = TextEditingController();
  final _pw2 = TextEditingController();
  String _type = 'individual';
  bool _busy = false;
  bool _show = false;
  String? _error;

  Future<void> _submit() async {
    String? err;
    if (_name.text.trim().isEmpty) err = 'Nhập họ tên';
    if (!PortalService.looksLikePhone(_phone.text.trim())) err ??= 'Số điện thoại 10 số, bắt đầu bằng 0';
    if (_pw.text.length < 6) err ??= 'Mật khẩu ít nhất 6 ký tự';
    if (_pw.text != _pw2.text) err ??= 'Hai mật khẩu không khớp';
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await PortalService.instance.register({
        'phone': _phone.text.trim(),
        'password': _pw.text,
        'full_name': _name.text.trim(),
        'customer_type': _type,
        'address': _address.text.trim().isEmpty ? null : _address.text.trim(),
      });
      if (mounted) await openPortalSession(context, r.token, r.account);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = PortalService.errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(backgroundColor: t.bg, surfaceTintColor: Colors.transparent, title: Text('Đăng ký khách hàng', style: t.h2)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 24.h),
        children: [
          FxCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SalesChoiceGroup<String>(
                options: const [('individual', 'Cá nhân'), ('business', 'Doanh nghiệp')],
                value: _type,
                onChanged: (v) => setState(() => _type = v),
              ),
              SizedBox(height: 12.h),
              salesTextField(_name, _type == 'business' ? 'Tên công ty' : 'Họ tên'),
              salesTextField(_phone, 'Số điện thoại', keyboard: TextInputType.phone,
                  formatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]'))]),
              salesTextField(_address, 'Địa chỉ'),
              Padding(
                padding: EdgeInsets.only(bottom: 10.h),
                child: TextField(
                  controller: _pw,
                  obscureText: !_show,
                  decoration: InputDecoration(
                    labelText: 'Mật khẩu',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: Icon(_show ? Icons.visibility_off_rounded : Icons.visibility_rounded, size: 18),
                      onPressed: () => setState(() => _show = !_show),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(bottom: 10.h),
                child: TextField(
                  controller: _pw2,
                  obscureText: !_show,
                  decoration: const InputDecoration(labelText: 'Nhập lại mật khẩu', border: OutlineInputBorder(), isDense: true),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: EdgeInsets.only(bottom: 8.h),
                  child: Text(_error!, style: TextStyle(color: FxTokens.red, fontSize: 12.5.sp)),
                ),
              FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Đang gửi…' : 'Đăng ký')),
              SizedBox(height: 8.h),
              Text('Nguyên Anh duyệt tài khoản xong là đặt được bê tông.', style: t.small, textAlign: TextAlign.center),
            ]),
          ),
        ],
      ),
    );
  }
}

// ───────────── trang chính của khách ─────────────

class PortalHomePage extends StatefulWidget {
  const PortalHomePage({super.key});
  @override
  State<PortalHomePage> createState() => _PortalHomePageState();
}

class _PortalHomePageState extends State<PortalHomePage> {
  final _api = PortalService.instance;
  PortalAccount? _account;
  List<PortalOrder> _open = [];
  List<PortalOrder> _history = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    SalesSignals.instance.addListener(_load);
    FleetPush.instance.onOpen = (target) {
      final id = int.tryParse(target.eventId ?? '');
      if (target.isPortal && id != null) _openOrder(id);
    };
    FleetPush.instance.syncForCustomer();
    final pending = FleetPush.instance.takePending();
    if (pending != null && pending.isPortal) {
      WidgetsBinding.instance.addPostFrameCallback((_) => FleetPush.instance.onOpen?.call(pending));
    }
  }

  @override
  void dispose() {
    SalesSignals.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final me = await _api.me();
      List<PortalOrder> open = [], history = [];
      if (me.active) {
        final r = await Future.wait([_api.orders(), _api.orders(history: true)]);
        open = r[0];
        history = r[1];
      }
      if (!mounted) return;
      setState(() {
        _account = me;
        _open = open;
        _history = history;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = PortalService.errorText(e, 'Không tải được dữ liệu');
        });
      }
    }
  }

  Future<void> _openOrder(int id) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PortalOrderDetailPage(orderId: id)));
    _load();
  }

  Future<void> _newOrder() async {
    final o = await Navigator.of(context).push<PortalOrder>(MaterialPageRoute(builder: (_) => const PortalOrderFormPage()));
    if (o != null) {
      await _load();
      if (mounted) _openOrder(o.id);
    }
  }

  void _menu() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) => Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          leading: const Icon(Icons.lock_reset_rounded),
          title: const Text('Đổi mật khẩu'),
          onTap: () {
            Navigator.pop(ctx);
            _changePassword();
          },
        ),
        ListTile(
          leading: const Icon(Icons.logout_rounded, color: FxTokens.red),
          title: const Text('Đăng xuất', style: TextStyle(color: FxTokens.red)),
          onTap: () {
            Navigator.pop(ctx);
            portalLogout(context);
          },
        ),
        SizedBox(height: 12.h),
      ]),
    );
  }

  Future<void> _changePassword() async {
    final oldPw = TextEditingController(), newPw = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đổi mật khẩu'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: oldPw, obscureText: true, decoration: const InputDecoration(labelText: 'Mật khẩu cũ')),
          TextField(controller: newPw, obscureText: true, decoration: const InputDecoration(labelText: 'Mật khẩu mới (≥ 6 ký tự)')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng')),
          FilledButton(
            onPressed: () async {
              try {
                final token = await _api.changePassword(oldPw.text, newPw.text);
                final prefs = await SharedPreferences.getInstance();
                await prefs.setString('access_token', token);
                if (ctx.mounted) Navigator.pop(ctx);
                messenger.showSnackBar(const SnackBar(content: Text('Đã đổi mật khẩu')));
              } catch (e) {
                messenger.showSnackBar(SnackBar(content: Text(PortalService.errorText(e)), backgroundColor: FxTokens.red));
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final a = _account;
    return AppUpdateWatcher(
      child: DefaultTabController(
        length: 2,
        child: Scaffold(
          backgroundColor: t.bg,
          appBar: AppBar(
            backgroundColor: t.bg,
            surfaceTintColor: Colors.transparent,
            automaticallyImplyLeading: false,
            title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Đặt bê tông', style: t.h2),
              if (a != null) Text(a.customerName ?? a.fullName, style: t.small),
            ]),
            actions: [IconButton(onPressed: _menu, icon: const Icon(Icons.account_circle_outlined), tooltip: 'Tài khoản')],
            bottom: a?.active == true ? const TabBar(tabs: [Tab(text: 'Đang đặt'), Tab(text: 'Lịch sử')]) : null,
          ),
          floatingActionButton: a?.active == true
              ? FloatingActionButton.extended(onPressed: _newOrder, icon: const Icon(Icons.add_rounded), label: const Text('Đặt bê tông'))
              : null,
          body: _loading
              ? const FxLoadingView()
              : a == null
                  ? FxEmpty(icon: Icons.error_outline_rounded, title: _error ?? 'Có lỗi', action: TextButton(onPressed: _load, child: const Text('Thử lại')))
                  : !a.active
                      ? RefreshIndicator(
                          onRefresh: _load,
                          child: ListView(padding: EdgeInsets.all(16.w), children: [
                            FxBanner(
                              title: 'Tài khoản đang chờ duyệt',
                              text: 'Nguyên Anh sẽ liên hệ số ${a.phone} để xác nhận. Duyệt xong bạn đặt bê tông ngay trên app.',
                              icon: Icons.hourglass_top_rounded,
                            ),
                          ]),
                        )
                      : TabBarView(children: [_list(t, _open, 'Chưa có đơn đang đặt'), _list(t, _history, 'Chưa có đơn cũ')]),
        ),
      ),
    );
  }

  Widget _list(FxTokens t, List<PortalOrder> list, String empty) => RefreshIndicator(
        onRefresh: _load,
        child: list.isEmpty
            ? ListView(children: [SizedBox(height: 60.h), FxEmpty(icon: Icons.inbox_outlined, title: empty)])
            : ListView.builder(
                padding: EdgeInsets.fromLTRB(14.w, 10.h, 14.w, 96.h),
                itemCount: list.length,
                itemBuilder: (_, i) => _card(t, list[i]),
              ),
      );

  Widget _card(FxTokens t, PortalOrder o) {
    final tone = _statusColor[o.status] ?? FxTokens.slate;
    return FxCard(
      margin: EdgeInsets.only(bottom: 8.h),
      padding: EdgeInsets.all(12.w),
      onTap: () => _openOrder(o.id),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${o.time ?? 'Chưa có giờ'} · ${dayLabel(o.pourDate)}', style: t.h3)),
          Text(fmtM3(o.volume), style: t.body.copyWith(fontWeight: FontWeight.w700)),
        ]),
        SizedBox(height: 2.h),
        Text([o.siteName, o.grade, if (o.pumpType != 'none') kPumpLabel[o.pumpType]].whereType<String>().join(' · '), style: t.small),
        SizedBox(height: 6.h),
        Row(children: [FxPill(label: o.statusLabel, tone: tone, dot: true), const Spacer(), Text(o.code, style: t.tiny)]),
      ]),
    );
  }
}

// ───────────── đặt đơn ─────────────

class PortalOrderFormPage extends StatefulWidget {
  const PortalOrderFormPage({super.key});
  @override
  State<PortalOrderFormPage> createState() => _PortalOrderFormPageState();
}

class _PortalOrderFormPageState extends State<PortalOrderFormPage> {
  final _api = PortalService.instance;
  PortalOptions? _opts;
  List<PortalSite> _sites = [];
  int? _siteId;
  bool _newSite = false;
  final _siteName = TextEditingController();
  final _siteAddress = TextEditingController();
  final _siteLatLng = TextEditingController();
  final _contact = TextEditingController();
  final _contactPhone = TextEditingController();
  DateTime _date = DateTime.now().add(const Duration(days: 1));
  String? _time;
  final _grade = TextEditingController();
  final _slump = TextEditingController();
  final _item = TextEditingController();
  final _volume = TextEditingController();
  String _pump = 'none';
  final _pumpLen = TextEditingController();
  final _note = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future.wait([_api.options(), _api.sites()]).then((r) {
      if (!mounted) return;
      setState(() {
        _opts = r[0] as PortalOptions;
        _sites = r[1] as List<PortalSite>;
        _newSite = _sites.isEmpty;
        _siteId = _sites.length == 1 ? _sites.first.id : null;
      });
    }).catchError((e) {
      if (mounted) setState(() => _error = PortalService.errorText(e));
    });
  }

  Future<void> _submit() async {
    String? err;
    if (!_newSite && _siteId == null) err = 'Chọn công trình';
    if (_newSite && (_siteName.text.trim().isEmpty || _siteAddress.text.trim().isEmpty)) err ??= 'Nhập tên và địa chỉ công trình';
    // booking minimum: công trình, KL dự kiến, cấu kiện; mác can be agreed with Nguyên Anh later
    final est = parseVolume(_volume.text);
    if (est == null || est < 0.5) err ??= 'Nhập KL dự kiến';
    if (_item.text.trim().isEmpty) err ??= 'Nhập cấu kiện';
    final ll = _siteLatLng.text.trim().isEmpty ? null : RegExp(r'(-?\d{1,2}\.\d+)\s*[,;\s]\s*(-?\d{1,3}\.\d+)').firstMatch(_siteLatLng.text);
    if (_newSite && _siteLatLng.text.trim().isNotEmpty && ll == null) err ??= 'Toạ độ dạng: 17.4681, 106.6223';
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    try {
      final o = await _api.create({
        if (!_newSite) 'site_id': _siteId,
        if (_newSite)
          'new_site': {
            'site_name': _siteName.text.trim(),
            'address': _siteAddress.text.trim(),
            'lat': ll == null ? null : double.parse(ll.group(1)!),
            'lng': ll == null ? null : double.parse(ll.group(2)!),
            'contact_name': v(_contact),
            'contact_phone': v(_contactPhone),
          },
        'pour_date': ymd(_date),
        'requested_time': _time,
        'concrete_grade': v(_grade),
        'slump': v(_slump),
        'pour_item': v(_item),
        'est_volume': parseVolume(_volume.text),
        'pump_type': _pump,
        'pump_length_m': _pump == 'none' ? null : parseVolume(_pumpLen.text),
        'note': v(_note),
      });
      if (!mounted) return;
      showSalesSnack(context, 'Đã gửi đơn ${o.code}, chờ Nguyên Anh xác nhận');
      Navigator.of(context).pop(o);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = PortalService.errorText(e);
        });
      }
    }
  }

  Widget _chips(TextEditingController c, List<String> options) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.only(bottom: 10.h),
        child: Row(
          children: options
              .map((o) => Padding(
                    padding: EdgeInsets.only(right: 6.w),
                    child: ChoiceChip(label: Text(o), selected: c.text == o, onSelected: (_) => setState(() => c.text = o)),
                  ))
              .toList(),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final opts = _opts;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(backgroundColor: t.bg, surfaceTintColor: Colors.transparent, title: Text('Đặt bê tông', style: t.h2)),
      body: opts == null
          ? (_error != null ? FxEmpty(icon: Icons.error_outline_rounded, title: _error!) : const FxLoadingView())
          : ListView(
              padding: EdgeInsets.fromLTRB(14.w, 4.h, 14.w, 24.h),
              children: [
                FxCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Công trình', style: t.h3),
                    SizedBox(height: 10.h),
                    if (_sites.isNotEmpty && !_newSite)
                      Padding(
                        padding: EdgeInsets.only(bottom: 6.h),
                        child: DropdownButtonFormField<int>(
                          initialValue: _siteId,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Chọn công trình', border: OutlineInputBorder(), isDense: true),
                          items: _sites
                              .map((s) => DropdownMenuItem(value: s.id, child: Text('${s.name}${s.address != null ? ' · ${s.address}' : ''}', overflow: TextOverflow.ellipsis)))
                              .toList(),
                          onChanged: (v) => setState(() => _siteId = v),
                        ),
                      ),
                    if (_sites.isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => setState(() => _newSite = !_newSite),
                          icon: Icon(_newSite ? Icons.list_rounded : Icons.add_location_alt_rounded, size: 18),
                          label: Text(_newSite ? 'Chọn công trình đã có' : 'Công trình mới'),
                        ),
                      ),
                    if (_newSite) ...[
                      salesTextField(_siteName, 'Tên công trình', hint: 'Nhà anh Nam'),
                      salesTextField(_siteAddress, 'Địa chỉ đổ'),
                      salesTextField(_siteLatLng, 'Toạ độ (nếu có)', hint: 'Dán từ Google Maps: 17.4681, 106.6223'),
                      salesTextField(_contact, 'Người nhận tại công trình'),
                      salesTextField(_contactPhone, 'SĐT người nhận', keyboard: TextInputType.phone),
                    ],
                  ]),
                ),
                FxCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Ngày giờ đổ', style: t.h3),
                    SizedBox(height: 10.h),
                    SalesPickField(
                      label: 'Ngày đổ',
                      value: dayLabel(ymd(_date)),
                      icon: Icons.event_rounded,
                      onTap: () async {
                        final d = await pickSalesDate(context, _date);
                        if (d != null) setState(() => _date = d);
                      },
                    ),
                    SalesPickField(
                      label: 'Giờ mong muốn',
                      value: _time ?? 'Chưa chọn (Nguyên Anh xếp giờ)',
                      icon: Icons.schedule_rounded,
                      onTap: () async {
                        final tm = await pickSalesTime(context, _time);
                        if (tm != null) {
                          setState(() => _time = '${tm.hour.toString().padLeft(2, '0')}:${tm.minute.toString().padLeft(2, '0')}');
                        }
                      },
                    ),
                    Text('Báo khối lượng chậm nhất ${opts.confirmLeadMinutes ~/ 60} tiếng trước giờ đổ.', style: t.small),
                  ]),
                ),
                FxCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text('Bê tông', style: t.h3),
                    SizedBox(height: 10.h),
                    salesTextField(_grade, 'Mác'),
                    _chips(_grade, opts.grades),
                    salesTextField(_slump, 'Độ sụt'),
                    _chips(_slump, opts.slumps),
                    salesTextField(_item, 'Cấu kiện'),
                    _chips(_item, opts.pourItems),
                    salesTextField(_volume, 'Khối lượng dự kiến (m³)', keyboard: const TextInputType.numberWithOptions(decimal: true)),
                    Padding(
                      padding: EdgeInsets.only(bottom: 10.h),
                      child: SalesChoiceGroup<String>(
                        options: kPumpLabel.entries.map((e) => (e.key, e.value)).toList(),
                        value: _pump,
                        onChanged: (v) => setState(() => _pump = v),
                      ),
                    ),
                    if (_pump != 'none') salesTextField(_pumpLen, 'Chiều dài bơm cần (m)', keyboard: TextInputType.number),
                    salesTextField(_note, 'Ghi chú', hint: 'Đường vào, giờ cấm tải…', maxLines: 3),
                  ]),
                ),
                if (_error != null)
                  Padding(padding: EdgeInsets.only(bottom: 8.h), child: Text(_error!, style: TextStyle(color: FxTokens.red, fontSize: 13.sp))),
              ],
            ),
      bottomNavigationBar: opts == null
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 10.h),
                child: FilledButton(onPressed: _busy ? null : _submit, child: Text(_busy ? 'Đang gửi…' : 'Gửi đơn')),
              ),
            ),
    );
  }
}

// ───────────── chi tiết đơn ─────────────

class PortalOrderDetailPage extends StatefulWidget {
  final int orderId;
  const PortalOrderDetailPage({super.key, required this.orderId});
  @override
  State<PortalOrderDetailPage> createState() => _PortalOrderDetailPageState();
}

class _PortalOrderDetailPageState extends State<PortalOrderDetailPage> {
  final _api = PortalService.instance;
  PortalOrder? _o;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    SalesSignals.instance.addListener(_load);
  }

  @override
  void dispose() {
    SalesSignals.instance.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final o = await _api.order(widget.orderId);
      if (mounted) setState(() => _o = o);
    } catch (e) {
      if (mounted) setState(() => _error = PortalService.errorText(e, 'Không tải được đơn'));
    }
  }

  Future<void> _volume(PortalOrder o) async {
    final c = TextEditingController(text: o.estVolume == null ? '' : fmtNum(o.estVolume).replaceAll('.', ''));
    final r = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Báo khối lượng'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Khối lượng (m³)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng')),
          FilledButton(onPressed: () => Navigator.pop(ctx, parseVolume(c.text)), child: const Text('Gửi')),
        ],
      ),
    );
    if (r == null) return;
    try {
      final n = await _api.updateVolume(o.id, r, o.version);
      if (mounted) {
        setState(() => _o = n);
        showSalesSnack(context, 'Đã báo khối lượng ${fmtM3(r)}');
      }
    } catch (e) {
      if (mounted) showSalesSnack(context, PortalService.errorText(e), error: true);
      _load();
    }
  }

  Future<void> _cancel(PortalOrder o) async {
    final c = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Huỷ đơn?'),
        content: TextField(controller: c, decoration: const InputDecoration(labelText: 'Lý do')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Không')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: FxTokens.red),
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Huỷ đơn'),
          ),
        ],
      ),
    );
    if (reason == null) return;
    if (reason.isEmpty) {
      if (mounted) showSalesSnack(context, 'Nhập lý do huỷ', error: true);
      return;
    }
    try {
      final n = await _api.cancel(o.id, reason, o.version);
      if (mounted) setState(() => _o = n);
    } catch (e) {
      if (mounted) showSalesSnack(context, PortalService.errorText(e), error: true);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final o = _o;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(backgroundColor: t.bg, surfaceTintColor: Colors.transparent, title: Text(o?.code ?? 'Đơn', style: t.h2)),
      body: o == null
          ? (_error != null ? FxEmpty(icon: Icons.error_outline_rounded, title: _error!) : const FxLoadingView())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: EdgeInsets.fromLTRB(14.w, 4.h, 14.w, 100.h), children: [
                FxCard(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    FxPill(label: o.statusLabel, tone: _statusColor[o.status] ?? FxTokens.slate, dot: true),
                    SizedBox(height: 8.h),
                    Text('${o.time ?? 'Chưa có giờ'} · ${dayLabel(o.pourDate)}', style: t.h1.copyWith(fontSize: 18.sp)),
                    if (o.approvedTime == null && o.requestedTime != null) Text('Giờ bạn muốn, chờ Nguyên Anh xác nhận', style: t.small),
                    if (o.approvedTime != null && o.requestedTime != null && o.approvedTime != o.requestedTime)
                      Text('Bạn muốn ${o.requestedTime}, Nguyên Anh xếp ${o.approvedTime}', style: t.small),
                    if (o.statusReason != null) Padding(padding: EdgeInsets.only(top: 6.h), child: Text(o.statusReason!, style: t.small)),
                  ]),
                ),
                FxCard(
                  child: Column(children: [
                    SalesInfoRow('Công trình', [o.siteName, o.siteAddress].whereType<String>().join(' · ')),
                    SalesInfoRow('Mác', [o.grade, if (o.slump != null) 'sụt ${o.slump}'].join(' · ')),
                    SalesInfoRow('Cấu kiện', o.pourItem),
                    SalesInfoRow('KL dự kiến', fmtM3(o.estVolume)),
                    if (o.confirmedVolume != null) SalesInfoRow('KL chốt', fmtM3(o.confirmedVolume)),
                    if (o.actualVolume != null)
                      SalesInfoRow('Đã giao', '${fmtM3(o.actualVolume)}${o.deliveredTrips > 0 ? ' · ${o.deliveredTrips} chuyến' : ''}'),
                    if (o.confirmDeadline != null && o.canUpdateVolume) SalesInfoRow('Hạn báo KL', fmtDateTime(o.confirmDeadline)),
                    SalesInfoRow('Bơm', '${kPumpLabel[o.pumpType] ?? o.pumpType}${o.pumpLengthM != null ? ' · ${fmtNum(o.pumpLengthM)} m' : ''}'),
                    if (o.pumpPlates.isNotEmpty) SalesInfoRow('Xe bơm', o.pumpPlates.join(', ')),
                    if (o.mixerPlates.isNotEmpty) SalesInfoRow('Xe trộn', o.mixerPlates.join(', ')),
                    if (o.salesContact != null) SalesInfoRow('Nhân viên', o.salesContact),
                    if (o.note != null) SalesInfoRow('Ghi chú', o.note),
                  ]),
                ),
                if (o.timeline.isNotEmpty)
                  FxCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Diễn biến', style: t.h3),
                      SizedBox(height: 8.h),
                      ...o.timeline.map((l) => Padding(
                            padding: EdgeInsets.only(bottom: 8.h),
                            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Container(
                                margin: EdgeInsets.only(top: 5.h, right: 10.w),
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(color: l.byCustomer ? FxTokens.slate : FxTokens.blue, shape: BoxShape.circle),
                              ),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text('${l.label}${l.byCustomer ? ' (bạn)' : ''}', style: t.body.copyWith(fontWeight: FontWeight.w600)),
                                  Text(fmtDateTime(l.at), style: t.tiny),
                                  if (l.reason != null) Text(l.reason!, style: t.small),
                                ]),
                              ),
                            ]),
                          )),
                    ]),
                  ),
                Text('Cần đổi giờ, đổi mác hay huỷ đơn đã xác nhận: gọi nhân viên kinh doanh.', style: t.small, textAlign: TextAlign.center),
              ]),
            ),
      bottomNavigationBar: o == null || (!o.canUpdateVolume && !o.canCancel)
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 10.h),
                child: Row(children: [
                  if (o.canUpdateVolume)
                    Expanded(child: FilledButton.icon(onPressed: () => _volume(o), icon: const Icon(Icons.straighten_rounded, size: 18), label: const Text('Báo khối lượng'))),
                  if (o.canUpdateVolume && o.canCancel) SizedBox(width: 10.w),
                  if (o.canCancel)
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: FxTokens.red),
                      onPressed: () => _cancel(o),
                      child: const Text('Huỷ đơn'),
                    ),
                ]),
              ),
            ),
    );
  }
}
