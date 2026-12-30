import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_extra.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

/// "Khách hàng & công trình": searchable list; detail with sites.
class SalesCustomersTab extends StatefulWidget {
  final SalesPerms perms;
  const SalesCustomersTab({super.key, required this.perms});

  @override
  State<SalesCustomersTab> createState() => _SalesCustomersTabState();
}

class _SalesCustomersTabState extends State<SalesCustomersTab> with AutomaticKeepAliveClientMixin {
  final _api = SalesService.instance;
  String _q = '';
  String? _type;
  int _page = 1;
  int _total = 0;
  final List<SalesCustomer> _items = [];
  bool _loading = true;
  bool _more = false;
  String? _error;
  Timer? _debounce;
  String _view = 'customers';
  int _pending = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.perms.approveAccount) {
      _api.portalAccounts(status: 'pending').then((r) {
        if (mounted) setState(() => _pending = r.pending);
      }).catchError((_) {});
    }
  }

  Widget _viewSwitch() => Padding(
        padding: EdgeInsets.only(bottom: 8.h),
        child: FxSegmented<String>(
          dense: true,
          segments: [
            const FxSegment('customers', 'Khách hàng'),
            FxSegment('accounts', _pending > 0 ? 'Tài khoản app ($_pending)' : 'Tài khoản app'),
          ],
          value: _view,
          onChanged: (v) => setState(() => _view = v),
        ),
      );

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool next = false}) async {
    if (next) {
      if (_more || _items.length >= _total) return;
      setState(() => _more = true);
    } else {
      setState(() => _loading = true);
    }
    final page = next ? _page + 1 : 1;
    try {
      final r = await _api.customers(q: _q, type: _type, page: page);
      if (!mounted) return;
      setState(() {
        if (!next) _items.clear();
        _items.addAll(r.items);
        _total = r.total;
        _page = page;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = SalesService.errorText(e, 'Không tải được khách hàng'));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _more = false;
        });
      }
    }
  }

  Future<void> _open(int? id) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => SalesCustomerPage(customerId: id, perms: widget.perms)),
    );
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = FxTokens.of(context);
    if (_view == 'accounts') {
      return Scaffold(
        backgroundColor: t.bg,
        body: Column(children: [
          Padding(padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 0), child: _viewSwitch()),
          Expanded(child: PortalAccountsView(onPending: (n) => setState(() => _pending = n))),
        ]),
      );
    }
    return Scaffold(
      backgroundColor: t.bg,
      floatingActionButton: widget.perms.createCustomer
          ? FloatingActionButton.extended(
              heroTag: 'sales-customer-create',
              onPressed: () => _open(null),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Thêm khách'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n.metrics.pixels > n.metrics.maxScrollExtent - 300) _load(next: true);
            return false;
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 96.h),
            children: [
              if (widget.perms.approveAccount) _viewSwitch(),
              FxSearchField(
                hint: 'Tên, SĐT, MST, công trình',
                onChanged: (v) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 400), () {
                    _q = v;
                    _load();
                  });
                },
              ),
              SizedBox(height: 8.h),
              FxSegmented<String?>(
                dense: true,
                segments: const [FxSegment(null, 'Tất cả'), FxSegment('business', 'Doanh nghiệp'), FxSegment('individual', 'Cá nhân')],
                value: _type,
                onChanged: (v) {
                  setState(() => _type = v);
                  _load();
                },
              ),
              SizedBox(height: 10.h),
              if (_loading && _items.isEmpty)
                const SalesLoading()
              else if (_error != null && _items.isEmpty)
                FxEmpty(icon: Icons.error_outline_rounded, title: _error!)
              else if (_items.isEmpty)
                const FxEmpty(icon: Icons.people_outline_rounded, title: 'Chưa có khách hàng')
              else ...[
                Padding(padding: EdgeInsets.only(bottom: 6.h), child: Text('$_total khách', style: t.small)),
                ..._items.map((c) => FxCard(
                      margin: EdgeInsets.only(bottom: 8.h),
                      padding: EdgeInsets.all(12.w),
                      onTap: () => _open(c.id),
                      child: Row(children: [
                        FxIconBadge(
                          icon: c.type == 'individual' ? Icons.person_rounded : Icons.business_rounded,
                          tone: c.type == 'individual' ? FxTokens.violet : FxTokens.blue,
                        ),
                        SizedBox(width: 10.w),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(c.name, style: t.h3, maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text(
                              [
                                c.phone,
                                '${c.siteCount} công trình',
                                if (c.openOrders > 0) '${c.openOrders} đơn mở',
                                if (c.lastPourDate != null) 'đổ ${ddmmyyyy(c.lastPourDate)}',
                              ].whereType<String>().join(' · '),
                              style: t.small,
                            ),
                          ]),
                        ),
                        if (!c.isActive) const FxPill(label: 'Ngưng', tone: FxTokens.slate),
                      ]),
                    )),
                if (_more) const Padding(padding: EdgeInsets.all(12), child: Center(child: CircularProgressIndicator())),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Customer detail / new customer, with the list of sites (add, edit, delete).
class SalesCustomerPage extends StatefulWidget {
  final int? customerId;
  final SalesPerms perms;
  const SalesCustomerPage({super.key, required this.customerId, required this.perms});

  @override
  State<SalesCustomerPage> createState() => _SalesCustomerPageState();
}

class _SalesCustomerPageState extends State<SalesCustomerPage> {
  final _api = SalesService.instance;
  SalesCustomer? _c;
  SalesMeta? _meta;
  bool _loading = true;
  bool _saving = false;
  bool _changed = false;
  String? _error;

  String _type = 'business';
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _tax = TextEditingController();
  final _address = TextEditingController();
  final _contact = TextEditingController();
  final _note = TextEditingController();
  int? _salesUserId;
  List<int> _approvers = const [];
  bool _active = true;

  bool get _isNew => widget.customerId == null;
  bool get _canEdit => _isNew ? widget.perms.createCustomer : widget.perms.updateCustomer;
  bool get _canSites => widget.perms.createCustomer || widget.perms.updateCustomer;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final meta = await _api.meta();
      SalesCustomer? c;
      if (!_isNew) c = await _api.customer(widget.customerId!);
      if (!mounted) return;
      setState(() {
        _meta = meta;
        _c = c;
        if (c != null) {
          _type = c.type;
          _name.text = c.name;
          _phone.text = c.phone ?? '';
          _tax.text = c.taxCode ?? '';
          _address.text = c.address ?? '';
          _contact.text = c.contactName ?? '';
          _note.text = c.note ?? '';
          _salesUserId = c.salesUserId;
          _approvers = c.approverIds;
          _active = c.isActive;
        }
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = SalesService.errorText(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Nhập tên khách');
      return;
    }
    String? v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final body = {
      'customer_type': _type,
      'customer_name': _name.text.trim(),
      'phone': v(_phone),
      'tax_code': v(_tax),
      'address': v(_address),
      'contact_name': v(_contact),
      'note': v(_note),
      'sales_user_id': _salesUserId,
      'approver_ids': _approvers,
      if (!_isNew) 'is_active': _active,
    };
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_isNew) {
        final c = await _api.createCustomer(body);
        if (!mounted) return;
        showSalesSnack(context, 'Đã thêm khách hàng');
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => SalesCustomerPage(customerId: c.id, perms: widget.perms)),
        );
        return;
      }
      final c = await _api.updateCustomer(_c!.id, body);
      if (!mounted) return;
      setState(() {
        _c = c;
        _changed = true;
      });
      showSalesSnack(context, 'Đã lưu');
    } catch (e) {
      if (mounted) setState(() => _error = SalesService.errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá khách hàng?'),
        content: Text(_c!.name),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Đóng')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: FxTokens.red), onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.deleteCustomer(_c!.id);
      if (!mounted) return;
      showSalesSnack(context, 'Đã xoá khách hàng');
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showSalesSnack(context, SalesService.errorText(e), error: true);
    }
  }

  Future<void> _editSite(SalesSite? s) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _SiteSheet(customerId: _c!.id, site: s, canDelete: widget.perms.deleteCustomer),
    );
    if (saved == true) {
      _changed = true;
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final c = _c;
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
          title: Text(_isNew ? 'Thêm khách hàng' : (c?.name ?? 'Khách hàng'), style: t.h2),
          actions: [
            if (!_isNew && c != null && widget.perms.deleteCustomer)
              IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded), tooltip: 'Xoá'),
          ],
        ),
        body: _loading
            ? const FxLoadingView()
            : ListView(
                padding: EdgeInsets.fromLTRB(14.w, 4.h, 14.w, 24.h),
                children: [
                  if (c != null)
                    FxCard(
                      child: Row(children: [
                        Expanded(child: FxKpiMini(label: 'Đơn', value: '${c.statOrders ?? 0}')),
                        Expanded(child: FxKpiMini(label: 'Đang mở', value: '${c.openOrders}')),
                        Expanded(child: FxKpiMini(label: 'Đã giao', value: fmtM3(c.statDeliveredM3 ?? 0))),
                      ]),
                    ),
                  FxCard(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      SalesChoiceGroup<String>(
                        options: const [('business', 'Doanh nghiệp'), ('individual', 'Cá nhân')],
                        value: _type,
                        onChanged: _canEdit ? (v) => setState(() => _type = v) : null,
                      ),
                      SizedBox(height: 12.h),
                      _field(_name, 'Tên khách'),
                      _field(_phone, 'SĐT', keyboard: TextInputType.phone,
                          trailing: c?.phone == null ? null : () => launchUrl(Uri.parse('tel:${c!.phone}'))),
                      if (_type == 'business') _field(_tax, 'Mã số thuế'),
                      _field(_address, 'Địa chỉ'),
                      _field(_contact, 'Người liên hệ'),
                      Padding(
                        padding: EdgeInsets.only(bottom: 10.h),
                        child: DropdownButtonFormField<int?>(
                          initialValue: (_meta?.users.any((u) => u.id == _salesUserId) ?? false) ? _salesUserId : null,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'NV phụ trách', border: OutlineInputBorder(), isDense: true),
                          items: [
                            const DropdownMenuItem<int?>(value: null, child: Text('Chưa chọn')),
                            ...?_meta?.users.map((u) => DropdownMenuItem<int?>(value: u.id, child: Text(u.name))),
                          ],
                          onChanged: _canEdit ? (v) => setState(() => _salesUserId = v) : null,
                        ),
                      ),
                      // đơn của khách chờ duyệt giờ / sắp hạn chốt → báo những người này
                      Padding(
                        padding: EdgeInsets.only(bottom: 10.h),
                        child: SalesUsersField(
                          label: 'Người duyệt',
                          emptyText: 'Theo mặc định',
                          options: _meta?.approvers ?? const [],
                          value: _approvers,
                          onChanged: _canEdit ? (v) => setState(() => _approvers = v) : null,
                        ),
                      ),
                      _field(_note, 'Ghi chú', maxLines: 3),
                      if (!_isNew)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Đang giao dịch'),
                          value: _active,
                          onChanged: _canEdit ? (v) => setState(() => _active = v) : null,
                        ),
                      if (_error != null)
                        Padding(
                          padding: EdgeInsets.only(bottom: 8.h),
                          child: Text(_error!, style: TextStyle(color: FxTokens.red, fontSize: 12.5.sp)),
                        ),
                      if (_canEdit)
                        FilledButton(
                          onPressed: _saving ? null : _save,
                          child: Text(_saving ? 'Đang lưu…' : (_isNew ? 'Thêm khách' : 'Lưu')),
                        ),
                    ]),
                  ),
                  if (c != null) ...[
                    Row(children: [
                      Expanded(child: Text('Công trình (${c.sites.length})', style: t.h3)),
                      if (_canSites)
                        TextButton.icon(onPressed: () => _editSite(null), icon: const Icon(Icons.add_rounded), label: const Text('Thêm')),
                    ]),
                    SizedBox(height: 6.h),
                    if (c.sites.isEmpty) Text('Chưa có công trình', style: t.small),
                    ...c.sites.map((s) => FxCard(
                          margin: EdgeInsets.only(bottom: 8.h),
                          padding: EdgeInsets.all(12.w),
                          onTap: _canSites ? () => _editSite(s) : null,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text(s.name, style: t.h3)),
                              if (!s.isActive) const FxPill(label: 'Ngưng', tone: FxTokens.slate),
                              if (s.lat != null && s.lng != null)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.map_outlined, size: 20),
                                  onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps?q=${s.lat},${s.lng}'),
                                      mode: LaunchMode.externalApplication),
                                ),
                            ]),
                            if (s.address != null) Text(s.address!, style: t.small),
                            if (s.contactName != null || s.contactPhone != null)
                              Text([s.contactName, s.contactPhone].whereType<String>().join(' · '), style: t.small),
                          ]),
                        )),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {TextInputType? keyboard, int maxLines = 1, VoidCallback? trailing}) => Padding(
        padding: EdgeInsets.only(bottom: 10.h),
        child: TextField(
          controller: c,
          readOnly: !_canEdit,
          keyboardType: keyboard,
          maxLines: maxLines,
          minLines: 1,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: trailing == null ? null : IconButton(icon: const Icon(Icons.call_rounded, size: 18), onPressed: trailing),
          ),
        ),
      );
}

/// Small figure + label (customer stats).
class FxKpiMini extends StatelessWidget {
  final String label;
  final String value;
  const FxKpiMini({super.key, required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return Column(children: [Text(value, style: t.num(16.sp)), Text(label, style: t.tiny)]);
  }
}

/// "17.4681, 106.6223" pasted from Google Maps.
(double, double)? parseLatLng(String text) {
  final m = RegExp(r'(-?\d{1,2}\.\d+)\s*[,;\s]\s*(-?\d{1,3}\.\d+)').firstMatch(text);
  return m == null ? null : (double.parse(m.group(1)!), double.parse(m.group(2)!));
}

class _SiteSheet extends StatefulWidget {
  final int customerId;
  final SalesSite? site;
  final bool canDelete;
  const _SiteSheet({required this.customerId, required this.site, required this.canDelete});

  @override
  State<_SiteSheet> createState() => _SiteSheetState();
}

class _SiteSheetState extends State<_SiteSheet> {
  final _api = SalesService.instance;
  late final _name = TextEditingController(text: widget.site?.name ?? '');
  late final _address = TextEditingController(text: widget.site?.address ?? '');
  late final _latlng = TextEditingController(
      text: widget.site?.lat != null && widget.site?.lng != null ? '${widget.site!.lat}, ${widget.site!.lng}' : '');
  late final _contact = TextEditingController(text: widget.site?.contactName ?? '');
  late final _contactPhone = TextEditingController(text: widget.site?.contactPhone ?? '');
  late final _note = TextEditingController(text: widget.site?.note ?? '');
  late bool _active = widget.site?.isActive ?? true;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Nhập tên công trình');
      return;
    }
    final ll = _latlng.text.trim().isEmpty ? null : parseLatLng(_latlng.text);
    if (_latlng.text.trim().isNotEmpty && ll == null) {
      setState(() => _error = 'Toạ độ dạng: 17.4681, 106.6223');
      return;
    }
    String? v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final body = {
      'site_name': _name.text.trim(),
      'address': v(_address),
      'lat': ll?.$1,
      'lng': ll?.$2,
      'contact_name': v(_contact),
      'contact_phone': v(_contactPhone),
      'note': v(_note),
      if (widget.site != null) 'is_active': _active,
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (widget.site == null) {
        await _api.createSite({...body, 'customer_id': widget.customerId});
      } else {
        await _api.updateSite(widget.site!.id, body);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = SalesService.errorText(e);
        });
      }
    }
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    try {
      await _api.deleteSite(widget.site!.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = SalesService.errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(widget.site == null ? 'Thêm công trình' : 'Sửa công trình', style: t.h2),
          SizedBox(height: 12.h),
          salesTextField(_name, 'Tên công trình'),
          salesTextField(_address, 'Địa chỉ'),
          salesTextField(_latlng, 'Toạ độ', hint: 'Dán từ Google Maps: 17.4681, 106.6223'),
          salesTextField(_contact, 'Người nhận'),
          salesTextField(_contactPhone, 'SĐT người nhận', keyboard: TextInputType.phone),
          salesTextField(_note, 'Ghi chú', maxLines: 2),
          if (widget.site != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Đang thi công'),
              value: _active,
              onChanged: (v) => setState(() => _active = v),
            ),
          if (_error != null) Text(_error!, style: TextStyle(color: FxTokens.red, fontSize: 12.5.sp)),
          SizedBox(height: 12.h),
          Row(children: [
            if (widget.site != null && widget.canDelete) ...[
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: FxTokens.red),
                onPressed: _busy ? null : _delete,
                child: const Text('Xoá'),
              ),
              SizedBox(width: 10.w),
            ],
            Expanded(child: FilledButton(onPressed: _busy ? null : _save, child: const Text('Lưu'))),
          ]),
        ]),
      ),
    );
  }
}
