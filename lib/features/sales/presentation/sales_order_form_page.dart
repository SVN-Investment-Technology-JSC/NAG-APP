import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_pump_alts.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

/// "Nhận lịch đổ" (new order) and "Sửa đơn". Same rules as the web form:
///  * the time can be typed only with "Đề xuất giờ" or "Duyệt giờ"; "Duyệt giờ luôn" needs "Duyệt giờ";
///  * an approved order changes its time with the Duyệt / đổi giờ action, not here;
///  * a confirmed order: volume, date, time and the rest, with a reason (production re-checks it).
class SalesOrderFormPage extends StatefulWidget {
  final SalesPerms perms;
  final SalesOrder? order;
  final DateTime? defaultDate;
  const SalesOrderFormPage({super.key, required this.perms, this.order, this.defaultDate});

  @override
  State<SalesOrderFormPage> createState() => _SalesOrderFormPageState();
}

class _SalesOrderFormPageState extends State<SalesOrderFormPage> {
  final _api = SalesService.instance;
  SalesMeta? _meta;
  bool _saving = false;
  String? _error;

  // customer / site
  CustomerOption? _customer;
  bool _newCustomer = false;
  final _ncName = TextEditingController();
  final _ncPhone = TextEditingController();
  String _ncType = 'business';
  int? _siteId;
  bool _newSite = false;
  final _nsName = TextEditingController();
  final _nsAddress = TextEditingController();

  // schedule
  late DateTime _date;
  String? _time;
  bool _approveNow = false;
  final List<({String date, String time})> _alts = [];

  // concrete
  final _grade = TextEditingController();
  final _slump = TextEditingController();
  final _item = TextEditingController();
  final _est = TextEditingController();
  final _confirmed = TextEditingController();
  final _pumpOpt = TextEditingController(text: 'Xả');
  final _pumpLen = TextEditingController();
  final _age = TextEditingController();
  bool _sample = false;
  final _contractor = TextEditingController();
  final _ward = TextEditingController();
  final _price = TextEditingController();
  int? _stationId;
  String _channel = 'phone';
  int? _salesUserId;
  int? _marketUserId;
  final _note = TextEditingController();
  final _reason = TextEditingController();

  SalesOrder? get _o => widget.order;
  bool get _editing => _o != null;
  bool get _approved => _o?.status == 'approved';
  bool get _afterConfirm => ['confirmed', 'in_progress'].contains(_o?.status);
  SalesPerms get p => widget.perms;
  bool get _timeLocked => _editing && (_approved || (!_afterConfirm && !p.propose && !p.approve));
  bool get _canPickTime => _editing ? !_timeLocked : (p.propose || p.approve);
  bool get _canCreateCustomer => p.createCustomer;
  bool get _canCreateSite => p.createCustomer || p.updateCustomer;

  String _n(double? v) => v == null ? '' : fmtNum(v).replaceAll('.', '');
  bool get _noPump => RegExp(r'^(xả|không|đổ thẳng)', caseSensitive: false).hasMatch(_pumpOpt.text.trim()) || _pumpOpt.text.trim().isEmpty;

  @override
  void initState() {
    super.initState();
    final o = _o;
    if (o != null) {
      _date = parseYmd(o.pourDate);
      _time = _afterConfirm ? (o.approvedTime ?? o.proposedTime) : (o.status == 'approved' ? o.approvedTime : o.proposedTime);
      _alts.addAll(o.proposedAlts);
      _customer = CustomerOption(o.customerId, o.customerType, o.customerName, o.customerPhone, const []);
      _siteId = o.siteId;
      _grade.text = o.grade;
      _slump.text = o.slump ?? '';
      _item.text = o.pourItem ?? '';
      _est.text = _n(o.estVolume);
      _confirmed.text = _n(o.confirmedVolume);
      _pumpOpt.text = o.pumpLabel;
      _age.text = o.strengthAge ?? '';
      _sample = o.castingSample;
      _contractor.text = o.contractor ?? '';
      _ward.text = o.ward ?? '';
      _price.text = o.unitPrice == null ? '' : NumberFormat('#,##0', 'vi_VN').format(o.unitPrice);
      _pumpLen.text = _n(o.pumpLengthM);
      _stationId = o.stationId;
      _channel = o.channel;
      _salesUserId = o.salesUserId;
      _marketUserId = o.marketUserId;
      _note.text = o.note ?? '';
      // sites of the current customer
      _api.customerOptions(ids: [o.customerId]).then((l) {
        if (mounted && l.isNotEmpty) setState(() => _customer = l.first);
      }).catchError((_) {});
    } else {
      final now = DateTime.now();
      _date = widget.defaultDate ?? DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    }
    _pumpOpt.addListener(() {
      if (mounted) setState(() {});
    });
    _api.meta().then((m) {
      if (mounted) setState(() => _meta = m);
    }).catchError((e) {
      if (mounted) setState(() => _error = SalesService.errorText(e));
    });
  }

  Future<void> _pickCustomer() async {
    final c = await showModalBottomSheet<CustomerOption>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const _CustomerPicker(),
    );
    if (c != null) {
      setState(() {
        _customer = c;
        _newCustomer = false;
        _siteId = c.sites.length == 1 ? c.sites.first.id : null;
        _newSite = false;
      });
    }
  }

  String? _validate() {
    if (!_editing && !_newCustomer && _customer == null) return 'Chọn khách hàng';
    if (_newCustomer && _ncName.text.trim().isEmpty) return 'Nhập tên khách mới';
    // booking minimum: khách hàng, công trình, KL dự kiến, cấu kiện; mác, sụt, bơm… can come later
    if (_newSite || _newCustomer) {
      if (_nsName.text.trim().isEmpty) return 'Nhập tên công trình';
    } else if (_siteId == null) {
      return 'Chọn công trình';
    }
    if (_item.text.trim().isEmpty) return 'Nhập cấu kiện';
    if (!_afterConfirm) {
      final est = parseVolume(_est.text);
      if (est == null || est < 0.5) return 'Nhập KL dự kiến';
    }
    if (_afterConfirm) {
      if (_time == null) return 'Chọn giờ đổ';
      final v = parseVolume(_confirmed.text);
      if (v == null || v < 0.5) return 'Nhập khối lượng chốt';
      if (_reason.text.trim().isEmpty) return 'Đơn đã chốt: nhập lý do sửa';
    }
    if (_approveNow && _time == null) return 'Chọn giờ để duyệt luôn';
    return null;
  }

  Future<void> _save() async {
    final err = _validate();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final body = <String, dynamic>{
      'concrete_grade': _grade.text.trim().isEmpty ? null : _grade.text.trim(),
      'slump': _slump.text.trim().isEmpty ? null : _slump.text.trim(),
      'pour_item': _item.text.trim().isEmpty ? null : _item.text.trim(),
      'est_volume': parseVolume(_est.text),
      'pump_option': _pumpOpt.text.trim().isEmpty ? null : _pumpOpt.text.trim(),
      'pump_length_m': _noPump ? null : parseVolume(_pumpLen.text),
      'strength_age': _age.text.trim().isEmpty ? null : _age.text.trim(),
      'casting_sample': _sample,
      'contractor': _contractor.text.trim().isEmpty ? null : _contractor.text.trim(),
      'ward': _ward.text.trim().isEmpty ? null : _ward.text.trim(),
      if (p.price) 'unit_price': _price.text.replaceAll(RegExp(r'\D'), '').isEmpty ? null : int.parse(_price.text.replaceAll(RegExp(r'\D'), '')),
      'station_id': _stationId,
      'channel': _channel,
      'sales_user_id': _salesUserId,
      if (p.viewAll) 'market_user_id': _marketUserId,
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
    };
    if (_newCustomer) {
      body['new_customer'] = {
        'customer_name': _ncName.text.trim(),
        'phone': _ncPhone.text.trim().isEmpty ? null : _ncPhone.text.trim(),
        'customer_type': _ncType,
      };
    } else {
      body['customer_id'] = _customer?.id;
    }
    if (_newSite || _newCustomer) {
      if (_nsName.text.trim().isNotEmpty) {
        body['new_site'] = {
          'site_name': _nsName.text.trim(),
          'address': _nsAddress.text.trim().isEmpty ? null : _nsAddress.text.trim(),
        };
      }
    } else {
      body['site_id'] = _siteId;
    }
    final day = ymd(_date);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      SalesOrder saved;
      if (!_editing) {
        saved = await _api.createOrder({
          ...body,
          'pour_date': day,
          'proposed_time': (p.propose || p.approve) ? _time : null,
          if (_time != null && !_approveNow) 'proposed_alts': altsJson(_alts),
          'approve_now': _approveNow,
        });
        if (mounted) showSalesSnack(context, 'Đã nhận lịch ${saved.code}');
      } else {
        final patch = {...body, 'version': _o!.version};
        if (_afterConfirm) {
          patch['pour_date'] = day;
          patch['approved_time'] = _time;
          patch['confirmed_volume'] = parseVolume(_confirmed.text);
          patch['reason'] = _reason.text.trim();
          patch.remove('customer_id');
          patch.remove('est_volume'); // after chốt the form shows KL chốt; an old order without KL dự kiến still saves
        } else if (!_approved && (p.propose || p.approve)) {
          patch['pour_date'] = day;
          patch['proposed_time'] = _time;
          patch['proposed_alts'] = _time == null ? null : altsJson(_alts);
        }
        saved = await _api.updateOrder(_o!.id, patch);
        if (mounted) showSalesSnack(context, 'Đã lưu');
      }
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = SalesService.errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final meta = _meta;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(_editing ? 'Sửa đơn ${_o!.code}' : 'Nhận lịch đổ', style: t.h2),
      ),
      body: meta == null
          ? (_error != null ? FxEmpty(icon: Icons.error_outline_rounded, title: _error!) : const FxLoadingView())
          : ListView(
              padding: EdgeInsets.fromLTRB(14.w, 4.h, 14.w, 24.h),
              children: [
                _section(t, 'Khách hàng', _customerFields(t)),
                _section(t, 'Lịch đổ', _scheduleFields(t)),
                _section(t, 'Bê tông', _concreteFields(t, meta)),
                _section(t, 'Phụ trách', _peopleFields(meta)),
                if (_afterConfirm)
                  _section(t, 'Lý do sửa', [
                    const FxBanner(text: 'Đơn đã chốt: sản xuất sẽ phải tiếp nhận lại.', tone: FxTokens.amber),
                    salesTextField(_reason, 'Lý do (bắt buộc)', maxLines: 3),
                  ]),
                if (_error != null)
                  Padding(
                    padding: EdgeInsets.only(bottom: 10.h),
                    child: Text(_error!, style: TextStyle(color: FxTokens.red, fontSize: 13.sp)),
                  ),
              ],
            ),
      bottomNavigationBar: meta == null
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(14.w, 8.h, 14.w, 10.h),
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? SizedBox(width: 18.w, height: 18.w, child: const CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : Text(_editing ? 'Lưu' : 'Nhận lịch'),
                ),
              ),
            ),
    );
  }

  Widget _section(FxTokens t, String title, List<Widget> children) => FxCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [Text(title, style: t.h3), SizedBox(height: 10.h), ...children],
        ),
      );

  List<Widget> _customerFields(FxTokens t) {
    final sites = _customer?.sites.where((s) => s.isActive || s.id == _siteId).toList() ?? const <SalesSite>[];
    return [
      if (!_newCustomer)
        SalesPickField(
          label: 'Khách hàng',
          value: _customer == null ? 'Chọn khách hàng' : '${_customer!.name}${_customer!.phone != null ? ' · ${_customer!.phone}' : ''}',
          icon: Icons.search_rounded,
          onTap: _editing && _afterConfirm ? () {} : _pickCustomer,
        ),
      if (!_editing && _canCreateCustomer)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Khách mới'),
          value: _newCustomer,
          onChanged: (v) => setState(() {
            _newCustomer = v;
            if (v) _newSite = true;
          }),
        ),
      if (_newCustomer) ...[
        salesTextField(_ncName, 'Tên khách'),
        salesTextField(_ncPhone, 'SĐT', keyboard: TextInputType.phone),
        Padding(
          padding: EdgeInsets.only(bottom: 10.h),
          child: SalesChoiceGroup<String>(
            options: const [('business', 'Doanh nghiệp'), ('individual', 'Cá nhân')],
            value: _ncType,
            onChanged: (v) => setState(() => _ncType = v),
          ),
        ),
      ],
      if (!_newCustomer && !_newSite && _customer != null)
        Padding(
          padding: EdgeInsets.only(bottom: 10.h),
          child: DropdownButtonFormField<int?>(
            initialValue: sites.any((s) => s.id == _siteId) ? _siteId : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Công trình', border: OutlineInputBorder(), isDense: true),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('Chưa chọn')),
              ...sites.map((s) => DropdownMenuItem<int?>(
                  value: s.id, child: Text('${s.name}${s.address != null ? ' · ${s.address}' : ''}', overflow: TextOverflow.ellipsis))),
            ],
            onChanged: (v) => setState(() => _siteId = v),
          ),
        ),
      if (!_newCustomer && _customer != null && _canCreateSite && !_afterConfirm)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Công trình mới'),
          value: _newSite,
          onChanged: (v) => setState(() => _newSite = v),
        ),
      if (_newSite || _newCustomer) ...[
        salesTextField(_nsName, 'Tên công trình'),
        salesTextField(_nsAddress, 'Địa chỉ'),
      ],
    ];
  }

  List<Widget> _scheduleFields(FxTokens t) => [
        SalesPickField(
          label: 'Ngày đổ',
          value: dayLabel(ymd(_date)),
          icon: Icons.event_rounded,
          onTap: _editing && _timeLocked
              ? () {}
              : () async {
                  final d = await pickSalesDate(context, _date, allowPast: _afterConfirm);
                  if (d != null) setState(() => _date = d);
                },
        ),
        SalesPickField(
          label: _afterConfirm ? 'Giờ đổ' : 'Giờ đề xuất',
          value: _time ?? (_canPickTime ? 'Chọn giờ' : '—'),
          icon: Icons.schedule_rounded,
          onTap: !_canPickTime
              ? () {}
              : () async {
                  final tm = await pickSalesTime(context, _time);
                  if (tm != null) {
                    setState(() => _time = '${tm.hour.toString().padLeft(2, '0')}:${tm.minute.toString().padLeft(2, '0')}');
                  }
                },
        ),
        if (_time != null && _canPickTime && !_afterConfirm)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => setState(() => _time = null), child: const Text('Bỏ giờ')),
          ),
        if (_time != null && _canPickTime && !_afterConfirm && !_approved && !_approveNow)
          AltSlotsField(slots: _alts, mainDate: () => _date),
        if (!_editing && p.approve)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Duyệt giờ luôn'),
            value: _approveNow,
            onChanged: _time == null ? null : (v) => setState(() => _approveNow = v ?? false),
          ),
      ];

  Widget _suggest(TextEditingController c, String label, List<String> options) => Padding(
        padding: EdgeInsets.only(bottom: 10.h),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(controller: c, decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true)),
            if (options.isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.only(top: 6.h),
                child: Row(
                  children: options
                      .map((o) => Padding(
                            padding: EdgeInsets.only(right: 6.w),
                            child: ActionChip(
                              label: Text(o),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() => c.text = o),
                            ),
                          ))
                      .toList(),
                ),
              ),
          ],
        ),
      );

  List<Widget> _concreteFields(FxTokens t, SalesMeta meta) {
    final s = meta.settings;
    return [
      _suggest(_grade, 'Mác', s.grades),
      _suggest(_age, 'R', s.strengthAges),
      _suggest(_slump, 'Độ sụt', s.slumps),
      salesTextField(_item, 'Cấu kiện'),
      if (_afterConfirm)
        salesTextField(_confirmed, 'KL chốt (m³)', keyboard: const TextInputType.numberWithOptions(decimal: true))
      else
        salesTextField(_est, 'KL dự kiến (m³)', keyboard: const TextInputType.numberWithOptions(decimal: true)),
      _suggest(_pumpOpt, 'Bơm', {...s.pumpOptions, ...meta.pumps.map((v) => v.name).whereType<String>()}.toList()),
      if (!_noPump) salesTextField(_pumpLen, 'Chiều dài bơm (m)', keyboard: TextInputType.number),
      Padding(
        padding: EdgeInsets.only(bottom: 10.h),
        child: Row(children: [
          Text('Đúc mẫu', style: t.body),
          const Spacer(),
          SalesChoiceGroup<bool>(
            options: const [(false, 'Không'), (true, 'Có')],
            value: _sample,
            onChanged: (v) => setState(() => _sample = v),
          ),
        ]),
      ),
      Padding(
        padding: EdgeInsets.only(bottom: 10.h),
        child: DropdownButtonFormField<int?>(
          initialValue: _stationId,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Trạm trộn', border: OutlineInputBorder(), isDense: true),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('Chưa chọn')),
            ...meta.stations.map((st) => DropdownMenuItem<int?>(value: st.id, child: Text(st.name))),
          ],
          onChanged: (v) => setState(() => _stationId = v),
        ),
      ),
      salesTextField(_contractor, 'Thầu'),
      salesTextField(_ward, 'Xã phường'),
      if (p.price)
        salesTextField(_price, 'Đơn giá (đ/m³)', keyboard: TextInputType.number, formatters: [_ThousandsFormatter()]),
      salesTextField(_note, 'Ghi chú', maxLines: 3),
    ];
  }

  List<Widget> _peopleFields(SalesMeta meta) {
    DropdownButtonFormField<int?> user(String label, int? value, ValueChanged<int?> onChanged) => DropdownButtonFormField<int?>(
          initialValue: meta.users.any((u) => u.id == value) ? value : null,
          isExpanded: true,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), isDense: true),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('Chưa chọn')),
            ...meta.users.map((u) => DropdownMenuItem<int?>(value: u.id, child: Text(u.name))),
          ],
          onChanged: onChanged,
        );
    return [
      Padding(
        padding: EdgeInsets.only(bottom: 10.h),
        child: DropdownButtonFormField<String>(
          initialValue: _channel,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Kênh nhận', border: OutlineInputBorder(), isDense: true),
          items: kChannelLabel.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
          onChanged: (v) => setState(() => _channel = v ?? 'phone'),
        ),
      ),
      Padding(padding: EdgeInsets.only(bottom: 10.h), child: user('NV kinh doanh', _salesUserId, (v) => setState(() => _salesUserId = v))),
      // thị trường: the lịch is his own, only kinh doanh hands it to someone else
      if (p.viewAll) user('NV thị trường', _marketUserId, (v) => setState(() => _marketUserId = v)),
    ];
  }
}

/// Search customers by name / phone / tax code / site (bottom sheet).
class _CustomerPicker extends StatefulWidget {
  const _CustomerPicker();
  @override
  State<_CustomerPicker> createState() => _CustomerPickerState();
}

class _CustomerPickerState extends State<_CustomerPicker> {
  final _q = TextEditingController();
  Timer? _debounce;
  List<CustomerOption> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _search(String q) async {
    setState(() => _loading = true);
    try {
      final r = await SalesService.instance.customerOptions(q: q);
      if (mounted) setState(() => _items = r);
    } catch (_) {
      if (mounted) setState(() => _items = []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: Padding(
        padding: EdgeInsets.fromLTRB(14.w, 0, 14.w, MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          children: [
            FxSearchField(
              hint: 'Tên, SĐT, MST, công trình',
              controller: _q,
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), () => _search(v));
              },
            ),
            SizedBox(height: 8.h),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _items.isEmpty
                      ? const FxEmpty(title: 'Không có khách phù hợp')
                      : ListView.separated(
                          itemCount: _items.length,
                          separatorBuilder: (_, _) => Divider(height: 1, color: t.divider),
                          itemBuilder: (_, i) {
                            final c = _items[i];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(c.name, style: t.body.copyWith(fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                [c.type == 'individual' ? 'Cá nhân' : 'Doanh nghiệp', c.phone, '${c.sites.length} công trình']
                                    .whereType<String>()
                                    .join(' · '),
                                style: t.small,
                              ),
                              onTap: () => Navigator.of(context).pop(c),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "1250000" → "1.250.000" while typing.
class _ThousandsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return const TextEditingValue();
    final s = NumberFormat('#,##0', 'vi_VN').format(int.parse(digits));
    return TextEditingValue(text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}
