import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import 'experience/experience.dart' show PermissionsFlow;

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
  return showModalBottomSheet<GeoPoint>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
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
    return Padding(
      padding: EdgeInsets.fromLTRB(
          20, 12, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(
                color: p.border,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 16),
          CircleAvatar(
            radius: 30,
            backgroundColor: p.primary.withValues(alpha: 0.12),
            child: Icon(Icons.my_location_rounded, color: p.primary, size: 30),
          ),
          const SizedBox(height: 12),
          Text(
            'تحديد موقعك مطلوب',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w800, color: p.ink),
          ),
          const SizedBox(height: 6),
          Text(
            widget.reason,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, height: 1.5),
          ),
          const SizedBox(height: 16),
          if (point != null)
            LocationSummaryCard(point: point)
          else if (error != null)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.danger.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Icon(Icons.location_off_rounded, color: p.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(error.message,
                        style: TextStyle(color: p.ink, height: 1.45)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          if (point != null) ...[
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, point),
              icon: const Icon(Icons.check_circle_rounded),
              label: const Text('تأكيد واستخدام هذا الموقع'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _loading ? null : _locate,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(_loading ? 'جاري التحديد...' : 'إعادة تحديد موقعي'),
            ),
          ] else ...[
            if (needsSettings) ...[
              FilledButton.icon(
                onPressed: _openFix,
                icon: const Icon(Icons.settings_rounded),
                label: Text(error.failure == LocationFailure.serviceDisabled
                    ? 'فتح إعدادات الموقع'
                    : 'فتح إعدادات التطبيق'),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton.icon(
              style: needsSettings
                  ? FilledButton.styleFrom(
                      backgroundColor: p.card, foregroundColor: p.primary)
                  : null,
              onPressed: _loading ? null : _locate,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.gps_fixed_rounded),
              label: Text(_loading
                  ? 'جاري تحديد موقعك...'
                  : (error == null ? 'تحديد موقعي الآن' : 'إعادة المحاولة')),
            ),
          ],
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
        ],
      ),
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
                  Text(title!,
                      style: TextStyle(color: p.muted, fontSize: 12)),
                Text(
                  point.label,
                  style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (distanceMeters != null)
                      'يبعد ${formatDistance(distanceMeters!)}',
                    if (acc != null) 'الدقة ±${formatDistance(acc)}',
                    formatAgo(point.capturedAt),
                  ].join(' • '),
                  style: TextStyle(color: p.muted, fontSize: 12),
                ),
                Text(
                  point.coordinatesText,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(color: p.muted, fontSize: 11),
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
