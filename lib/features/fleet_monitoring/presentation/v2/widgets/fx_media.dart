import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/models/fleet_models.dart';
import 'package:nguyenanh/features/fleet_monitoring/data/services/fleet_monitoring_service.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/fleet_utils.dart';
import 'package:nguyenanh/features/fleet_monitoring/presentation/fleet_video_player.dart';

/// One camera photo / clip with the stop it belongs to (for the trip library the label says which stop).
class FxMediaItem {
  final FleetMedia media;
  final String? caption; // e.g. "Điểm 3"
  const FxMediaItem(this.media, {this.caption});

  bool get isImage => media.contentType.startsWith('image/');
  bool get isVideo => media.contentType.startsWith('video/');
  String get url => FleetMonitoringService.mediaUrl(media.url);
}

/// Photos in a horizontal strip (tap = full screen, swipe between them) + one row per video (tap = play in the app).
class FxMediaBlock extends StatefulWidget {
  final List<FxMediaItem> items;
  final String vehicleCode;
  final String emptyText;
  final double photoHeight;

  const FxMediaBlock({super.key, required this.items, required this.vehicleCode, this.emptyText = 'Chưa có ảnh/video', this.photoHeight = 128});

  @override
  State<FxMediaBlock> createState() => _FxMediaBlockState();
}

class _FxMediaBlockState extends State<FxMediaBlock> {
  final _sc = ScrollController();

  @override
  void initState() {
    super.initState();
    _sc.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sc.dispose();
    super.dispose();
  }

  List<FxMediaItem> get items => widget.items;
  String get vehicleCode => widget.vehicleCode;
  String get emptyText => widget.emptyText;
  double get photoHeight => widget.photoHeight;

  /// "Ảnh 1–2 / 5 · vuốt để xem thêm" + one dot per photo (dark = on screen), so it is clear there are more to swipe to.
  Widget _position(FxTokens t, int n, double viewport) {
    final extent = 160.w + 8.w;
    final visible = ((viewport + 8.w) / extent).floor().clamp(1, n);
    final off = _sc.hasClients ? _sc.offset : 0.0;
    final first = (off / extent).round().clamp(0, n - visible);
    final last = first + visible;
    return Padding(
      padding: EdgeInsets.only(top: 6.h),
      child: Row(children: [
        if (n <= 12)
          for (var k = 0; k < n; k++)
            Container(
              width: k >= first && k < last ? 14 : 6,
              height: 6,
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                color: k >= first && k < last ? FxTokens.violet : t.textFaint.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        const Spacer(),
        Text(
          n > visible ? 'Ảnh ${first + 1}–$last / $n · vuốt để xem thêm' : '$n ảnh',
          style: t.tiny.copyWith(fontWeight: FontWeight.w700, color: n > visible ? t.ink(FxTokens.violet) : t.textMuted),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final images = items.where((e) => e.isImage).toList();
    final videos = items.where((e) => e.isVideo).toList();
    if (images.isEmpty && videos.isEmpty) {
      return Container(
        padding: EdgeInsets.symmetric(vertical: 18.h),
        decoration: BoxDecoration(color: t.cardAlt, borderRadius: BorderRadius.circular(12.r)),
        child: Column(children: [
          Icon(Icons.hide_image_outlined, color: t.textFaint, size: 26.sp),
          SizedBox(height: 6.h),
          Text(emptyText, style: t.small),
        ]),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (images.isNotEmpty)
          LayoutBuilder(builder: (context, c) {
            final more = _sc.hasClients && _sc.position.maxScrollExtent - _sc.offset > 4 || (!_sc.hasClients && images.length * (160.w + 8.w) > c.maxWidth);
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Stack(children: [
                SizedBox(
                  height: photoHeight.h,
                  child: ListView.separated(
                    controller: _sc,
                    scrollDirection: Axis.horizontal,
                    itemCount: images.length,
                    separatorBuilder: (_, __) => SizedBox(width: 8.w),
                    itemBuilder: (_, i) {
                      final m = images[i];
                      return GestureDetector(
                        onTap: () => openFxGallery(context, images.map((x) => x.url).toList(), i),
                        child: SizedBox(
                          width: 160.w,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12.r),
                                  child: Image.network(
                                    m.url,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    errorBuilder: (_, __, ___) => Container(width: double.infinity, color: t.cardAlt, child: Icon(Icons.broken_image_outlined, color: t.textFaint)),
                                  ),
                                ),
                              ),
                              SizedBox(height: 4.h),
                              Text(
                                [if (m.caption != null) m.caption!, fmtTime(m.media.capturedFrom, withDate: true), m.media.kind == 'frame' ? 'bản ghi' : 'trực tiếp'].join(' · '),
                                style: t.tiny,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (more)
                  Positioned(
                    right: 0,
                    top: 0,
                    bottom: 20.h,
                    child: IgnorePointer(
                      child: Container(
                        width: 34,
                        alignment: Alignment.centerRight,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [t.card.withValues(alpha: 0), t.card.withValues(alpha: 0.92)]),
                        ),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(color: FxTokens.violet, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Color(0x440F172A), blurRadius: 4)]),
                          child: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                    ),
                  ),
              ]),
              if (images.length > 1) _position(t, images.length, c.maxWidth),
            ]);
          }),
        for (final v in videos)
          Padding(
            padding: EdgeInsets.only(top: 8.h),
            child: Material(
              color: t.cardAlt,
              borderRadius: BorderRadius.circular(12.r),
              child: InkWell(
                borderRadius: BorderRadius.circular(12.r),
                onTap: () => openFleetVideo(context, v.url,
                    title: 'Video camera $vehicleCode', subtitle: '${fmtTime(v.media.capturedFrom, withDate: true)} → ${fmtTime(v.media.capturedTo)}'),
                child: Padding(
                  padding: EdgeInsets.all(10.w),
                  child: Row(children: [
                    Container(
                      width: 40.w,
                      height: 40.w,
                      decoration: BoxDecoration(color: FxTokens.violet, borderRadius: BorderRadius.circular(10.r)),
                      child: const Icon(Icons.play_arrow_rounded, color: Colors.white),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(v.caption != null ? 'Video camera · ${v.caption}' : 'Video camera', style: t.h3),
                        Text('${fmtTime(v.media.capturedFrom, withDate: true)} → ${fmtTime(v.media.capturedTo)}', style: t.tiny),
                      ]),
                    ),
                    Icon(Icons.open_in_new_rounded, size: 18.sp, color: t.textMuted),
                  ]),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Full-screen photo viewer: swipe between photos, pinch to zoom.
void openFxGallery(BuildContext context, List<String> urls, int start) {
  Navigator.of(context).push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _Gallery(urls: urls, start: start)));
}

class _Gallery extends StatefulWidget {
  final List<String> urls;
  final int start;
  const _Gallery({required this.urls, required this.start});

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  late final PageController _pc = PageController(initialPage: widget.start);
  late int _i = widget.start;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_i + 1} / ${widget.urls.length}', style: const TextStyle(color: Colors.white)),
      ),
      body: PageView.builder(
        controller: _pc,
        itemCount: widget.urls.length,
        onPageChanged: (i) => setState(() => _i = i),
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 5,
          child: Center(child: Image.network(widget.urls[i], fit: BoxFit.contain)),
        ),
      ),
    );
  }
}
