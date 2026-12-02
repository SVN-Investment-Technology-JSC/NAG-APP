import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/models/fleet_models.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/services/fleet_monitoring_service.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/services/fleet_reads.dart';
import 'package:intl/intl.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/fleet_utils.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/v2/widgets/fx_media.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/v2/widgets/fx_stop_sheet.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/v2/widgets/fx_trip_route_map.dart';
import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';

/// Detail of a fuel / concrete event (same data and actions as v1, new layout).
Future<void> showFxEventSheet(
  BuildContext context, {
  required String eventId,
  required String category,
  bool cameraAllowed = false,
  VoidCallback? onChanged,
}) {
  final t = FxTokens.of(context);
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: t.bg,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24.r))),
    clipBehavior: Clip.antiAlias,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.92,
      minChildSize: 0.5,
      maxChildSize: 1,
      builder: (context, scroll) =>
          _Body(eventId: eventId, category: category, cameraAllowed: cameraAllowed, onChanged: onChanged, scroll: scroll),
    ),
  );
}

class _Body extends StatefulWidget {
  final String eventId;
  final String category;
  final bool cameraAllowed;
  final VoidCallback? onChanged;
  final ScrollController scroll;

  const _Body({required this.eventId, required this.category, required this.cameraAllowed, required this.onChanged, required this.scroll});

  @override
  State<_Body> createState() => _BodyState();
}

class _BodyState extends State<_Body> {
  final _api = FleetMonitoringService();
  FleetEvent? _ev;
  bool _loading = true;
  String? _error;
  late String _curId = widget.eventId; // another stop of the same trip can be opened from the map

  // Whole trip of a concrete stop (as the web's EventTripMap): loaded once per trip.
  String? _tripKey;
  FleetTrip? _trip;
  List<FleetEvent> _tripStops = [];
  List<LatLng> _route = [];
  List<int> _routeTs = [];
  List<FleetGeofence> _yards = [];
  bool _tripLoading = false;
  List<FleetReader>? _whoRead; // read receipts of the shown event
  final _mapCtl = MapController();
  String? _focusId; // stop whose way-in is highlighted on the trip map (null = whole trip)

  @override
  void initState() {
    super.initState();
    _load();
    if (widget.category == 'concrete') {
      _api.geofences().then((g) {
        if (mounted) setState(() => _yards = g);
      }).catchError((_) {});
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final d = widget.category == 'fuel' ? await _api.fuelEvent(_curId) : await _api.concreteEvent(_curId);
      if (!mounted) return;
      setState(() {
        _ev = d;
        _error = null;
        _loading = false;
      });
      if (widget.category == 'concrete' && d.tripId != null) _loadTrip(d);
      _markAndLoadReaders(_curId);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Không tải được sự kiện';
        _loading = false;
      });
    }
  }

  /// Opening an alert = read by me; then show everyone who has seen it.
  Future<void> _markAndLoadReaders(String id) async {
    setState(() => _whoRead = null);
    await FleetReads.instance.markRead([id], source: 'open');
    try {
      final who = await FleetReads.instance.who(id);
      if (mounted && id == _curId) setState(() => _whoRead = who);
    } catch (_) {
      if (mounted && id == _curId) setState(() => _whoRead = const []);
    }
  }

  Future<void> _loadTrip(FleetEvent ev) async {
    final key = '${ev.vehicleId}|${ev.tripId}';
    if (key == _tripKey) return;
    _tripKey = key;
    final at = parseTime(ev.startedAt);
    if (at == null) return;
    setState(() => _tripLoading = true);
    try {
      final t = toUnix(at);
      final trips = await _api.trips(ev.vehicleId, t - 12 * 3600, t + 12 * 3600);
      final tr = trips.where((x) => x.tripId == ev.tripId).firstOrNull;
      if (!mounted || key != _tripKey) return;
      if (tr == null) {
        setState(() => _trip = null);
        return;
      }
      final from = toUnix(parseTime(tr.startedAt) ?? at) - 120;
      final to = toUnix(parseTime(tr.endedAt) ?? DateTime.now()) + 120;
      final res = await Future.wait([
        _api.concreteEvents(vehicleId: ev.vehicleId, from: from, to: to, limit: 200),
        _api.routeSeries(ev.vehicleId, from, to),
      ]);
      if (!mounted || key != _tripKey) return;
      final stops = (res[0] as List<FleetEvent>).where((e) => e.tripId == ev.tripId).toList()
        ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
      final s = res[1] as FleetSeries;
      final pts = <LatLng>[];
      final tss = <int>[];
      for (var i = 0; i < s.ts.length; i++) {
        final la = i < s.lat.length ? s.lat[i] : null, lo = i < s.lon.length ? s.lon[i] : null;
        if (la != null && lo != null) {
          pts.add(LatLng(la, lo));
          tss.add(s.ts[i]);
        }
      }
      setState(() {
        _trip = tr;
        _tripStops = stops;
        _route = pts;
        _routeTs = tss;
      });
    } catch (_) {
      if (mounted && key == _tripKey) setState(() => _trip = null);
    } finally {
      if (mounted && key == _tripKey) setState(() => _tripLoading = false);
    }
  }

  /// Switch the whole sheet to another stop of the trip.
  void _openStop(String id) {
    if (id == _curId) return;
    setState(() {
      _curId = id;
      _focusId = null;
    });
    _load();
  }

  FleetEvent? _stopById(String? id) => id == null ? null : _tripStops.where((x) => x.id == id).firstOrNull;

  /// Highlight the way from the trip start to stop [id] on the map and zoom to it (null = back to the whole trip).
  void _focusStop(String? id) {
    setState(() => _focusId = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final st = _stopById(id);
      final pts = st == null ? _route : FxTripRouteMap.routeTo(_route, _routeTs, st);
      if (pts.length < 2) return;
      try {
        _mapCtl.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.all(40), maxZoom: 17));
      } catch (_) {}
    });
  }

  /// A stop was chosen (list row or map pin): highlight its way on the map, and open its own popup
  /// (info, close-up map, camera library).
  void _pickStop(String id) {
    final i = _tripStops.indexWhere((x) => x.id == id);
    if (i < 0) return;
    _focusStop(id);
    final ev = _ev;
    showFxStopSheet(
      context,
      stops: _tripStops,
      index: i,
      route: _route,
      routeTs: _routeTs,
      yards: _yards,
      vehicleName: ev?.vehicleCode ?? '',
      plate: ev?.vehiclePlate ?? '',
      cameraAllowed: widget.cameraAllowed,
      currentEventId: _curId,
      onOpenEvent: _openStop,
      onStopChanged: (sid) {
        if (mounted) setState(() => _focusId = sid);
      },
    );
  }

  Widget _tripMapCard(FxTokens t, FleetEvent ev) {
    final tr = _trip;
    final checks = _tripStops.where((s) => s.risk?.level == 'check').length;
    return FxCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 8.h),
            child: Row(children: [
              const FxIconBadge(icon: Icons.route_rounded, tone: FxTokens.blue, size: 30),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    tr != null
                        ? 'Lộ trình chuyến #${tr.orderNumber ?? ''} (${fmtTime(tr.startedAt)} → ${tr.endedAt != null ? fmtTime(tr.endedAt) : 'đang chạy'})'
                        : 'Lộ trình chuyến',
                    style: t.h3,
                  ),
                  if (tr != null) Text('${_tripStops.length} lần dừng · $checks cần kiểm tra', style: t.tiny),
                ]),
              ),
              if (_tripLoading) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
          ),
          SizedBox(
            height: 300.h,
            child: tr == null
                ? (_tripLoading
                    ? const Center(child: CircularProgressIndicator.adaptive())
                    : SizedBox(height: 190.h, child: _MiniMap(lat: ev.lat!, lon: ev.lon!, color: riskOf(ev.risk?.level ?? 'normal').color)))
                : FxTripRouteMap(
                    key: ValueKey('${_tripKey}_${_route.length}_${_tripStops.length}'),
                    route: _route,
                    routeTs: _routeTs,
                    stops: _tripStops,
                    yards: _yards,
                    selectedId: _focusId ?? ev.id,
                    onSelect: _pickStop,
                    controller: _mapCtl,
                    focusRoute: _stopById(_focusId) == null ? null : FxTripRouteMap.routeTo(_route, _routeTs, _stopById(_focusId)!),
                    vehicleName: ev.vehicleCode,
                    plate: ev.vehiclePlate,
                    fitPadding: const EdgeInsets.all(40),
                  ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(10.w, 8.h, 10.w, 0),
            child: const FxRouteLegend(),
          ),
          if (tr != null && _tripStops.isNotEmpty) _stopList(t, ev),
          SizedBox(height: 6.h),
        ],
      ),
    );
  }

  /// "Các điểm dừng trong chuyến": every stop of the trip, numbered like the map pins, oldest first.
  Widget _stopList(FxTokens t, FleetEvent ev) {
    final checks = _tripStops.where((s) => s.risk?.level == 'check').length;
    return Padding(
      padding: EdgeInsets.fromLTRB(12.w, 10.h, 12.w, 4.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.format_list_numbered_rounded, size: 18.sp, color: t.textMuted),
            SizedBox(width: 6.w),
            Expanded(
              child: Text('Điểm dừng trong chuyến · ${_tripStops.length} điểm${checks > 0 ? ' · $checks cần kiểm tra' : ''}', style: t.h3),
            ),
            if (_focusId != null)
              TextButton(
                onPressed: () => _focusStop(null),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.symmetric(horizontal: 8.w)),
                child: const Text('Xem cả chuyến'),
              ),
          ]),
          Padding(
            padding: EdgeInsets.only(left: 24.w, bottom: 8.h),
            child: Text('Chạm một điểm để xem chi tiết: thông tin, bản đồ gần và thư viện ảnh/video.', style: t.tiny),
          ),
          for (var i = 0; i < _tripStops.length; i++) _stopRow(t, ev, i),
        ],
      ),
    );
  }

  Widget _stopRow(FxTokens t, FleetEvent ev, int i) {
    final s = _tripStops[i];
    final tone = s.risk != null ? riskOf(s.risk!.level) : severityOf(s.severity);
    final focused = _focusId == s.id;
    final current = s.id == ev.id;
    final rpmMax = s.evidence['rpm_max'] is num ? (s.evidence['rpm_max'] as num).toDouble() : null;
    final rpmHigh = s.evidence['rpm_high_s'] is num ? (s.evidence['rpm_high_s'] as num).toDouble() : null;
    final dischargeRpm = s.evidence['discharge_rpm'] is num ? (s.evidence['discharge_rpm'] as num).toDouble() : null;
    final from = fmtTime(s.startedAt);
    final to = s.endedAt != null ? fmtTime(s.endedAt) : 'đang dừng';
    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Material(
        color: focused ? t.soft(FxTokens.violet) : t.cardAlt,
        borderRadius: BorderRadius.circular(14.r),
        child: InkWell(
          borderRadius: BorderRadius.circular(14.r),
          onTap: () => _pickStop(s.id),
          child: Container(
            padding: EdgeInsets.fromLTRB(10.w, 10.h, 10.w, 10.h),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(color: focused ? FxTokens.violet : Colors.transparent, width: 1.5),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: tone.color, shape: BoxShape.circle),
                    child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13)),
                  ),
                  SizedBox(width: 10.w),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text('Điểm ${i + 1}', style: t.h3),
                        SizedBox(width: 6.w),
                        FxPill(label: tone.label, tone: tone.color),
                        if (current) ...[SizedBox(width: 4.w), const FxPill(label: 'Đang xem', tone: FxTokens.blue, dot: true)],
                      ]),
                      SizedBox(height: 3.h),
                      Text('$from → $to · dừng ${fmtDur(s.durationS)}', style: t.small.copyWith(color: t.text, fontFeatures: FxTokens.tabular)),
                      SizedBox(height: 1.h),
                      Row(children: [
                        Icon(Icons.speed_rounded, size: 13.sp, color: t.textMuted),
                        SizedBox(width: 3.w),
                        Flexible(
                          child: Text(
                            rpmMax != null
                                ? 'Vòng tua tối đa ${fmtNum(rpmMax, 0)} rpm${rpmHigh != null && rpmHigh > 0 && dischargeRpm != null ? ' · ≥ ${fmtNum(dischargeRpm, 0)} rpm trong ${fmtDur(rpmHigh)}' : ''}'
                                : 'Không có dữ liệu vòng tua',
                            style: t.tiny.copyWith(fontFeatures: FxTokens.tabular),
                          ),
                        ),
                      ]),
                    ]),
                  ),
                  Icon(Icons.chevron_right_rounded, color: focused ? FxTokens.violet : t.textFaint, size: 22.sp),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _askCamera(String kind) async {
    final ev = _ev;
    if (ev == null) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.cameraJob(ev.id, kind);
      messenger.showSnackBar(SnackBar(
        content: Text(kind == 'clip'
            ? 'Đã yêu cầu video — video ghi lại cần thời gian bằng độ dài đoạn quay'
            : 'Đã yêu cầu ảnh từ camera'),
      ));
      widget.onChanged?.call();
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) _load();
      });
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Không gửi được yêu cầu camera')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final ev = _ev;
    if (_loading && ev == null) {
      return ListView(controller: widget.scroll, padding: EdgeInsets.all(16.w), children: [
        _handle(t),
        FxSkeleton(height: 110.h, radius: 18),
        SizedBox(height: 12.h),
        FxSkeleton(height: 120.h),
        SizedBox(height: 12.h),
        FxSkeleton(height: 180.h),
      ]);
    }
    if (ev == null) {
      return ListView(controller: widget.scroll, children: [
        _handle(t),
        FxEmpty(
          icon: Icons.cloud_off_rounded,
          title: _error ?? 'Không có dữ liệu',
          action: FilledButton.tonal(onPressed: _load, child: const Text('Thử lại')),
        ),
      ]);
    }

    final evd = ev.evidence;
    final risk = ev.risk;
    final tone = risk != null ? riskOf(risk.level) : severityOf(ev.severity);
    final title = risk != null
        ? (risk.level == 'delivery'
            ? 'Điểm giao của chuyến'
            : risk.level == 'check'
                ? 'Lần dừng cần kiểm tra'
                : 'Lần dừng bình thường')
        : ev.title;
    final images = ev.media.where((m) => m.contentType.startsWith('image/')).toList();
    final videos = ev.media.where((m) => m.contentType.startsWith('video/')).toList();
    final pending = ev.cameraJobStatuses.any((s) => s == 'pending' || s == 'running');
    num? n(String k) => evd[k] is num ? evd[k] as num : null;

    final facts = <(IconData, String, String)>[
      (Icons.schedule_rounded, 'Bắt đầu', fmtTime(ev.startedAt, withDate: true)),
      (Icons.flag_outlined, 'Kết thúc', fmtTime(ev.endedAt, withDate: true)),
      (Icons.timer_outlined, 'Thời lượng', fmtDur(ev.durationS)),
      if (widget.category == 'fuel')
        (
          Icons.trending_down_rounded,
          'Mức tụt',
          n('delta_pct') != null
              ? '${fmtNum(n('delta_pct'), 1)}%${n('drop_l') != null ? ' ≈ ${fmtNum(n('drop_l'), 0)} L' : ''}'
              : '—'
        )
      else
        (Icons.speed_rounded, 'Vòng tua tối đa', n('rpm_max') != null ? '${fmtNum(n('rpm_max'), 0)} rpm' : 'Không có RPM'),
      if (widget.category == 'concrete')
        (
          Icons.power_settings_new_rounded,
          'Động cơ',
          ev.engineOn == true
              ? 'Nổ máy'
              : ev.engineOn == false
                  ? 'Tắt máy'
                  : 'Chưa rõ'
        ),
      if (widget.category == 'fuel' && n('delta_pct') != null && n('drop_l') == null)
        (Icons.local_gas_station_outlined, 'Dung tích bình', 'Chưa nhập'),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        controller: widget.scroll,
        padding: EdgeInsets.zero,
        children: [
          // Header band
          Container(
            padding: EdgeInsets.fromLTRB(18.w, 8.h, 18.w, 18.h),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [tone.color.withValues(alpha: t.dark ? 0.35 : 0.16), t.bg],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _handle(t),
                Row(
                  children: [
                    FxIconBadge(
                      icon: widget.category == 'fuel' ? Icons.local_gas_station_rounded : Icons.blender_rounded,
                      tone: tone.color,
                      size: 40,
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: t.h1.copyWith(fontSize: 18.sp)),
                          SizedBox(height: 3.h),
                          Text('${ev.vehicleCode} · ${ev.vehiclePlate}', style: t.small),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 12.h),
                Wrap(
                  spacing: 6.w,
                  runSpacing: 6.h,
                  children: [
                    FxPill(label: tone.label, tone: tone.color, solid: true),
                    if (risk?.position != null) FxPill(label: risk!.position!, tone: FxTokens.slate),
                    if (ev.status == 'reviewed') FxPill(label: 'Đã duyệt: ${reviewLabel(ev.reviewLabel)}', tone: FxTokens.blue, icon: Icons.verified_rounded),
                    if (ev.code.isNotEmpty) FxPill(label: ev.code, tone: FxTokens.slate),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 28.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FxGrid(columns: 2, children: [for (final f in facts) FxInfoTile(icon: f.$1, label: f.$2, value: f.$3)]),
                // Assessment
                FxCard(
                  borderColor: tone.color.withValues(alpha: 0.45),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FxSectionHeader(
                        icon: Icons.fact_check_outlined,
                        title: risk != null ? 'Đánh giá của hệ thống' : 'Vì sao hệ thống đánh dấu',
                        tone: tone.color,
                      ),
                      Text(risk != null ? (risk.reason ?? risk.note ?? '—') : ev.reason, style: t.body),
                      if (evd['discharge_signature'] != null) ...[
                        SizedBox(height: 10.h),
                        Builder(builder: (_) {
                          final yes = evd['discharge_signature'] == true;
                          return FxBanner(
                            tone: yes ? FxTokens.red : FxTokens.emerald,
                            icon: yes ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded,
                            title: yes ? 'Có dấu hiệu xả bê tông' : 'Không có dấu hiệu xả',
                            text: yes
                                ? 'Đứng yên với vòng tua ≥ ${fmtNum(n('discharge_rpm'), 0)} rpm trong ${fmtDur(n('rpm_high_s'))} — bồn quay nhanh để xả.'
                                : 'Vòng tua không vượt ${fmtNum(n('discharge_rpm'), 0)} rpm khi đứng yên.',
                          );
                        }),
                      ],
                    ],
                  ),
                ),
                // Location: whole trip for a concrete stop (as on the web), the point otherwise
                if (widget.category == 'concrete' && ev.tripId != null && ev.lat != null && ev.lon != null) _tripMapCard(t, ev),
                if (ev.lat != null && ev.lon != null)
                  FxCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!(widget.category == 'concrete' && ev.tripId != null))
                          SizedBox(height: 190.h, child: _MiniMap(lat: ev.lat!, lon: ev.lon!, color: tone.color)),
                        Padding(
                          padding: EdgeInsets.all(12.w),
                          child: Row(
                            children: [
                              Icon(Icons.place_rounded, size: 18.sp, color: tone.color),
                              SizedBox(width: 8.w),
                              Expanded(
                                child: Text(
                                  ev.address?.isNotEmpty == true ? ev.address! : '${ev.lat!.toStringAsFixed(5)}, ${ev.lon!.toStringAsFixed(5)}',
                                  style: t.small.copyWith(color: t.text),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Mở Google Maps',
                                icon: Icon(Icons.directions_rounded, color: FxTokens.blue, size: 22.sp),
                                onPressed: () => launchUrl(
                                  Uri.parse('https://www.google.com/maps/search/?api=1&query=${ev.lat},${ev.lon}'),
                                  mode: LaunchMode.externalApplication,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                // Camera
                FxCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      FxSectionHeader(
                        icon: Icons.photo_camera_outlined,
                        title: 'Ảnh & video camera',
                        subtitle: ev.cameraCount > 0 ? '${images.length} ảnh · ${videos.length} video' : 'Xe chưa gắn camera',
                        tone: FxTokens.violet,
                      ),
                      if (widget.cameraAllowed && widget.category == 'concrete' && ev.cameraCount > 0) ...[
                        Row(
                          children: [
                            Expanded(child: _camBtn(t, Icons.photo_camera_rounded, 'Chụp ảnh', () => _askCamera('snapshot'))),
                            SizedBox(width: 8.w),
                            Expanded(child: _camBtn(t, Icons.image_search_rounded, 'Ảnh lúc dừng', () => _askCamera('frame'))),
                            SizedBox(width: 8.w),
                            Expanded(child: _camBtn(t, Icons.videocam_rounded, 'Lấy video', () => _askCamera('clip'))),
                          ],
                        ),
                        SizedBox(height: 12.h),
                      ],
                      if (pending)
                        Padding(
                          padding: EdgeInsets.only(bottom: 10.h),
                          child: Row(children: [
                            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: t.ink(FxTokens.amber))),
                            SizedBox(width: 8.w),
                            Expanded(child: Text('Đang chờ camera gửi về… kéo xuống để tải lại', style: t.small.copyWith(color: t.ink(FxTokens.amber)))),
                          ]),
                        ),
                      FxMediaBlock(
                        items: [for (final m in ev.media) FxMediaItem(m)],
                        vehicleCode: ev.vehicleCode,
                        emptyText: ev.cameraCount > 0 ? 'Chưa có ảnh/video cho sự kiện này' : 'Xe chưa gắn camera',
                      ),
                    ],
                  ),
                ),
                // Review history
                if (ev.reviews.isNotEmpty)
                  FxCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const FxSectionHeader(icon: Icons.history_rounded, title: 'Lịch sử duyệt', tone: FxTokens.blue),
                        for (var i = 0; i < ev.reviews.length; i++)
                          _ReviewItem(r: ev.reviews[i], last: i == ev.reviews.length - 1),
                      ],
                    ),
                  ),
                // Read receipts
                if (_whoRead != null && _whoRead!.isNotEmpty)
                  FxCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FxSectionHeader(
                          icon: Icons.visibility_outlined,
                          title: 'Đã xem',
                          subtitle: '${_whoRead!.length} người đã mở cảnh báo này',
                          tone: FxTokens.slate,
                        ),
                        for (final r in _whoRead!)
                          Padding(
                            padding: EdgeInsets.only(bottom: 8.h),
                            child: Row(children: [
                              CircleAvatar(
                                radius: 14.r,
                                backgroundColor: t.soft(FxTokens.blue),
                                child: Text(r.name.trim().isEmpty ? '?' : r.name.trim().split(RegExp(r'\s+')).last.characters.first.toUpperCase(),
                                    style: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.w800, color: t.ink(FxTokens.blue))),
                              ),
                              SizedBox(width: 10.w),
                              Expanded(child: Text(r.name, style: t.body.copyWith(fontWeight: FontWeight.w600), maxLines: 1, overflow: TextOverflow.ellipsis)),
                              Text(
                                [
                                  if (r.firstAt != null) DateFormat('HH:mm dd/MM').format(r.firstAt!),
                                  if (r.views > 1) '${r.views} lượt',
                                ].join(' · '),
                                style: t.tiny.copyWith(fontFeatures: FxTokens.tabular),
                              ),
                            ]),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _handle(FxTokens t) => Center(
        child: Container(
          margin: EdgeInsets.only(bottom: 14.h, top: 4.h),
          width: 40.w,
          height: 4.h,
          decoration: BoxDecoration(color: t.textFaint.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(4)),
        ),
      );

  Widget _camBtn(FxTokens t, IconData icon, String label, VoidCallback onTap) => Material(
        color: t.soft(FxTokens.violet),
        borderRadius: BorderRadius.circular(12.r),
        child: InkWell(
          borderRadius: BorderRadius.circular(12.r),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 10.h),
            child: Column(children: [
              Icon(icon, size: 20.sp, color: t.ink(FxTokens.violet)),
              SizedBox(height: 4.h),
              Text(label, style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700, color: t.ink(FxTokens.violet))),
            ]),
          ),
        ),
      );
}

class _ReviewItem extends StatelessWidget {
  final FleetReview r;
  final bool last;
  const _ReviewItem({required this.r, required this.last});

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(children: [
            Container(width: 10, height: 10, margin: EdgeInsets.only(top: 4.h), decoration: const BoxDecoration(color: FxTokens.blue, shape: BoxShape.circle)),
            if (!last) Expanded(child: Container(width: 2, color: t.border)),
          ]),
          SizedBox(width: 10.w),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: 12.h),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(reviewLabel(r.label), style: t.h3),
                Text(fmtTime(r.ts, withDate: true), style: t.tiny),
                if (r.note.isNotEmpty) ...[SizedBox(height: 4.h), Text(r.note, style: t.small.copyWith(color: t.text))],
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniMap extends StatelessWidget {
  final double lat;
  final double lon;
  final Color color;
  const _MiniMap({required this.lat, required this.lon, required this.color});

  @override
  Widget build(BuildContext context) {
    final p = LatLng(lat, lon);
    return FlutterMap(
      options: MapOptions(
        initialCenter: p,
        initialZoom: 16,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag),
      ),
      children: [
        TileLayer(urlTemplate: 'https://mt0.google.com/vt/lyrs=m&x={x}&y={y}&z={z}', userAgentPackageName: 'com.nguyenanh.nagapp'),
        CircleLayer(circles: [
          CircleMarker(point: p, radius: 40, useRadiusInMeter: true, color: color.withValues(alpha: 0.15), borderColor: color, borderStrokeWidth: 1),
        ]),
        MarkerLayer(markers: [
          Marker(
            point: p,
            width: 40,
            height: 40,
            alignment: Alignment.topCenter,
            child: Icon(Icons.location_on_rounded, color: color, size: 40, shadows: const [Shadow(color: Colors.black38, blurRadius: 4)]),
          ),
        ]),
      ],
    );
  }
}
