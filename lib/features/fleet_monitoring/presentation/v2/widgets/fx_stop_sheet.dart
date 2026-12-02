import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/core/ui_v2/fx_ui.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/models/fleet_models.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/services/fleet_monitoring_service.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/fleet_utils.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/v2/widgets/fx_media.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/v2/widgets/fx_trip_route_map.dart';

/// Popup of ONE stop of a trip, opened from the stop list or a map pin:
///   top    — numbering, how long the truck stood, engine rpm, times, distance from the start;
///   middle — the map close to the stop with the way the truck took to get there (zoom buttons);
///   bottom — the camera library: this stop's photos/videos, then the rest of the trip's.
/// ◀ ▶ walk through the stops of the trip without closing the popup.
Future<void> showFxStopSheet(
  BuildContext context, {
  required List<FleetEvent> stops,
  required int index,
  required List<LatLng> route,
  required List<int> routeTs,
  required List<FleetGeofence> yards,
  required String vehicleName,
  required String plate,
  required bool cameraAllowed,
  String? currentEventId,
  ValueChanged<String>? onOpenEvent,
  ValueChanged<String>? onStopChanged,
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
      initialChildSize: 0.94,
      minChildSize: 0.5,
      maxChildSize: 1,
      builder: (context, scroll) => _StopBody(
        stops: stops,
        index: index,
        route: route,
        routeTs: routeTs,
        yards: yards,
        vehicleName: vehicleName,
        plate: plate,
        cameraAllowed: cameraAllowed,
        currentEventId: currentEventId,
        onOpenEvent: onOpenEvent,
        onStopChanged: onStopChanged,
        scroll: scroll,
      ),
    ),
  );
}

class _StopBody extends StatefulWidget {
  final List<FleetEvent> stops;
  final int index;
  final List<LatLng> route;
  final List<int> routeTs;
  final List<FleetGeofence> yards;
  final String vehicleName;
  final String plate;
  final bool cameraAllowed;
  final String? currentEventId;
  final ValueChanged<String>? onOpenEvent;
  final ValueChanged<String>? onStopChanged;
  final ScrollController scroll;

  const _StopBody({
    required this.stops,
    required this.index,
    required this.route,
    required this.routeTs,
    required this.yards,
    required this.vehicleName,
    required this.plate,
    required this.cameraAllowed,
    required this.currentEventId,
    required this.onOpenEvent,
    required this.onStopChanged,
    required this.scroll,
  });

  @override
  State<_StopBody> createState() => _StopBodyState();
}

class _StopBodyState extends State<_StopBody> {
  final _api = FleetMonitoringService();
  final _map = MapController();
  late int _i = widget.index;
  final Map<String, FleetEvent> _detail = {}; // full event (media, cameras) per stop id
  final Set<String> _loading = {};

  FleetEvent get _stop => widget.stops[_i];

  @override
  void initState() {
    super.initState();
    _loadDetail(_stop.id);
    // the rest of the trip's stops, for the trip library (a few at a time)
    _loadOthers();
  }

  Future<void> _loadOthers() async {
    final ids = [for (final s in widget.stops) if (s.id != _stop.id) s.id];
    for (var k = 0; k < ids.length; k += 4) {
      await Future.wait(ids.skip(k).take(4).map(_loadDetail));
      if (!mounted) return;
    }
  }

  Future<void> _loadDetail(String id, {bool force = false}) async {
    if (!force && (_detail.containsKey(id) || _loading.contains(id))) return;
    _loading.add(id);
    if (mounted) setState(() {});
    try {
      final d = await _api.concreteEvent(id);
      if (mounted) setState(() => _detail[id] = d);
    } catch (_) {
      // the stop still shows without its photos
    } finally {
      _loading.remove(id);
      if (mounted) setState(() {});
    }
  }

  void _go(int i) {
    if (i < 0 || i >= widget.stops.length || i == _i) return;
    setState(() => _i = i);
    widget.onStopChanged?.call(_stop.id);
    _loadDetail(_stop.id);
    if (widget.scroll.hasClients) widget.scroll.animateTo(0, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  Future<void> _askCamera(String kind) async {
    final id = _stop.id;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _api.cameraJob(id, kind);
      messenger.showSnackBar(SnackBar(
        content: Text(kind == 'clip' ? 'Đã yêu cầu video — video cần thời gian bằng độ dài đoạn quay' : 'Đã yêu cầu ảnh từ camera'),
      ));
      Future.delayed(const Duration(seconds: 4), () {
        if (mounted) _loadDetail(id, force: true);
      });
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Không gửi được yêu cầu tới camera')));
    }
  }

  void _zoomNear() {
    final s = _stop;
    if (s.lat == null || s.lon == null) return;
    try {
      _map.move(LatLng(s.lat!, s.lon!), 17.5);
    } catch (_) {}
  }

  void _zoomWay() {
    final way = FxTripRouteMap.routeTo(widget.route, widget.routeTs, _stop);
    if (way.length < 2) return;
    try {
      _map.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(way), padding: const EdgeInsets.all(40), maxZoom: 17));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final s = _stop;
    final tone = s.risk != null ? riskOf(s.risk!.level) : severityOf(s.severity);
    final way = FxTripRouteMap.routeTo(widget.route, widget.routeTs, s);
    final point = s.lat != null && s.lon != null ? LatLng(s.lat!, s.lon!) : null;
    final detail = _detail[s.id];
    double? n(String k) => s.evidence[k] is num ? (s.evidence[k] as num).toDouble() : null;
    final rpmMax = n('rpm_max');
    final rpmHigh = n('rpm_high_s');
    final dischargeRpm = n('discharge_rpm');
    final isCurrent = s.id == widget.currentEventId;

    return ListView(
      controller: widget.scroll,
      padding: EdgeInsets.zero,
      children: [
        // ── header ───────────────────────────────────────────────
        Container(
          color: t.soft(tone.color),
          padding: EdgeInsets.fromLTRB(14.w, 8.h, 6.w, 12.h),
          child: Column(children: [
            Center(
              child: Container(
                width: 40.w,
                height: 4.h,
                margin: EdgeInsets.only(bottom: 10.h),
                decoration: BoxDecoration(color: t.textFaint.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(4)),
              ),
            ),
            Row(children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: tone.color, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5)),
                child: Text('${_i + 1}', style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900)),
              ),
              SizedBox(width: 10.w),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(child: Text('Điểm ${_i + 1} / ${widget.stops.length}', style: t.h2, maxLines: 1, overflow: TextOverflow.ellipsis)),
                    SizedBox(width: 6.w),
                    FxPill(label: tone.label, tone: tone.color, solid: s.risk?.level == 'check'),
                  ]),
                  SizedBox(height: 2.h),
                  Text('${widget.vehicleName} · ${widget.plate}', style: t.tiny),
                ]),
              ),
              IconButton(
                tooltip: 'Điểm trước',
                onPressed: _i > 0 ? () => _go(_i - 1) : null,
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              IconButton(
                tooltip: 'Điểm sau',
                onPressed: _i < widget.stops.length - 1 ? () => _go(_i + 1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              IconButton(tooltip: 'Đóng', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close_rounded)),
            ]),
          ]),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 28.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── info ───────────────────────────────────────────
              FxGrid(columns: 2, children: [
                FxInfoTile(icon: Icons.timer_outlined, label: 'Dừng bao lâu', value: fmtDur(s.durationS)),
                FxInfoTile(
                  icon: Icons.speed_rounded,
                  label: 'Vòng tua tối đa',
                  value: rpmMax != null ? '${fmtNum(rpmMax, 0)} rpm' : 'Không có RPM',
                ),
                FxInfoTile(icon: Icons.schedule_rounded, label: 'Bắt đầu', value: fmtTime(s.startedAt, withDate: true)),
                FxInfoTile(icon: Icons.flag_outlined, label: 'Kết thúc', value: s.endedAt != null ? fmtTime(s.endedAt, withDate: true) : 'Đang dừng'),
                FxInfoTile(
                  icon: Icons.power_settings_new_rounded,
                  label: 'Động cơ',
                  value: s.engineOn == true
                      ? 'Nổ máy'
                      : s.engineOn == false
                          ? 'Tắt máy'
                          : '—',
                ),
                FxInfoTile(
                  icon: Icons.route_rounded,
                  label: 'Từ điểm xuất phát',
                  value: way.length > 1 ? '${fmtNum(FxTripRouteMap.kmAlong(way), 1)} km' : '—',
                ),
              ]),
              if (rpmHigh != null && rpmHigh > 0 && dischargeRpm != null)
                Padding(
                  padding: EdgeInsets.only(top: 8.h),
                  child: FxBanner(
                    title: 'Vòng tua cao khi đứng yên',
                    text: '≥ ${fmtNum(dischargeRpm, 0)} rpm trong ${fmtDur(rpmHigh)} — bồn quay nhanh để xả.',
                    tone: FxTokens.red,
                    icon: Icons.warning_amber_rounded,
                  ),
                ),
              if ((s.risk?.reason ?? s.reason).isNotEmpty)
                Padding(
                  padding: EdgeInsets.only(top: 8.h),
                  child: Text(s.risk?.reason?.isNotEmpty == true ? s.risk!.reason! : s.reason, style: t.small.copyWith(color: t.text)),
                ),
              SizedBox(height: 12.h),
              // ── map close to the stop ─────────────────────────
              FxCard(
                padding: EdgeInsets.zero,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  if (point == null)
                    SizedBox(height: 120.h, child: const Center(child: Text('Điểm này chưa có vị trí')))
                  else
                    SizedBox(
                      height: 300.h,
                      child: Stack(children: [
                        FxTripRouteMap(
                          key: ValueKey('stop_${s.id}'),
                          route: widget.route,
                          routeTs: widget.routeTs,
                          stops: widget.stops,
                          yards: widget.yards,
                          selectedId: s.id,
                          onSelect: (id) => _go(widget.stops.indexWhere((x) => x.id == id)),
                          vehicleName: widget.vehicleName,
                          plate: widget.plate,
                          controller: _map,
                          focusRoute: way,
                          initialCenter: point,
                          initialZoom: 17,
                        ),
                        Positioned(
                          right: 8,
                          top: 8,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            _mapChip(t, Icons.my_location_rounded, 'Gần điểm', _zoomNear),
                            const SizedBox(height: 6),
                            _mapChip(t, Icons.alt_route_rounded, 'Đường tới điểm', _zoomWay),
                          ]),
                        ),
                      ]),
                    ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(12.w, 8.h, 4.w, 8.h),
                    child: Row(children: [
                      Icon(Icons.place_rounded, size: 18.sp, color: tone.color),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: Text(
                          (detail?.address ?? s.address)?.isNotEmpty == true
                              ? (detail?.address ?? s.address)!
                              : point != null
                                  ? '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}'
                                  : 'Chưa có vị trí',
                          style: t.small.copyWith(color: t.text),
                        ),
                      ),
                      if (point != null)
                        IconButton(
                          tooltip: 'Mở Google Maps',
                          icon: Icon(Icons.directions_rounded, color: FxTokens.blue, size: 22.sp),
                          onPressed: () => launchUrl(
                            Uri.parse('https://www.google.com/maps/search/?api=1&query=${point.latitude},${point.longitude}'),
                            mode: LaunchMode.externalApplication,
                          ),
                        ),
                    ]),
                  ),
                ]),
              ),
              // ── library ───────────────────────────────────────
              _library(t, s, detail),
              if (widget.onOpenEvent != null && !isCurrent)
                Padding(
                  padding: EdgeInsets.only(top: 4.h),
                  child: FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      widget.onOpenEvent!(s.id);
                    },
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Mở sự kiện đầy đủ của điểm này'),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _mapChip(FxTokens t, IconData icon, String label, VoidCallback onTap) => Material(
        color: t.card,
        elevation: 2,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 15, color: FxTokens.blue),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: t.text)),
            ]),
          ),
        ),
      );

  Widget _library(FxTokens t, FleetEvent s, FleetEvent? detail) {
    final mine = [for (final m in detail?.media ?? const <FleetMedia>[]) FxMediaItem(m)];
    final others = <FxMediaItem>[
      for (var k = 0; k < widget.stops.length; k++)
        if (widget.stops[k].id != s.id)
          for (final m in _detail[widget.stops[k].id]?.media ?? const <FleetMedia>[]) FxMediaItem(m, caption: 'Điểm ${k + 1}'),
    ];
    final pending = detail?.cameraJobStatuses.any((x) => x == 'pending' || x == 'running') ?? false;
    final loadingOthers = widget.stops.any((x) => x.id != s.id && _loading.contains(x.id));
    final cameras = detail?.cameraCount ?? 0;
    return FxCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FxSectionHeader(
          icon: Icons.photo_library_outlined,
          title: 'Thư viện camera',
          subtitle: detail == null
              ? 'Đang tải…'
              : cameras > 0
                  ? '${mine.where((e) => e.isImage).length} ảnh · ${mine.where((e) => e.isVideo).length} video ở điểm này'
                  : 'Xe chưa gắn camera',
          tone: FxTokens.violet,
        ),
        if (widget.cameraAllowed && cameras > 0) ...[
          Row(children: [
            Expanded(child: _camBtn(t, Icons.photo_camera_rounded, 'Chụp ảnh', () => _askCamera('snapshot'))),
            SizedBox(width: 8.w),
            Expanded(child: _camBtn(t, Icons.image_search_rounded, 'Ảnh lúc dừng', () => _askCamera('frame'))),
            SizedBox(width: 8.w),
            Expanded(child: _camBtn(t, Icons.videocam_rounded, 'Lấy video', () => _askCamera('clip'))),
          ]),
          SizedBox(height: 12.h),
        ],
        if (pending)
          Padding(
            padding: EdgeInsets.only(bottom: 10.h),
            child: Row(children: [
              SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: t.ink(FxTokens.amber))),
              SizedBox(width: 8.w),
              Expanded(child: Text('Đang chờ camera gửi về…', style: t.small.copyWith(color: t.ink(FxTokens.amber)))),
            ]),
          ),
        Text('Điểm ${_i + 1}', style: t.h3),
        SizedBox(height: 6.h),
        FxMediaBlock(
          items: mine,
          vehicleCode: widget.vehicleName,
          emptyText: detail == null ? 'Đang tải…' : (cameras > 0 ? 'Chưa có ảnh/video cho điểm này' : 'Xe chưa gắn camera'),
        ),
        if (others.isNotEmpty || loadingOthers) ...[
          SizedBox(height: 14.h),
          Row(children: [
            Expanded(child: Text('Các điểm khác trong chuyến · ${others.length} tệp', style: t.h3)),
            if (loadingOthers) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
          SizedBox(height: 6.h),
          FxMediaBlock(items: others, vehicleCode: widget.vehicleName, emptyText: 'Đang tải…'),
        ],
      ]),
    );
  }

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
