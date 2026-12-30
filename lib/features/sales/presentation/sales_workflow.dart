import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/sales/data/sales_models.dart';
import 'package:nguyenanh/features/sales/data/sales_service.dart';
import 'package:nguyenanh/features/sales/presentation/sales_ui.dart';

Map<String, dynamic>? _cache;
DateTime? _cacheAt;

Future<Map<String, dynamic>?> salesWorkflow() async {
  if (_cache != null && _cacheAt != null && DateTime.now().difference(_cacheAt!).inSeconds < 60) return _cache;
  try {
    _cache = await SalesService.instance.workflow();
    _cacheAt = DateTime.now();
  } catch (_) {
    /* the page still works without it */
  }
  return _cache;
}

List<String> _roles(Map<String, dynamic>? wf, String key) {
  final steps = (wf?['steps'] as List?) ?? const [];
  final step = steps.cast<Map>().where((s) => s['key'] == key).firstOrNull;
  return ((step?['roles'] as List?) ?? const []).map((r) => (r as Map)['role_label'].toString()).toList();
}

/// "Ai làm bước nào": each step, the roles allowed to do it and their people.
Future<void> showSalesWorkflow(BuildContext context) async {
  final wf = await salesWorkflow();
  if (!context.mounted) return;
  final t = FxTokens.of(context);
  final steps = ((wf?['steps'] as List?) ?? const []).cast<Map>();
  final stations = ((wf?['stations'] as List?) ?? const []).cast<Map>();
  final defaults = ((wf?['default_approvers'] as List?) ?? const []).map((e) => e.toString()).toList();
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: EdgeInsets.fromLTRB(16.w, 0, 16.w, 24.h),
        children: [
          Text('Ai làm bước nào', style: t.h2),
          SizedBox(height: 8.h),
          if (steps.isEmpty) Text('Không tải được', style: t.small),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8.h),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 12.r,
                    backgroundColor: t.soft(FxTokens.blue),
                    child: Text(
                      '${i + 1}',
                      style: t.small.copyWith(color: FxTokens.blue, fontWeight: FontWeight.w700),
                    ),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(steps[i]['label'].toString(), style: t.h3),
                        SizedBox(height: 4.h),
                        if (((steps[i]['roles'] as List?) ?? const []).isEmpty)
                          const FxPill(label: 'Chưa giao vai nào', tone: FxTokens.red)
                        else
                          ...((steps[i]['roles'] as List).cast<Map>().map((r) {
                            final users = ((r['users'] as List?) ?? const []).map((u) => (u as Map)['name'].toString()).toList();
                            return Padding(
                              padding: EdgeInsets.only(bottom: 4.h),
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${r['role_label']}  ',
                                      style: t.small.copyWith(color: FxTokens.blue, fontWeight: FontWeight.w700),
                                    ),
                                    TextSpan(text: users.isEmpty ? 'chưa có người' : users.join(', '), style: t.small),
                                  ],
                                ),
                              ),
                            );
                          })),
                        if (steps[i]['key'] == 'approve')
                          Text(
                            'Người duyệt: ${defaults.isEmpty ? 'mọi người có quyền' : defaults.join(', ')}, khách có thể chọn riêng',
                            style: t.tiny,
                          ),
                        if (steps[i]['key'] == 'mix')
                          ...stations.map((s) {
                            final ops = ((s['operators'] as List?) ?? const []).map((e) => e.toString()).toList();
                            return Text('${s['station_name']}: ${ops.isEmpty ? 'mọi người có quyền trạm' : ops.join(', ')}', style: t.tiny);
                          }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// The order's steps: who did each and when; for the next one, the roles who should act.
class SalesOrderProgress extends StatefulWidget {
  final SalesOrder order;
  const SalesOrderProgress(this.order, {super.key});
  @override
  State<SalesOrderProgress> createState() => _SalesOrderProgressState();
}

class _SalesOrderProgressState extends State<SalesOrderProgress> {
  Map<String, dynamic>? _wf;

  @override
  void initState() {
    super.initState();
    salesWorkflow().then((v) {
      if (mounted) setState(() => _wf = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final o = widget.order;
    final closed = ['cancelled', 'rejected', 'postponed'].contains(o.status);
    final fmt = DateFormat('HH:mm dd/MM');
    final raw = <(String key, String label, String? by, DateTime? at, String? extra)>[
      ('create', 'Nhận lịch', o.createdByName, o.createdAt, null),
      ('approve', 'Duyệt giờ', o.approvedByName, o.approvedAt, o.approvedTime),
      ('confirm', 'Chốt KL', o.confirmedByName, o.confirmedAt, o.confirmedVolume == null ? null : '${fmtNum(o.confirmedVolume!)} m³'),
      ('qc', 'Cấp phối', o.qcByName, o.qcAt, o.qcNote),
      ('issue', 'Phát lệnh trộn', o.mixIssuedByName, o.mixIssuedAt, o.mixIssuedAt == null ? null : o.stationName),
      ('mix', 'Trạm hoàn thành', o.mixDoneByName ?? o.completedByName, o.mixDoneAt ?? o.completedAt, null),
    ];
    final doneIdx = <int>{
      for (var i = 0; i < raw.length; i++)
        if (raw[i].$4 != null) i,
    };
    final last = doneIdx.isEmpty ? -1 : doneIdx.reduce((a, b) => a > b ? a : b);
    int? now;
    if (!closed) {
      for (var i = 0; i < raw.length; i++) {
        if (!doneIdx.contains(i) && i > last) {
          now = i;
          break;
        }
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < raw.length; i++)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 3.h),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  doneIdx.contains(i)
                      ? Icons.check_circle_rounded
                      : i == now
                      ? Icons.schedule_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 18.sp,
                  color: doneIdx.contains(i)
                      ? FxTokens.green
                      : i == now
                      ? FxTokens.amber
                      : t.textFaint,
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        [raw[i].$2, if (doneIdx.contains(i) && raw[i].$5 != null) raw[i].$5].join(' · '),
                        style: doneIdx.contains(i) || i == now ? t.body.copyWith(fontWeight: FontWeight.w600) : t.small,
                      ),
                      if (doneIdx.contains(i))
                        Text([raw[i].$3, fmt.format(raw[i].$4!)].whereType<String>().join(' · '), style: t.tiny)
                      else if (i == now)
                        Text(
                          'Chờ: ${_roles(_wf, o.status == 'new' && raw[i].$1 == 'approve' ? 'create' : raw[i].$1).join(', ').ifEmpty('chưa giao vai')}',
                          style: t.tiny.copyWith(color: FxTokens.amber),
                        )
                      else if (i < last)
                        Text('bỏ qua', style: t.tiny),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
