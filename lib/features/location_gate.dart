import '../core/ui_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'experience/experience.dart' show PermissionsFlow;
import 'shared/uia_widgets.dart';

/// يفرض تحديد موقع المستخدم قبل إكمال عملية (نشر إعلان، طلب شراء، طلب شحن).
/// يعيد الموقع المؤكد، أو null إذا ألغى المستخدم.
Future<GeoPoint?> requireLocation(
  BuildContext context,
  HarajState st, {
  required String reason,
}) async {
  // شرح إذن الموقع قبل الطلب إن ضبطته الإدارة «قبل الاستخدام».
  if (!await PermissionsFlow.rationale(context, st, 'location')) return null;
  if (!context.mounted) return null;
  return showUiaSheet<GeoPoint>(
    context,
    builder: (_) => _LocationGateSheet(st: st, reason: reason),
  );
}

class _LocationGateSheet extends StatefulWidget {
  final HarajState st;
  final String reason;
  const _LocationGateSheet({required this.st, required this.reason});

  @override
  State<_LocationGateSheet> createState() => _LocationGateSheetState();
}

class _LocationGateSheetState extends State<_LocationGateSheet> {
  bool _loading = false;
  LocationException? _error;
  GeoPoint? _point;

  @override
  void initState() {
    super.initState();
    // موقع حُدد خلال آخر 10 دقائق يُعرض مباشرة للتأكيد.
    final saved = widget.st.userLocation;
    if (saved != null && saved.isFresh(const Duration(minutes: 10))) {
      _point = saved;
    }
  }

  Future<void> _locate() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final p = await widget.st.captureLocation();
      if (!mounted) return;
      setState(() => _point = p);
    } on LocationException catch (e) {
      if (!mounted) return;
      setState(() => _error = e);
    } catch (_) {
      if (!mounted) return;
      setState(() =>
          _error = const LocationException(LocationFailure.unavailable));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openFix() async {
    final failure = _error?.failure;
    if (failure == LocationFailure.serviceDisabled) {
      await widget.st.locationService.openLocationSettings();
    } else if (failure == LocationFailure.deniedForever) {
      await widget.st.locationService.openAppSettings();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final point = _point;
    final error = _error;
    final needsSettings = error != null &&
        (error.failure == LocationFailure.serviceDisabled ||
            error.failure == LocationFailure.deniedForever);
    return SheetBody(
      children: [
        Center(child: Icon(Icons.my_location_rounded, color: p.primary, size: 44)),
        const SizedBox(height: 12),
        Text('تحديد موقعك مطلوب', textAlign: TextAlign.center, style: context.txTitle),
        const SizedBox(height: 4),
        Text(widget.reason, textAlign: TextAlign.center, style: context.txBody.copyWith(color: p.muted)),
        const SizedBox(height: 16),
        if (point != null) ...[
          LocationSummaryCard(point: point),
          const SizedBox(height: 16),
          BusyButton(
            onPressed: _loading ? null : () => Navigator.pop(context, point),
            icon: Icons.check_circle_rounded,
            label: 'تأكيد واستخدام هذا الموقع',
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loading ? null : _locate,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(_loading ? 'جاري التحديد...' : 'إعادة تحديد موقعي'),
          ),
        ] else ...[
          if (error != null) ...[
            InfoNote(Icons.location_off_rounded, error.message, color: p.danger),
            const SizedBox(height: 16),
          ],
          if (needsSettings) ...[
            BusyButton(
              onPressed: _openFix,
              icon: Icons.settings_rounded,
              label: error.failure == LocationFailure.serviceDisabled ? 'فتح إعدادات الموقع' : 'فتح إعدادات التطبيق',
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _loading ? null : _locate,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(_loading ? 'جاري تحديد موقعك...' : 'إعادة المحاولة'),
            ),
          ] else
            BusyButton(
              onPressed: _locate,
              busy: _loading,
              icon: Icons.gps_fixed_rounded,
              label: _loading ? 'جاري تحديد موقعك...' : (error == null ? 'تحديد موقعي الآن' : 'إعادة المحاولة'),
            ),
        ],
        const SizedBox(height: 4),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
      ],
    );
  }
}

/// بطاقة تعرض موقعاً محفوظاً: الوصف، الإحداثيات، الدقة، ووقت التحديد.
class LocationSummaryCard extends StatelessWidget {
  final GeoPoint point;
  final String? title;
  final double? distanceMeters;
  final bool showMapButton;

  const LocationSummaryCard({
    super.key,
    required this.point,
    this.title,
    this.distanceMeters,
    this.showMapButton = true,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final acc = point.accuracyMeters;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: p.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.primary.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(Icons.location_on_rounded, color: p.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(title!, style: context.txSub),
                Text(
                  point.label,
                  style: context.txStrong,
                ),
                const SizedBox(height: 4),
                Text(
                  [
                    if (distanceMeters != null)
                      'يبعد ${formatDistance(distanceMeters!)}',
                    if (acc != null) 'الدقة ±${formatDistance(acc)}',
                    formatAgo(point.capturedAt),
                  ].join(' • '),
                  style: context.txSub,
                ),
                Text(
                  point.coordinatesText,
                  textDirection: TextDirection.ltr,
                  style: context.txTiny,
                ),
              ],
            ),
          ),
          if (showMapButton)
            IconButton(
              tooltip: 'فتح في الخرائط',
              icon: Icon(Icons.map_outlined, color: p.primary),
              onPressed: () => openInMaps(context, point),
            ),
        ],
      ),
    );
  }
}

Future<void> openInMaps(BuildContext context, GeoPoint point) async {
  bool ok = false;
  try {
    ok = await launchUrl(point.mapsUri, mode: LaunchMode.externalApplication);
  } catch (_) {
    ok = false;
  }
  if (!ok && context.mounted) {
    showAppSnack(context, 'تعذر فتح تطبيق الخرائط', error: true);
  }
}
