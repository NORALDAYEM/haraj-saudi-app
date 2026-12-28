import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/api_client.dart' show friendlyError;
import '../core/app_icons.dart';
import '../core/custom_content.dart';
import '../core/ui_text.dart';
import '../main.dart';
import 'requests_pages.dart' show ensureSignedIn;
import 'shared/uia_widgets.dart';
import 'ui_kit.dart' show MotionBox;

bool _opening = false;

/// يفتح وجهة اختارتها الإدارة لبنر أو مربع: قسم أو إعلان أو رابط أو شاشة.
Future<void> openContentLink(BuildContext context, HarajState st, String type, String link) async {
  if (!st.linkOn(type, link)) return;
  switch (type) {
    case 'screen':
      if (_signedInScreens.contains(link) && !await ensureSignedIn(context, st)) return;
      openAppScreen(st, link);
    case 'url':
      var ok = false;
      try {
        ok = await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
      } catch (_) {}
      if (!ok && context.mounted) showAppSnack(context, 'تعذر فتح الرابط', error: true);
    case 'category':
      st.setCategory(link);
      st.openTab('home');
    case 'listing':
      if (_opening) return;
      _opening = true;
      try {
        final l = await st.fetchListing(link);
        if (!context.mounted) return;
        if (l == null) {
          showAppSnack(context, 'هذا الإعلان لم يعد متاحاً', error: true);
          return;
        }
        Navigator.push(context, stateRoute(st, () => ListingDetailPage(st, l)));
      } catch (e) {
        if (context.mounted) showAppSnack(context, friendlyError(e), error: true);
      } finally {
        _opening = false;
      }
  }
}

const _signedInScreens = {'chats', 'notifications', 'my_listings', 'purchases', 'shipping', 'business', 'kyc', 'add_listing', 'coins', 'debts', 'finance'};

/// أيقونة المربع إن لم تختر الإدارة صورة.
IconData customTileIcon(CustomTile t) => switch ((t.target, t.value)) {
      ('screen', 'auctions') => Icons.gavel_rounded,
      ('screen', 'chats') => Icons.forum_rounded,
      ('screen', 'add_listing') => Icons.add_circle_rounded,
      ('screen', 'jobs') => Icons.work_rounded,
      ('screen', 'rides' || 'shipping') => Icons.local_taxi_rounded,
      ('screen', 'coins') => Icons.toll_rounded,
      ('screen', 'store') => Icons.auto_awesome_rounded,
      ('screen', 'notifications') => Icons.notifications_rounded,
      ('screen', 'support') => Icons.support_agent_rounded,
      ('screen', 'profile') => Icons.person_rounded,
      ('screen', 'purchases') => Icons.shopping_bag_rounded,
      ('screen', 'business') => Icons.business_center_rounded,
      ('screen', 'finance') => Icons.receipt_long_rounded,
      ('screen', 'debts') => Icons.menu_book_rounded,
      ('screen', 'kyc') => Icons.verified_user_rounded,
      ('screen', _) => Icons.storefront_rounded,
      ('category', _) => Icons.category_rounded,
      ('listing', _) => Icons.sell_rounded,
      _ => Icons.link_rounded,
    };

/// مربعات الإدارة في الرئيسية.
class CustomTilesGrid extends StatelessWidget {
  final HarajState st;
  final List<CustomTile> tiles;
  const CustomTilesGrid({super.key, required this.st, required this.tiles});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return EvenGrid(columns: 3, children: [
      for (final t in tiles)
        MotionBox(
          radius: 16,
          child: Material(
            color: p.card,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.border)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => openContentLink(context, st, t.target, t.value),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (t.imageUrl.isNotEmpty)
                    ClipRRect(borderRadius: BorderRadius.circular(12), child: NetworkPhoto(url: t.imageUrl, width: 48, height: 48))
                  else
                    SizedBox.square(dimension: 48, child: Center(child: AppIcon(customTileIcon(t), color: p.primary, size: 34))),
                  const SizedBox(height: 6),
                  Text(t.label, textAlign: TextAlign.center, style: context.txTiny.copyWith(color: p.ink, fontWeight: FontWeight.w700)),
                ]),
              ),
            ),
          ),
        ),
    ]);
  }
}

/// خانات الإدارة في نموذج الإعلان. الصفحة تقرأ [ListingFieldsFormState.values] بعد [ListingFieldsFormState.validate].
class ListingFieldsForm extends StatefulWidget {
  final List<ListingField> fields;
  final List<ListingAttribute> initial;
  const ListingFieldsForm({super.key, required this.fields, this.initial = const []});

  @override
  State<ListingFieldsForm> createState() => ListingFieldsFormState();
}

class ListingFieldsFormState extends State<ListingFieldsForm> {
  late final Map<String, Object> _picked = {
    for (final a in widget.initial)
      if (a.type == 'choice' || a.type == 'bool') a.id: a.value,
  };
  final Map<String, TextEditingController> _text = {};

  TextEditingController _ctrl(String id) => _text.putIfAbsent(id, () {
        final a = widget.initial.where((a) => a.id == id).firstOrNull;
        return TextEditingController(text: a == null ? '' : ListingAttribute.plain(a.value));
      });

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// القيم المعبأة للخانات الظاهرة فقط.
  Map<String, Object> get values => {
        for (final f in widget.fields)
          if (f.type == 'text' || f.type == 'number') ...{
            if (_ctrl(f.id).text.trim().isNotEmpty) f.id: f.type == 'number' ? normalizeDigits(_ctrl(f.id).text).replaceAll(RegExp('[,٬ ]'), '').replaceAll('٫', '.') : _ctrl(f.id).text.trim(),
          } else if (_picked[f.id] case final Object v)
            f.id: v,
      };

  /// رسالة أول خانة ناقصة أو خاطئة، أو null.
  String? validate() {
    final v = values;
    for (final f in widget.fields) {
      final x = v[f.id];
      if (x == null && f.required && f.type != 'bool') return 'أكمل خانة «${f.label}».';
      if (x != null && f.type == 'number' && (double.tryParse('$x') ?? -1) < 0) return 'اكتب رقماً صحيحاً في خانة «${f.label}».';
    }
    return null;
  }

  void clear() => setState(() {
        _picked.clear();
        for (final c in _text.values) {
          c.clear();
        }
      });

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final f in widget.fields) Padding(padding: const EdgeInsets.only(top: 12), child: KeyedSubtree(key: ValueKey('field-${f.id}'), child: _input(f))),
      ]);

  Widget _input(ListingField f) {
    final label = f.required ? f.label : '${f.label} (اختياري)';
    final hint = f.hint.isEmpty ? null : f.hint;
    switch (f.type) {
      case 'bool':
        return SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.label),
          subtitle: hint == null ? null : Text(hint),
          value: _picked[f.id] == true,
          onChanged: (v) => setState(() => _picked[f.id] = v),
        );
      case 'choice':
        final now = _picked[f.id];
        // خيار حذفته الإدارة يبقى ظاهراً في الإعلان الذي يحمله.
        final options = [...f.options, if (now is String && !f.options.contains(now)) now];
        return DropdownButtonFormField<String>(
          key: ValueKey('${f.id}-$now'),
          isExpanded: true,
          initialValue: now is String ? now : null,
          decoration: InputDecoration(labelText: label, helperText: hint, helperMaxLines: 2),
          items: [
            if (!f.required) const DropdownMenuItem(value: '', child: Text('غير محدد')),
            for (final o in options) DropdownMenuItem(value: o, child: Text(o)),
          ],
          onChanged: (v) => setState(() => v == null || v.isEmpty ? _picked.remove(f.id) : _picked[f.id] = v),
        );
      default:
        final number = f.type == 'number';
        return TextField(
          controller: _ctrl(f.id),
          keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
          inputFormatters: [LengthLimitingTextInputFormatter(number ? 16 : 120)],
          decoration: InputDecoration(labelText: label, hintText: hint, suffixText: f.unit.isEmpty ? null : f.unit),
        );
    }
  }
}

/// مواصفات الإعلان من خانات الإدارة.
class ListingAttributesCard extends StatelessWidget {
  final List<ListingAttribute> attributes;
  const ListingAttributesCard(this.attributes, {super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(border: Border.all(color: p.border), borderRadius: BorderRadius.circular(math.min(14, fine('detCardRadius')))),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Column(children: [
        for (final (i, a) in attributes.indexed) ...[
          if (i > 0) Divider(height: 1, color: p.border),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(flex: 2, child: Text(a.label, style: TextStyle(color: p.muted, fontSize: fine('detFact')))),
              const SizedBox(width: 10),
              Expanded(
                flex: 3,
                child: switch (a.value) {
                  true => Text('نعم', style: TextStyle(color: p.ink, fontSize: fine('detFact'), fontWeight: FontWeight.w700)),
                  false => Text('لا', style: TextStyle(color: p.ink, fontSize: fine('detFact'), fontWeight: FontWeight.w700)),
                  final v => RawText('${ListingAttribute.plain(v)}${a.unit.isEmpty ? '' : ' ${a.unit}'}', style: TextStyle(color: p.ink, fontSize: fine('detFact'), fontWeight: FontWeight.w700)),
                },
              ),
            ]),
          ),
        ],
      ]),
    );
  }
}
