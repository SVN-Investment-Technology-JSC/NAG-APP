import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/presentation/sales_actions.dart';
import 'package:nguyenanh/features/sales/presentation/sales_customers_tab.dart';
import 'package:nguyenanh/features/sales/presentation/sales_extra.dart';
import 'package:nguyenanh/features/sales/presentation/sales_mixing.dart';
import 'package:nguyenanh/features/sales/presentation/sales_order_detail_page.dart';
import 'package:nguyenanh/features/sales/presentation/sales_production_tab.dart';
import 'package:nguyenanh/features/sales/presentation/sales_pump_alts.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';
import 'package:nguyenanh/features/sales/presentation/sales_workflow.dart';

/// Module "Kinh doanh" of the app: tabs Lịch đổ | Lịch ngày | Sản xuất | Lệnh trộn | Khách hàng | Báo cáo, each shown
/// only with its permission.
class SalesHomePage extends StatefulWidget {
  final SalesPerms? perms;

  /// Opened from a notification: show this order right away.
  final int? openOrderId;
  const SalesHomePage({super.key, this.perms, this.openOrderId});

  @override
  State<SalesHomePage> createState() => _SalesHomePageState();
}

class _SalesHomePageState extends State<SalesHomePage> {
  SalesPerms? _perms;

  @override
  void initState() {
    super.initState();
    _perms = widget.perms;
    if (_perms == null) {
      SalesPerms.load().then((p) {
        if (mounted) setState(() => _perms = p);
      }).catchError((_) {
        if (mounted) setState(() => _perms = const SalesPerms());
      });
    }
    if (widget.openOrderId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openOrder(widget.openOrderId!));
    }
  }

  Future<void> _openOrder(int id) async {
    final p = _perms ?? await SalesPerms.load();
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SalesOrderDetailPage(orderId: id, perms: p)));
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final p = _perms;
    if (p == null) return Scaffold(backgroundColor: t.bg, body: const FxLoadingView());
    final tabs = <(String, IconData, Widget)>[
      // Lịch đổ = lịch ngày theo file mẫu của chủ đầu tư
      if (p.viewSchedule || p.viewDaySheet) ('Lịch đổ', Icons.event_note_rounded, SalesDaySheetTab(perms: p)),
      if (p.viewProduction) ('Sản xuất', Icons.factory_rounded, SalesProductionTab(perms: p)),
      if (p.viewMixing) ('Lệnh trộn', Icons.blender_rounded, SalesMixingTab(perms: p)),
      if (p.viewCustomers) ('Khách hàng', Icons.contacts_rounded, SalesCustomersTab(perms: p)),
      if (p.viewReport) ('Báo cáo', Icons.bar_chart_rounded, const SalesReportTab()),
    ];
    if (tabs.isEmpty) {
      return Scaffold(
        backgroundColor: t.bg,
        appBar: AppBar(backgroundColor: t.bg, title: Text('Kinh doanh', style: t.h2)),
        body: const FxEmpty(icon: Icons.lock_outline_rounded, title: 'Chưa được cấp quyền Kinh doanh'),
      );
    }
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        backgroundColor: t.bg,
        appBar: AppBar(
          backgroundColor: t.bg,
          surfaceTintColor: Colors.transparent,
          title: Text('Kinh doanh', style: t.h2),
          actions: [
            IconButton(tooltip: 'Ai làm bước nào', icon: const Icon(Icons.account_tree_outlined), onPressed: () => showSalesWorkflow(context)),
            if (p.settings)
              IconButton(
                tooltip: 'Cấu hình',
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => showSalesSettings(context),
              ),
          ],
          bottom: tabs.length < 2
              ? null
              : TabBar(
                  isScrollable: tabs.length > 3,
                  tabAlignment: tabs.length > 3 ? TabAlignment.start : null,
                  tabs: tabs.map((e) => Tab(icon: Icon(e.$2, size: 18.sp), text: e.$1, iconMargin: EdgeInsets.only(bottom: 2.h))).toList(),
                ),
        ),
        body: tabs.length < 2 ? tabs.first.$3 : TabBarView(children: tabs.map((e) => e.$3).toList()),
      ),
    );
  }
}

/// "Cấu hình": confirm deadline, reminder, mixer capacity and the suggestion lists of the form.
Future<void> showSalesSettings(BuildContext context) async {
  SalesMeta meta;
  try {
    meta = await SalesService.instance.meta(force: true);
  } catch (e) {
    if (context.mounted) showSalesSnack(context, SalesService.errorText(e), error: true);
    return;
  }
  if (!context.mounted) return;
  final s = meta.settings;
  final lead = TextEditingController(text: '${s.confirmLeadMinutes}');
  final warn = TextEditingController(text: '${s.confirmWarnMinutes}');
  final cap = TextEditingController(text: fmtNum(s.mixerCapacityM3));
  final grades = TextEditingController(text: s.grades.join(', '));
  final slumps = TextEditingController(text: s.slumps.join(', '));
  final ages = TextEditingController(text: s.strengthAges.join(', '));
  final pumps = TextEditingController(text: s.pumpOptions.join(', '));
  List<String> split(String v) => v.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  final colors = Map<String, String>.from(s.pumpColors);
  var approvers = [...s.approverIds];
  final pumpNames = {...s.pumpOptions, ...meta.pumps.map((v) => v.name ?? '').where((n) => n.isNotEmpty), ...colors.keys}.toList();
  final digits = [FilteringTextInputFormatter.digitsOnly];

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => _SettingsSheet(
      fields: [
        salesTextField(lead, 'Chốt KL trước giờ đổ (phút)', keyboard: TextInputType.number, formatters: digits),
        salesTextField(warn, 'Nhắc trước hạn chốt (phút)', keyboard: TextInputType.number, formatters: digits),
        salesTextField(cap, 'Sức chở xe trộn (m³)', keyboard: const TextInputType.numberWithOptions(decimal: true)),
        salesTextField(grades, 'Mác (cách nhau dấu phẩy)', maxLines: 2),
        salesTextField(slumps, 'Độ sụt', maxLines: 2),
        salesTextField(ages, 'R (lịch ngày)', maxLines: 2),
        salesTextField(pumps, 'Bơm (lịch ngày)', maxLines: 2),
        // khách chưa chọn người duyệt riêng → báo những người này; trống = mọi người có quyền duyệt
        Padding(
          padding: EdgeInsets.only(bottom: 10.h),
          child: SalesUsersField(
            label: 'Người duyệt mặc định',
            emptyText: 'Mọi người có quyền duyệt',
            options: meta.approvers,
            value: approvers,
            onChanged: (v) => approvers = v,
          ),
        ),
        PumpColorsField(names: pumpNames, colors: colors),
      ],
      onSave: () => SalesService.instance.updateSettings(SalesSettings(
        confirmLeadMinutes: int.tryParse(lead.text) ?? s.confirmLeadMinutes,
        confirmWarnMinutes: int.tryParse(warn.text) ?? s.confirmWarnMinutes,
        mixerCapacityM3: parseVolume(cap.text) ?? s.mixerCapacityM3,
        grades: split(grades.text),
        slumps: split(slumps.text),
        pourItems: s.pourItems,
        strengthAges: split(ages.text),
        pumpOptions: split(pumps.text),
        pumpColors: colors,
        approverIds: approvers,
      )),
    ),
  );
}

class _SettingsSheet extends StatefulWidget {
  final List<Widget> fields;
  final Future<SalesSettings> Function() onSave;
  const _SettingsSheet({required this.fields, required this.onSave});
  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 16.h),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text('Cấu hình kinh doanh', style: t.h2),
          SizedBox(height: 12.h),
          ...widget.fields,
          if (_error != null) Text(_error!, style: TextStyle(color: FxTokens.red, fontSize: 12.5.sp)),
          SizedBox(height: 10.h),
          FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() {
                      _busy = true;
                      _error = null;
                    });
                    final nav = Navigator.of(context);
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      await widget.onSave();
                      nav.pop();
                      messenger.showSnackBar(const SnackBar(content: Text('Đã lưu cấu hình'), behavior: SnackBarBehavior.floating));
                    } catch (e) {
                      setState(() {
                        _busy = false;
                        _error = SalesService.errorText(e);
                      });
                    }
                  },
            child: const Text('Lưu'),
          ),
        ]),
      ),
    );
  }
}
