import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import 'package:nguyenanh/core/ui_v2/fx_tokens.dart';

/// First line of an alert row: the vehicle code, its licence plate and the status pills.
///
/// A [Wrap], not a [Row]: on a narrow phone (or with a large system font) the plate and the pills move to the next line
/// instead of overflowing, and a very long code or plate is cut with an ellipsis.
class FxVehicleHeading extends StatelessWidget {
  final String code;
  final String plate;
  final bool unread;
  final List<Widget> pills;

  const FxVehicleHeading({super.key, required this.code, this.plate = '', this.unread = false, this.pills = const []});

  @override
  Widget build(BuildContext context) {
    final t = FxTokens.of(context);
    final plateText = plate.trim();
    return Wrap(
      spacing: 6.w,
      runSpacing: 3.h,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (unread) ...[
            Container(width: 8, height: 8, decoration: const BoxDecoration(color: FxTokens.blue, shape: BoxShape.circle)),
            SizedBox(width: 6.w),
          ],
          Flexible(child: Text(code, style: t.h3, maxLines: 1, overflow: TextOverflow.ellipsis)),
        ]),
        if (plateText.isNotEmpty)
          Text(plateText, style: t.small.copyWith(fontWeight: FontWeight.w600, fontFeatures: FxTokens.tabular), maxLines: 1, overflow: TextOverflow.ellipsis),
        ...pills,
      ],
    );
  }
}
